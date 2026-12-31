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
