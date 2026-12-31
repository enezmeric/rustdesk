// The KKTC.co feed (schema 2): model and validation. Pure Dart, no Flutter.
// Whatever does not fit the contract is dropped here, so the widgets can draw
// what they get without checking again.

import 'dart:convert';
import 'dart:typed_data';

import 'update_signature.dart';

const int kAdaFeedSchema = 2;
const int kAdaFeedMaxBytes = 300 * 1024;
const int kAdaThumbMaxChars = 24000;
const int kAdaThumbMaxBytes = 16 * 1024;

const String kAdaHomeUrl = 'https://adadesk.kktc.co/';
const String kAdaLinkPrefix = 'https://adadesk.kktc.co/git/';
const String kAdaKktcUrl = 'https://adadesk.kktc.co/git/k?k=uygulama';

class AdaFeedItem {
  const AdaFeedItem(
      {required this.title,
      required this.url,
      this.price,
      this.time,
      this.thumb});

  final String title;
  final String url;

  /// Ads only.
  final String? price;

  /// News only.
  final DateTime? time;

  /// JPEG, PNG or WebP bytes.
  final Uint8List? thumb;
}

class AdaAnnouncement {
  const AdaAnnouncement(
      {required this.title, required this.text, required this.url});

  final String title;
  final String text;
  final String url;
}

class AdaDaily {
  const AdaDaily({required this.label, required this.value, required this.url});

  final String label;
  final String value;
  final String url;
}

class AdaFeed {
  const AdaFeed({
    this.version = '',
    this.digest = '',
    this.signature = '',
    this.news = const [],
    this.ads = const [],
    this.announcement,
    this.daily = const [],
  });

  static const empty = AdaFeed();

  /// Latest published Adadesk version, or empty. Not to be believed before
  /// [isAdaUpdateAvailable] has checked it.
  final String version;

  /// SHA-256 of its setup file, and the signature over both.
  final String digest;
  final String signature;
  final List<AdaFeedItem> news;
  final List<AdaFeedItem> ads;
  final AdaAnnouncement? announcement;
  final List<AdaDaily> daily;

  /// Nothing to list. The banner and the daily values do not count.
  bool get isEmpty => news.isEmpty && ads.isEmpty;

  /// Two news and one ad; when one kind is short the other fills in.
  List<AdaFeedItem> get highlights {
    final adCount = ads.isEmpty ? 0 : 1;
    final first = news.take(3 - adCount).toList();
    return [...first, ...ads.take(3 - first.length)];
  }

  /// One news and one ad, for when there is only room for two.
  List<AdaFeedItem> get shortHighlights => news.isEmpty || ads.isEmpty
      ? highlights.take(2).toList()
      : [news.first, ads.first];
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
    news: _list(root['haber'], 5, (m) => _item(m, isAd: false)),
    ads: _list(root['ilan'], 5, (m) => _item(m, isAd: true)),
    announcement: _announcement(root['duyuru']),
    daily: _list(root['gunluk'], 4, _daily),
  );
}

/// True only for addresses under [kAdaLinkPrefix].
bool isAdaFeedLink(String url) {
  if (url.length > 512 || !url.startsWith(kAdaLinkPrefix)) return false;
  // Printable ASCII without quotes, angle brackets or a backslash.
  if (!RegExp(r'^[!#-;=?-\[\]_a-z~]+$').hasMatch(url)) return false;
  final uri = Uri.tryParse(url);
  // Parsing resolves "/../", so the prefix is checked on the result as well.
  return uri != null && uri.toString().startsWith(kAdaLinkPrefix);
}

enum AdaImageType { jpeg, png, webp }

/// Type by the leading bytes, null when it is none of the three.
AdaImageType? adaImageType(List<int> bytes) {
  bool at(int offset, List<int> expected) {
    if (bytes.length < offset + expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (bytes[offset + i] != expected[i]) return false;
    }
    return true;
  }

  if (at(0, const [0xFF, 0xD8, 0xFF])) return AdaImageType.jpeg;
  if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return AdaImageType.png;
  }
  if (at(0, const [0x52, 0x49, 0x46, 0x46]) &&
      at(8, const [0x57, 0x45, 0x42, 0x50])) {
    return AdaImageType.webp;
  }
  return null;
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

List<T> _list<T>(
    Object? value, int max, T? Function(Map<String, dynamic>) convert) {
  if (value is! List) return const [];
  final result = <T>[];
  for (final entry in value) {
    if (result.length == max) break;
    if (entry is! Map<String, dynamic>) continue;
    final converted = convert(entry);
    if (converted != null) result.add(converted);
  }
  return List.unmodifiable(result);
}

AdaFeedItem? _item(Map<String, dynamic> m, {required bool isAd}) {
  final title = _shorten(_plain(m['b']), 90);
  final url = _link(m['u']);
  if (title.isEmpty || url == null) return null;
  final price = isAd ? _plain(m['f']) : '';
  final time = m['z'];
  return AdaFeedItem(
    title: title,
    url: url,
    // A cut price would be a wrong price.
    price: price.isEmpty || price.runes.length > 24 ? null : price,
    time: !isAd && time is String && time.length <= 40
        ? DateTime.tryParse(time)
        : null,
    thumb: _thumb(m['g']),
  );
}

AdaAnnouncement? _announcement(Object? value) {
  if (value is! Map<String, dynamic>) return null;
  final title = _shorten(_plain(value['b']), 60);
  final url = _link(value['u']);
  if (title.isEmpty || url == null) return null;
  return AdaAnnouncement(
      title: title, text: _shorten(_plain(value['a']), 110), url: url);
}

AdaDaily? _daily(Map<String, dynamic> m) {
  final label = _shorten(_plain(m['e']), 18);
  final value = _plain(m['d']);
  final url = _link(m['u']);
  if (label.isEmpty || value.isEmpty || value.runes.length > 14) return null;
  return url == null ? null : AdaDaily(label: label, value: value, url: url);
}

String? _link(Object? value) =>
    value is String && isAdaFeedLink(value) ? value : null;

String _version(Object? value) =>
    value is String && isAdaVersion(value) ? value : '';

String _short(Object? value, int max) =>
    value is String && value.length <= max ? value : '';

Uint8List? _thumb(Object? value) {
  if (value is! String || value.isEmpty || value.length > kAdaThumbMaxChars) {
    return null;
  }
  try {
    final bytes = base64Decode(value);
    if (bytes.length > kAdaThumbMaxBytes) return null;
    return adaImageType(bytes) == null ? null : bytes;
  } on FormatException {
    return null;
  }
}

// Control characters, zero width and text direction marks.
final _control = RegExp(
    '[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u2028-\u202E\u2060-\u206F\uFEFF]');
final _spaces = RegExp(r'\s+');

String _plain(Object? value) {
  if (value is! String) return '';
  // Line breaks and tabs separate words, the rest simply goes.
  return value
      .replaceAll(_spaces, ' ')
      .replaceAll(_control, '')
      .replaceAll(_spaces, ' ')
      .trim();
}

String _shorten(String text, int max) {
  final runes = text.runes;
  if (runes.length <= max) return text;
  return '${String.fromCharCodes(runes.take(max - 1)).trimRight()}…';
}
