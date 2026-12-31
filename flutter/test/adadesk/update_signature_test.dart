// The sample is signed with a key made for it and thrown away; the real key
// signs only real versions.

import 'dart:convert';

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/update_signature.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinenacl/ed25519.dart';

const _key = 'W6WlebzHxOAXRFqh6D83EK2QrrgoFk2W5ppkHXTDek4=';
const _version = '9.9.9.9';
const _digest =
    '11fa7f5fd1a835df9f4c722e39ea491c14b6cd239d8889621af2a67701aa7857';
const _signature =
    'YmrwA3ICa+1L0NtyTz3mUlIdYjBKe7R8i31tiLdUHTL2b53agZcPGvGeMJLlsozgRxIQKCPf/4/96R6ZJdTzDw==';

/// What the main window asks, from the text of the feed on.
bool _available(
    {Object? version = _version,
    Object? digest = _digest,
    Object? signature = _signature,
    String current = '1.5.5.2',
    String key = _key}) {
  final feed = parseAdaFeed(jsonEncode({
    's': 2,
    if (version != null) 'surum': version,
    if (digest != null) 'ozet': digest,
    if (signature != null) 'imza': signature,
  }))!;
  return isAdaUpdateAvailable(feed, current, publicKey: key);
}

/// [text] with another character at [i].
String _changed(String text, int i, String characters) {
  final other =
      characters[(characters.indexOf(text[i]) + 1) % characters.length];
  return text.replaceRange(i, i + 1, other);
}

void main() {
  test('a signed newer version', () {
    expect(_available(), isTrue);
    expect(_available(), isTrue, reason: 'the remembered answer');
    expect(_available(current: _version), isFalse);
    expect(_available(current: '10.0.0.0'), isFalse);
  });

  test('not with the real key', () {
    expect(base64Decode(kAdaUpdatePublicKey), hasLength(32));
    expect(_available(key: kAdaUpdatePublicKey), isFalse);
    final feed = parseAdaFeed(jsonEncode(
        {'s': 2, 'surum': _version, 'ozet': _digest, 'imza': _signature}))!;
    expect(isAdaUpdateAvailable(feed, '1.5.5.2'), isFalse);
  });

  test('one changed character is enough', () {
    for (var i = 0; i < _version.length; i += 2) {
      expect(_available(version: _changed(_version, i, '0123456789')), isFalse,
          reason: 'version $i');
    }
    for (var i = 0; i < _digest.length; i++) {
      expect(
          _available(digest: _changed(_digest, i, '0123456789abcdef')), isFalse,
          reason: 'digest $i');
    }
    const base64 =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    for (var i = 0; i < 86; i++) {
      expect(_available(signature: _changed(_signature, i, base64)), isFalse,
          reason: 'signature $i');
    }
  });

  group('oldest safe version', () {
    // Made for this run only.
    final signer = SigningKey.generate();
    final key = base64Encode(signer.verifyKey.asTypedList);
    String sign(String text) => base64Encode(signer
        .sign(Uint8List.fromList(utf8.encode(text)))
        .signature
        .asTypedList);
    bool needed(
        {Object? version = '1.5.5.3',
        Object? signature,
        String current = '1.5.5.2',
        String? by}) {
      final feed = parseAdaFeed(jsonEncode({
        's': 2,
        'enAz': version,
        'enAzImza': signature ?? sign('adadesk-enaz-1\n$version\n')
      }))!;
      return isAdaSecurityUpdate(feed, current, publicKey: by ?? key);
    }

    test('signed and newer than this one', () {
      expect(needed(), isTrue);
      expect(needed(current: '1.5.5.3'), isFalse);
      expect(needed(current: '1.5.5.10'), isFalse);
      expect(needed(version: '1.5.5.10'), isTrue);
    });

    test('nothing else counts', () {
      expect(needed(by: kAdaUpdatePublicKey), isFalse);
      expect(needed(signature: ''), isFalse);
      expect(needed(signature: 5), isFalse);
      expect(needed(version: 'x'), isFalse);
      expect(needed(version: null), isFalse);
      // Signatures for something else.
      for (final text in [
        'adadesk-enaz-1\n1.5.5.4\n',
        'adadesk-enaz-1\n1.5.5.3',
        'adadesk-surum-1\n1.5.5.3\n',
        'adadesk-surum-1\n1.5.5.3\n$_digest\n',
        '1.5.5.3',
      ]) {
        expect(needed(signature: sign(text)), isFalse, reason: text);
      }
      expect(isAdaSecurityUpdate(AdaFeed.empty, '1.5.5.2'), isFalse);
    });

    test('and it does not stand for a new version', () {
      final feed = parseAdaFeed(jsonEncode({
        's': 2,
        'surum': '1.5.5.3',
        'ozet': _digest,
        'imza': sign('adadesk-enaz-1\n1.5.5.3\n')
      }))!;
      expect(isAdaUpdateAvailable(feed, '1.5.5.2', publicKey: key), isFalse);
    });
  });

  test('missing or broken fields never throw', () {
    for (final signature in [
      null,
      '',
      7,
      [],
      'x',
      '****',
      '=' * 88,
      'ş' * 88,
      base64Encode(List.filled(63, 0)),
      base64Encode(List.filled(64, 0)),
      base64Encode(List.filled(64, 255)),
      base64Encode(List.filled(65, 0)),
      _signature.substring(0, 86),
      '$_signature ',
      '$_signature\n',
    ]) {
      expect(_available(signature: signature), isFalse, reason: '$signature');
    }
    for (final digest in [
      null,
      '',
      7,
      _digest.toUpperCase(),
      _digest.substring(1),
      '${_digest}0',
      '$_digest\n',
    ]) {
      expect(_available(digest: digest), isFalse, reason: '$digest');
    }
    for (final version in [
      null,
      '',
      9,
      '9',
      '9.9.9.9.9',
      '9999.9',
      '9..9',
      'v9.9.9.9',
      '9.9.9.9\n',
      ' 9.9.9.9',
      '٩.9.9.9',
    ]) {
      expect(_available(version: version), isFalse, reason: '$version');
    }
    for (final key in ['', 'x', '****', base64Encode(List.filled(31, 1))]) {
      expect(_available(key: key), isFalse, reason: key);
    }
    expect(isAdaUpdateAvailable(AdaFeed.empty, '1.5.5.2'), isFalse);
    expect(
        isAdaUpdateAvailable(const AdaFeed(version: _version), 'x'), isFalse);
  });
}
