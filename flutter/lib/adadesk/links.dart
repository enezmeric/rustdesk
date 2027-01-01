// Every address Adadesk opens in the browser goes through openAdaUrl.

import 'package:url_launcher/url_launcher.dart';

import 'feed_model.dart';
import 'strings.dart';

const String kAdaTermsUrl = 'https://adadesk.kktc.co/kullanim-sartlari';
const String kAdaPrivacyUrl = 'https://adadesk.kktc.co/gizlilik';
const String kAdaTermsUrlEn = 'https://adadesk.kktc.co/terms';
const String kAdaPrivacyUrlEn = 'https://adadesk.kktc.co/privacy';
const String kAdaLicenseUrl = 'https://adadesk.kktc.co/lisans';

const Set<String> _fixedUrls = {
  kAdaHomeUrl,
  kAdaTermsUrl,
  kAdaPrivacyUrl,
  kAdaTermsUrlEn,
  kAdaPrivacyUrlEn,
  kAdaLicenseUrl,
};

/// The legal pages in the language of the texts of the app, which is English for
/// every language but Turkish.
String get adaTermsUrl =>
    AdaStrings.current.isTurkish ? kAdaTermsUrl : kAdaTermsUrlEn;
String get adaPrivacyUrl =>
    AdaStrings.current.isTurkish ? kAdaPrivacyUrl : kAdaPrivacyUrlEn;

/// A fixed address of the app, or one under the feed's own prefix.
bool isAdaUrlAllowed(String url) =>
    _fixedUrls.contains(url) || isAdaFeedLink(url);

/// The picture sent by whoever is connecting, only if it is inside the message.
/// Fetching an address chosen by them, before they are even accepted, would show
/// them our IP address and send a request to any place in the local network.
String adaPeerAvatar(String avatar) =>
    avatar.trimLeft().startsWith('data:image/') ? avatar : '';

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
