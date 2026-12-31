// The signatures of the "new version" and "security update" notices. Pure Dart,
// no Flutter.
// Whoever takes over the feed's server can write any version into it, but not
// a signature that fits the key below.

import 'dart:convert';

import 'package:pinenacl/ed25519.dart';

/// Ed25519, 32 bytes in base64. Its private half signs in `site/araclar`.
const String kAdaUpdatePublicKey =
    'OpNAvRCx9MsLsLtFd8iIcxWvWtZLk9+DHJyl1BOEqIU=';

final _version = RegExp(r'^[0-9]{1,3}(\.[0-9]{1,3}){1,3}$');
final _digest = RegExp(r'^[0-9a-f]{64}$');

/// Two to four numbers of up to three digits: "1.5.5.4".
bool isAdaVersion(String version) => _version.hasMatch(version);

/// Asked with every rebuild of the page, and an answer takes milliseconds.
final _answers = <String, bool>{};

/// Whether [signature] (base64) by [publicKey] covers this [version] together
/// with [digest], the SHA-256 of its setup file. Never throws.
bool isAdaUpdateSigned({
  required String version,
  required String digest,
  required String signature,
  String publicKey = kAdaUpdatePublicKey,
}) =>
    isAdaVersion(version) &&
    _digest.hasMatch(digest) &&
    _isSigned('adadesk-surum-1\n$version\n$digest\n', signature, publicKey);

/// The same for the oldest [version] that is still safe.
bool isAdaMinimumSigned({
  required String version,
  required String signature,
  String publicKey = kAdaUpdatePublicKey,
}) =>
    isAdaVersion(version) &&
    _isSigned('adadesk-enaz-1\n$version\n', signature, publicKey);

bool _isSigned(String message, String signature, String publicKey) {
  if (_answers.length > 8) _answers.clear();
  return _answers['$message$signature $publicKey'] ??=
      _verify(message, signature, publicKey);
}

bool _verify(String message, String signature, String publicKey) {
  try {
    final bytes = base64Decode(signature);
    final key = base64Decode(publicKey);
    if (bytes.length != 64 || key.length != 32) return false;
    return VerifyKey(key).verify(
      signature: Signature(bytes),
      message: utf8.encode(message),
    );
  } catch (_) {
    // The package throws when the signature does not fit.
    return false;
  }
}
