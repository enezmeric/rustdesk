// Gets the feed at start and then once an hour. Errors stay silent.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'feed_model.dart';
import 'version.dart';
import 'vitrin_images.dart';

const String _feedUrl = 'https://adadesk.kktc.co/akis.json';
const String _countUrl = 'https://adadesk.kktc.co/say/';
const Duration kAdaFeedTimeout = Duration(seconds: 5);
const Duration kAdaFeedInterval = Duration(hours: 1);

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

class AdaFeedController extends ChangeNotifier {
  /// [isEnabled] is asked before every request: false while the organisation
  /// switch (`kktc-kutu` = `N`) is off, and then nothing is sent.
  AdaFeedController({
    required this.isEnabled,
    this.sessionEndOnly = false,
    http.Client Function()? newClient,
  }) : _newClient = newClient ?? http.Client.new {
    images.addListener(notifyListeners);
  }

  final bool Function() isEnabled;

  /// Gets only the pictures of the card at the end of a session.
  final bool sessionEndOnly;
  final http.Client Function() _newClient;

  Timer? _timer;
  bool _busy = false;
  bool _again = false;
  bool _disposed = false;
  AdaFeed _feed = AdaFeed.empty;
  bool _loading = true;

  AdaFeed get feed => _feed;

  late final images = VitrinImages(isEnabled: isEnabled, newClient: _newClient);

  void _setFeed(AdaFeed feed) {
    _feed = feed;
    unawaited(images
        .want(feed.vitrin?.images(sessionEndOnly: sessionEndOnly) ?? const {}));
  }

  /// True until the first answer (or failure).
  bool get loading => _loading;

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(kAdaFeedInterval, (_) => refresh());
    unawaited(refresh());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// To be called when the organisation switch changes: off takes everything
  /// away at once, on asks for the feed without waiting for the next hour.
  void enabledChanged() {
    if (_disposed) return;
    _setFeed(AdaFeed.empty);
    _loading = isEnabled();
    notifyListeners();
    unawaited(refresh());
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
        final next = isEnabled() ? await _get() : AdaFeed.empty;
        if (_disposed) return;
        // The switch may have been turned off in the meantime.
        if (!isEnabled()) {
          _setFeed(AdaFeed.empty);
        } else if (next != null) {
          _setFeed(next);
        }
        _loading = false;
        notifyListeners();
      } while (_again);
    } finally {
      _busy = false;
    }
  }

  /// Counts an event: no identity, no answer read. Only the start of the app has
  /// a body, with its version and [adaOsCode] and nothing else.
  Future<void> count(AdaEvent event) async {
    if (!isEnabled()) return;
    final client = _newClient();
    try {
      final uri = Uri.parse('$_countUrl${event.path}');
      final sent = event == AdaEvent.opened
          ? client.post(uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({'v': kAdadeskVersion, 'os': _thisOs()}))
          : client.post(uri);
      await sent.timeout(kAdaFeedTimeout);
    } catch (_) {
      // Counting must never disturb the user.
    } finally {
      client.close();
    }
  }

  /// Null when there was no complete answer.
  Future<AdaFeed?> _get() async {
    final client = _newClient();
    try {
      return await _read(client).timeout(kAdaFeedTimeout);
    } catch (_) {
      return null;
    } finally {
      // Also cuts off a request that ran into the timeout.
      client.close();
    }
  }

  static Future<AdaFeed?> _read(http.Client client) async {
    final request = http.Request('GET', Uri.parse(_feedUrl))
      ..followRedirects = false;
    final response = await client.send(request);
    if (response.statusCode != 200) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      if (bytes.length > kAdaFeedMaxBytes) return AdaFeed.empty;
    }
    try {
      return parseAdaFeed(utf8.decode(bytes.takeBytes())) ?? AdaFeed.empty;
    } on FormatException {
      return AdaFeed.empty;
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
