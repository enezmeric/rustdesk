// A request to our own site. Errors are written to the log, and whoever asks
// only learns that there was no answer.
//
// Dart knows only the root certificates that Windows has already stored. A
// fresh Windows stores most of them, also the one of our site, when its own
// check of a certificate needs them for the first time; Dart does not cause
// that and refuses the site. Such a request is made once more by Windows
// (src/adadesk/site.rs), which checks the certificate just as strictly.

import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show HandshakeException, Platform, SocketException, TlsException;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/platform_model.dart';

/// [body] is null when it was longer than asked for.
typedef AdaSiteAnswer = ({int status, String? tag, Uint8List? body});

/// Takes and gives JSON, see src/adadesk/site.rs.
typedef AdaWindowsRequest = Future<String> Function(String request);

class AdaSiteClient {
  /// [isEnabled] is asked once more before Windows makes a request.
  /// [askWindows] is null where there is no Windows; tests give their own.
  AdaSiteClient({
    required this.isEnabled,
    required this.newClient,
    AdaWindowsRequest? askWindows,
    void Function(String line)? log,
  })  : _askWindows = askWindows ?? (Platform.isWindows ? _windows : null),
        _log = log ?? _toLog;

  final bool Function() isEnabled;
  final http.Client Function() newClient;
  final AdaWindowsRequest? _askWindows;
  final void Function(String line) _log;

  /// Windows has answered what Dart refused. Dart keeps the certificates it
  /// has read, so it would refuse until the next start.
  bool _useWindows = false;

  /// One at a time: each keeps a thread of the bridge busy.
  Future<void> _turn = Future.value();

  /// Why each address did not answer last, so that the log has it only once.
  final _failures = <String, String>{};

  static Future<String> _windows(String request) =>
      bind.mainGetCommon(key: 'adadesk-site:$request');

  static void _toLog(String line) {
    if (Platform.isWindows) {
      unawaited(bind
          .mainSetCommon(key: 'adadesk-site-log', value: line)
          .catchError((_) {}));
    } else {
      debugPrint('Adadesk site: $line');
    }
  }

  /// Null when there was no complete answer. [timeout] is that of Dart; Windows
  /// has its own, since it may have to download the root certificate first.
  Future<AdaSiteAnswer?> send(
    String method,
    Uri uri, {
    required Map<String, String> headers,
    String body = '',
    required int maxBytes,
    required Duration timeout,
  }) async {
    final askWindows = _askWindows;
    try {
      AdaSiteAnswer? answer;
      if (!_useWindows) {
        try {
          answer = await _ask(method, uri, headers, body, maxBytes, timeout);
        } on HandshakeException catch (e) {
          if (askWindows == null) rethrow;
          note(uri, '${adaFailure(e)}; asking Windows');
        }
      }
      if (answer == null) {
        answer = await _inTurn(() async {
          if (!isEnabled()) return null;
          return _parse(await askWindows!(jsonEncode({
            'method': method,
            'url': '$uri',
            'headers': headers,
            'body': body,
            'max': maxBytes,
          })));
        });
        if (answer == null) return null;
        _useWindows = true;
      }
      if (answer.status >= 300 && answer.status != 304) {
        note(uri, 'answered ${answer.status}');
      } else {
        _failures.remove(uri.path);
      }
      return answer;
    } catch (e) {
      note(uri, adaFailure(e));
      return null;
    }
  }

  /// Writes why [uri] brought nothing to the log, unless it is known already.
  void note(Uri uri, String reason) {
    if (_failures[uri.path] == reason) return;
    _failures[uri.path] = reason;
    _log('${uri.path}: $reason');
  }

  Future<T> _inTurn<T>(Future<T> Function() work) {
    final result = _turn.then((_) => work());
    _turn = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<AdaSiteAnswer> _ask(
      String method,
      Uri uri,
      Map<String, String> headers,
      String body,
      int maxBytes,
      Duration timeout) async {
    final client = newClient();
    try {
      final request = http.Request(method, uri)
        ..followRedirects = false
        ..headers.addAll(headers);
      if (body.isNotEmpty) request.bodyBytes = utf8.encode(body);
      return await _read(client, request, maxBytes).timeout(timeout);
    } finally {
      // Also cuts off a request that ran into the timeout.
      client.close();
    }
  }

  static Future<AdaSiteAnswer> _read(
      http.Client client, http.Request request, int maxBytes) async {
    final response = await client.send(request);
    final status = response.statusCode;
    final tag = response.headers['etag'];
    if (status != 200) return (status: status, tag: tag, body: Uint8List(0));
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      if (bytes.length > maxBytes) {
        return (status: status, tag: tag, body: null);
      }
    }
    return (status: status, tag: tag, body: bytes.takeBytes());
  }

  static AdaSiteAnswer _parse(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    final error = json['error'];
    if (error != null) throw _WindowsFailure('$error');
    final body = json['body'] as String?;
    return (
      status: json['status'] as int,
      tag: json['tag'] as String?,
      body: body == null ? null : base64Decode(body),
    );
  }
}

class _WindowsFailure implements Exception {
  _WindowsFailure(this.reason);
  final String reason;
}

/// [error] for the log: what went wrong, without addresses of this computer.
String adaFailure(Object error) => switch (error) {
      _WindowsFailure(:final reason) => 'Windows: $reason',
      TimeoutException() => 'no answer in time',
      TlsException(:final message, :final osError) =>
        '$message (${osError?.message ?? 'no reason given'})',
      SocketException(:final message, :final osError) =>
        '$message (${osError?.message ?? 'no reason given'})',
      http.ClientException(:final message) => message,
      _ => '${error.runtimeType}',
    };
