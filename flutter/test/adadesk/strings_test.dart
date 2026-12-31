import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tr = AdaStrings.tr;
  const en = AdaStrings.en;

  test('language: Turkish, otherwise English', () {
    for (final code in ['tr', 'tr_TR', 'tr-TR', 'TR']) {
      expect(AdaStrings.forLanguage(code), same(tr));
    }
    for (final code in ['en', 'de', 'zh_CN', '', 'trv']) {
      expect(AdaStrings.forLanguage(code), same(en));
    }
  });

  test('relative time', () {
    final now = DateTime.utc(2026, 12, 31, 12);
    String ago(Duration d, [AdaStrings s = tr]) =>
        s.relativeTime(now.subtract(d), now);
    expect(ago(Duration.zero), 'az önce');
    expect(ago(const Duration(seconds: 59)), 'az önce');
    expect(ago(const Duration(minutes: 1)), '1 dk önce');
    expect(ago(const Duration(minutes: 59, seconds: 59)), '59 dk önce');
    expect(ago(const Duration(hours: 1)), '1 saat önce');
    expect(ago(const Duration(hours: 23, minutes: 59)), '23 saat önce');
    expect(ago(const Duration(hours: 24)), 'dün');
    expect(ago(const Duration(hours: 47)), 'dün');
    expect(ago(const Duration(hours: 48)), '2 gün önce');
    expect(ago(const Duration(days: 40)), '40 gün önce');
    expect(ago(const Duration(minutes: -3)), 'az önce');
    expect(ago(const Duration(hours: -3)), '');
    expect(ago(const Duration(hours: 2), en), '2 h ago');
    // The zone of the feed does not matter.
    expect(tr.relativeTime(DateTime.parse('2026-12-31T13:00:00+03:00'), now),
        '2 saat önce');
  });

  test('length of a session', () {
    expect(
        tr.sessionLength(const Duration(seconds: 59)), 'Kısa bir bağlantıydı');
    expect(tr.sessionLength(const Duration(minutes: 12, seconds: 50)),
        '12 dakika sürdü');
    expect(tr.sessionLength(const Duration(hours: 2)), '2 saat sürdü');
    expect(tr.sessionLength(const Duration(hours: 1, minutes: 5)),
        '1 saat 5 dakika sürdü');
    expect(en.sessionLength(const Duration(hours: 1, minutes: 5)),
        'It lasted 1 hour 5 minutes');
  });

  test('invitation text', () {
    expect(
        tr.invitation('123 456 789'),
        'Adadesk numaram: 123 456 789\n'
        "Bilgisayarıma bağlanmak için Adadesk'i aç, bu numarayı yaz ve Bağlan'a bas.\n"
        "Adadesk'i indir: https://adadesk.kktc.co");
  });
}
