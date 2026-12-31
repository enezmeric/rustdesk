// The signature of the "new version" notice. Pure Dart, no Flutter.
// Whoever takes over the feed's server can write any version into it, but not
// a signature that fits the key below.

import 'dart:convert';

import 'package:pinenacl/ed25519.dart';

/// Ed25519, 32 bytes in base64. Its private half signs in `site/araclar`.
const String kAdaUpdatePublicKey =
    'OpNAvRCx9MsLsLtFd8iIcxWvWtZLk9+DHJyl1BOEqIU=';

final _version = RegExp(r'^[0-9]{1,3}(\.[0-9]{1,3}){1,3}$');
final _digest = RegExp(r'^[0-9a-f]{64}$');

/// Two to four numbers of up to three digits: "1.5.5.2".
bool isAdaVersion(String version) => _version.hasMatch(version);

(String, bool) _last = ('', false);

/// Whether [signature] (base64) by [publicKey] covers this [version] together
/// with [digest], the SHA-256 of its setup file. Never throws.
bool isAdaUpdateSigned({
  required String version,
  required String digest,
  required String signature,
  String publicKey = kAdaUpdatePublicKey,
}) {
  if (!isAdaVersion(version) || !_digest.hasMatch(digest)) return false;
  // Asked with every rebuild of the page, and the answer takes milliseconds.
  final question = '$version $digest $signature $publicKey';
  if (_last.$1 != question) {
    _last = (question, _verify('$version\n$digest\n', signature, publicKey));
  }
  return _last.$2;
}

bool _verify(String signed, String signature, String publicKey) {
  try {
    final bytes = base64Decode(signature);
    final key = base64Decode(publicKey);
    if (bytes.length != 64 || key.length != 32) return false;
    return VerifyKey(key).verify(
      signature: Signature(bytes),
      message: utf8.encode('adadesk-surum-1\n$signed'),
    );
  } catch (_) {
    // The package throws when the signature does not fit.
    return false;
  }
}
