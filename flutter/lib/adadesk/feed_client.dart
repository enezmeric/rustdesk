// Gets the feed at start and then as often as the feed itself says, but only
// while the main window is in sight. Errors only go to the log.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'feed_model.dart';
import 'site_client.dart';
import 'user_agent.dart';
import 'version.dart';
import 'vitrin_images.dart';

const String _feedUrl = 'https://adadesk.kktc.co/akis.json';
const String _countUrl = 'https://adadesk.kktc.co/say/';
const Duration kAdaFeedTimeout = Duration(seconds: 5);

/// The time until the next request. [random], from 0 to 1, moves it by up to a
/// tenth, so that not everybody asks at once. After [failures] in a row the
/// first new try comes sooner and each further one later, never later than
/// [interval]; nothing ever leaves the limits of the feed.
Duration adaFeedWait(Duration interval,
    {int failures = 0, required double random}) {
  var wait = interval;
  if (failures > 0) {
    // 5, 10, 20 minutes; the shift is past every interval after 8.
    final retry = kAdaRefreshMin * (1 << math.min(failures - 1, 8));
    if (retry < interval) wait = retry;
  }
  wait *= 0.9 + 0.2 * random;
  if (wait < kAdaRefreshMin) return kAdaRefreshMin;
  return wait > kAdaRefreshMax ? kAdaRefreshMax : wait;
}

enum AdaEvent {
  opened('acilis'),
  sessionEnd('oturum-sonu');

  const AdaEvent(this.path);
  final String path;
}

/// "w11", "w10", "w" (Windows, build unknown) or "x" (anything else).
/// [version] is what Dart calls the operating system's version, on Windows
/// `"Windows 10 Pro" 10.0 (Build 19045)`.
String adaOsCode({required bool isWindows, required String version}) {
  if (!isWindows) return 'x';
  final build =
      int.tryParse(RegExp(r'Build (\d+)').firstMatch(version)?[1] ?? '');
  if (build == null) return 'w';
  return build >= 22000 ? 'w11' : 'w10';
}

String _thisOs() {
  try {
    return adaOsCode(
        isWindows: Platform.isWindows,
        version: Platform.operatingSystemVersion);
  } catch (_) {
    return Platform.isWindows ? 'w' : 'x';
  }
}

/// [feed] is null when it is still the same.
typedef _Answer = ({AdaFeed? feed, String? tag, bool isGood});

Future<bool> _always() async => true;

class AdaFeedController extends ChangeNotifier {
  /// [isEnabled] is asked before every request: false while the organisation
  /// switch (`kktc-kutu` = `N`) is off, and then nothing is sent.
  ///
  /// [isInSight] is asked when the time has come; while it says no, the request
  /// waits. [clock] only has to go forward; tests give their own.
  AdaFeedController({
    required this.isEnabled,
    this.isInSight = _always,
    this.sessionEndOnly = false,
    http.Client Function()? newClient,
    AdaWindowsRequest? askWindows,
    void Function(String line)? log,
    Duration Function()? clock,
    math.Random? random,
  })  : _site = AdaSiteClient(
            isEnabled: isEnabled,
            newClient: newClient ?? http.Client.new,
            askWindows: askWindows,
            log: log),
        _clock = clock ?? (() => _running.elapsed),
        _random = random ?? math.Random() {
    images.addListener(notifyListeners);
  }

  static final _running = Stopwatch()..start();

  final bool Function() isEnabled;
  final Future<bool> Function() isInSight;

  /// Gets only the pictures of the card at the end of a session.
  final bool sessionEndOnly;
  final AdaSiteClient _site;
  final Duration Function() _clock;
  final math.Random _random;

  Timer? _timer;

  /// When the next request is due, by [_clock]; null for at once.
  Duration? _dueAt;
  int _failures = 0;
  bool _asking = false;
  bool _busy = false;
  bool _again = false;
  bool _disposed = false;
  AdaFeed _feed = AdaFeed.empty;
  bool _loading = true;

  /// ETag of [_feed], so that the server need not send the same one again.
  String? _tag;

  AdaFeed get feed => _feed;

  late final images = VitrinImages(isEnabled: isEnabled, site: _site);

  void _setFeed(AdaFeed feed) {
    _feed = feed;
    _wantImages();
  }

