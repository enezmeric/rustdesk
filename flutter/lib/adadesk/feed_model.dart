// The feed of the Adadesk site (schema 2): the published version and the vitrin.
// Pure Dart, no Flutter. Fields that this version does not know are ignored.

import 'dart:convert';

import 'update_signature.dart';
import 'vitrin_model.dart';

export 'vitrin_model.dart';

const int kAdaFeedSchema = 2;
const int kAdaFeedMaxBytes = 300 * 1024;

/// How long to wait between two requests: what the server says, within limits.
const Duration kAdaRefreshDefault = Duration(minutes: 15);
const Duration kAdaRefreshMin = Duration(minutes: 5);
const Duration kAdaRefreshMax = Duration(hours: 12);

const String kAdaHomeUrl = 'https://adadesk.kktc.co/';
const String kAdaKktcUrl = 'https://adadesk.kktc.co/git/k?k=uygulama';

class AdaFeed {
  const AdaFeed({
    this.version = '',
    this.digest = '',
    this.signature = '',
    this.minVersion = '',
    this.minSignature = '',
    this.vitrin,
    this.refresh = kAdaRefreshDefault,
  });

  static const empty = AdaFeed();

  /// Latest published Adadesk version, or empty. Not to be believed before
  /// [isAdaUpdateAvailable] has checked it.
  final String version;

  /// SHA-256 of its setup file, and the signature over both.
  final String digest;
  final String signature;

  /// Versions below this one have a security problem, with its own signature.
  /// Not to be believed before [isAdaSecurityUpdate] has checked it.
  final String minVersion;
  final String minSignature;

  /// Null when the server shows nothing.
  final Vitrin? vitrin;

  /// From [kAdaRefreshMin] to [kAdaRefreshMax].
  final Duration refresh;
}

/// Null when the body is not a schema 2 feed at all.
AdaFeed? parseAdaFeed(String body) {
  final Object? root;
  try {
    root = jsonDecode(body);
  } on FormatException {
    return null;
  }
  if (root is! Map<String, dynamic>) return null;
  final schema = root['s'];
  if (schema is! int || schema != kAdaFeedSchema) return null;
  return AdaFeed(
    version: _version(root['surum']),
    digest: _short(root['ozet'], 64),
    signature: _short(root['imza'], 88),
    minVersion: _version(root['enAz']),
    minSignature: _short(root['enAzImza'], 88),
    vitrin: parseVitrin(root['vitrin']),
    refresh: _refresh(root['yenile']),
  );
}

/// Compares "1.5.5.1" like versions part by part; missing parts are zero.
int compareAdaVersions(String a, String b) {
  List<int> parts(String v) =>
      v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// Whether the feed announces a version newer than [current], signed with our
/// key. Tests give a [publicKey] of their own.
bool isAdaUpdateAvailable(AdaFeed feed, String current,
        {String publicKey = kAdaUpdatePublicKey}) =>
    isAdaVersion(feed.version) &&
    compareAdaVersions(feed.version, current) > 0 &&
    isAdaUpdateSigned(
        version: feed.version,
        digest: feed.digest,
        signature: feed.signature,
        publicKey: publicKey);

/// Whether [current] is below the oldest version that is still safe, signed with
/// our key as well.
bool isAdaSecurityUpdate(AdaFeed feed, String current,
        {String publicKey = kAdaUpdatePublicKey}) =>
    isAdaVersion(feed.minVersion) &&
    compareAdaVersions(current, feed.minVersion) < 0 &&
    isAdaMinimumSigned(
        version: feed.minVersion,
        signature: feed.minSignature,
        publicKey: publicKey);

Duration _refresh(Object? value) => value is num
    ? Duration(
        seconds: value
            .clamp(kAdaRefreshMin.inSeconds, kAdaRefreshMax.inSeconds)
            .round())
    : kAdaRefreshDefault;

String _version(Object? value) =>
    value is String && isAdaVersion(value) ? value : '';

String _short(Object? value, int max) =>
    value is String && value.length <= max ? value : '';
