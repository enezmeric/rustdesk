// Gets the KKTC.co feed at start and then once an hour. Errors stay silent.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'feed_model.dart';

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

class AdaFeedController extends ChangeNotifier {
  /// [isEnabled] is asked before every request: false while the organisation
  /// switch (`kktc-kutu` = `N`) is off, and then nothing is sent.
  AdaFeedController({
    required this.isEnabled,
    http.Client Function()? newClient,
  }) : _newClient = newClient ?? http.Client.new;

  final bool Function() isEnabled;
  final http.Client Function() _newClient;

  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;
  AdaFeed _feed = AdaFeed.empty;
  bool _loading = true;

  AdaFeed get feed => _feed;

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

  /// A failed refresh keeps what an earlier one brought.
  Future<void> refresh() async {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      final next = isEnabled() ? await _get() : AdaFeed.empty;
      if (_disposed) return;
      if (next != null) _feed = next;
      _loading = false;
      notifyListeners();
    } finally {
      _busy = false;
    }
  }

  /// Counts an event: no body, no identity, no answer read.
  Future<void> count(AdaEvent event) async {
    if (!isEnabled()) return;
    final client = _newClient();
    try {
      await client
          .post(Uri.parse('$_countUrl${event.path}'))
          .timeout(kAdaFeedTimeout);
    } catch (_) {
      // Counting must never disturb the user.
    } finally {
      client.close();
    }
  }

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
      if (bytes.length > kAdaFeedMaxBytes) return null;
    }
    return parseAdaFeed(utf8.decode(bytes.takeBytes()));
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