  void _wantImages() => unawaited(images
      .want(_feed.vitrin?.images(sessionEndOnly: sessionEndOnly) ?? const {}));

  void _clear() {
    _tag = null;
    _setFeed(AdaFeed.empty);
  }

  /// True until the first answer (or failure).
  bool get loading => _loading;

  bool get _isDue => _dueAt == null || _clock() >= _dueAt!;

  /// Looks every second whether a request is due. A single long timer would not
  /// notice a window that is back, nor the hours a computer has slept.
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _ask());
    unawaited(_ask());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _ask() async {
    if (_asking || _disposed || !_isDue) return;
    _asking = true;
    try {
      // Without a request there is nothing to wait for.
      if (!isEnabled() || await _isInSight()) await refresh();
    } finally {
      _asking = false;
    }
  }

  Future<bool> _isInSight() async {
    try {
      return await isInSight();
    } catch (e) {
      debugPrint('Failed to read the state of the window: $e');
      return true;
    }
  }

  /// [refresh], unless the last one was too short a time ago.
  Future<void> refreshIfDue() async {
    if (_isDue) await refresh();
  }

  /// To be called when the organisation switch changes: off takes everything
  /// away at once, on asks for the feed without waiting for the next turn.
  void enabledChanged() {
    if (_disposed) return;
    _clear();
    _loading = isEnabled();
    _dueAt = null;
    _failures = 0;
    notifyListeners();
    if (_busy) {
      _again = true;
    } else {
      unawaited(_ask());
    }
  }

  /// When the server cannot be reached, what an earlier refresh brought stays.
  /// An answer that is not a valid feed empties it.
  Future<void> refresh() async {
    if (_disposed) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    try {
      do {
        _again = false;
        final next = isEnabled() ? await _get() : null;
        if (_disposed) return;
        // The switch may have been turned off in the meantime.
        if (!isEnabled()) {
          _clear();
        } else if (next?.feed != null) {
          _tag = next!.tag;
          _setFeed(next.feed!);
        } else {
          // The feed stays, but one of its pictures may still be missing.
          _wantImages();
        }
        _failures = !isEnabled() || (next?.isGood ?? false) ? 0 : _failures + 1;
        _loading = false;
        notifyListeners();
      } while (_again);
      _dueAt = _clock() +
          adaFeedWait(_feed.refresh,
              failures: _failures, random: _random.nextDouble());
    } finally {
      _busy = false;
    }
  }

  /// Counts an event: no identity, no answer read. Only the start of the app has
  /// a body, with its version and [adaOsCode] and nothing else.
  Future<void> count(AdaEvent event) async {
    if (!isEnabled()) return;
    final isOpened = event == AdaEvent.opened;
    await _site.send(
      'POST',
      Uri.parse('$_countUrl${event.path}'),
      headers: {
        ...adaRequestHeaders(),
        if (isOpened) 'Content-Type': 'application/json',
      },
      body: isOpened ? jsonEncode({'v': kAdadeskVersion, 'os': _thisOs()}) : '',
      maxBytes: 0,
      timeout: kAdaFeedTimeout,
    );
  }

  /// Null when there was no complete answer.
  Future<_Answer?> _get() async {
    final uri = Uri.parse(_feedUrl);
    final tag = _tag;
    final answer = await _site.send(
      'GET',
      uri,
      headers: {
        ...adaRequestHeaders(),
        if (tag != null) 'If-None-Match': tag,
      },
      maxBytes: kAdaFeedMaxBytes,
      timeout: kAdaFeedTimeout,
    );
    if (answer == null) return null;
    if (answer.status == 304 && tag != null) {
      return (feed: null, tag: tag, isGood: true);
    }
    if (answer.status != 200) return null;
    final feed = _parse(answer.body);
    if (feed == null) {
      _site.note(uri, 'the answer is not a feed');
      return (feed: AdaFeed.empty, tag: null, isGood: false);
    }
    return (feed: feed, tag: answer.tag, isGood: true);
  }

  static AdaFeed? _parse(Uint8List? body) {
    if (body == null) return null;
    try {
      return parseAdaFeed(utf8.decode(body));
    } on FormatException {
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    images.dispose();
    super.dispose();
  }
}
