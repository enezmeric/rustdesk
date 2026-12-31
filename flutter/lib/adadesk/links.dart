// Every address Adadesk opens in the browser goes through openAdaUrl.

import 'package:url_launcher/url_launcher.dart';

import 'feed_model.dart';

const String kAdaPrivacyUrl = 'https://adadesk.kktc.co/gizlilik';
const String kAdaSourceUrl = 'https://github.com/enezmeric/rustdesk';

const Set<String> _fixedUrls = {
  kAdaHomeUrl,
  kAdaPrivacyUrl,
  kAdaSourceUrl,
};

/// A fixed address of the app, or one under the feed's own prefix.
bool isAdaUrlAllowed(String url) =>
    _fixedUrls.contains(url) || isAdaFeedLink(url);

/// Opens [url] in the browser; anything not allowed is silently ignored.
Future<bool> openAdaUrl(String url,
    {Future<bool> Function(Uri uri)? launcher}) async {
  if (!isAdaUrlAllowed(url)) return false;
  try {
    return await (launcher ?? _launch)(Uri.parse(url));
  } catch (_) {
    return false;
  }
}

Future<bool> _launch(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);
