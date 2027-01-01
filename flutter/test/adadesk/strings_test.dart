import 'dart:io';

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
        'AdaDesk numaram: 123 456 789\n'
        "Bilgisayarıma bağlanmak için AdaDesk'i aç, bu numarayı yaz ve Bağlan'a bas.\n"
        "AdaDesk'i indir: https://adadesk.kktc.co");
  });

  test('tab of a connection for files', () {
    expect(AdaStrings.tr.fileTab('Enez1'), 'Dosya · Enez1');
    expect(AdaStrings.en.fileTab('Enez1'), 'Files · Enez1');
    expect(AdaStrings.tr.fileTab('DESKTOP-7F3KQ2L'), 'Dosya · DESKTOP-7F3KQ2L');
  });

  test('the name is spelled "AdaDesk" in every text', () {
    final source = File('lib/adadesk/strings.dart').readAsStringSync();
    expect(source, contains("const String kAdaDisplayName = 'AdaDesk';"));
    // Only a comment names the other spelling.
    final code = source.split('\n').where((x) => !x.trim().startsWith('//'));
    expect(code.where((x) => x.contains('Adadesk')), isEmpty);
    expect(tr.setupTitle, 'AdaDesk kurulumu');
    expect(tr.installTitle, "AdaDesk'i bu bilgisayara kur");
    expect(tr.adadeskVersion('1.6'), 'AdaDesk sürümü: 1.6');
    expect(en.adadeskVersion('1.6'), 'AdaDesk version: 1.6');
  });
}
