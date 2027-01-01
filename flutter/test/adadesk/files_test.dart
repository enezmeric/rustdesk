import 'package:flutter_hbb/adadesk/files.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => AdaStrings.current = AdaStrings.tr);

  test('sizes and times', () {
    expect(adaFileSize(0), '0 B');
    expect(adaFileSize(16), '16 B');
    expect(adaFileSize(2048), '2 KB');
    expect(adaFileSize(24.73 * 1024 * 1024), '24,7 MB');
    expect(adaFileSize(512.4 * 1024), '512 KB');
    final time = DateTime(2027, 1, 1, 18, 5, 7);
    expect(adaFileTime(time), '01.01.2027 18:05');
    AdaStrings.current = AdaStrings.en;
    expect(adaFileSize(24.73 * 1024 * 1024), '24.7 MB');
    expect(adaFileTime(time), '2027-01-01 18:05');
  });

  test('folders of the user by the name that Windows shows', () {
    const user = ['C:\\', 'Users', 'Enez'];
    expect(adaFolderName('Desktop', user), 'Masaüstü');
    expect(adaFolderName('Users', const ['C:\\']), 'Kullanıcılar');
    expect(adaFolderName('Desktop', const ['D:\\']), 'Desktop');
    expect(adaFolderName('İşler', user), 'İşler');
    AdaStrings.current = AdaStrings.en;
    expect(adaFolderName('Desktop', user), 'Desktop');
  });

  test('a path shows whole parts only', () {
    const widths = [20.0, 60.0, 50.0, 70.0];
    expect(adaPathStart(widths, 200, 30), 0);
    expect(adaPathStart(widths, 199, 30), 2);
    expect(adaPathStart(widths, 150, 30), 2);
    expect(adaPathStart(widths, 149, 30), 3);
    // The last one stays, shortened.
    expect(adaPathStart(widths, 10, 30), 3);
    expect(adaPathStart(const [], 10, 30), 0);
  });
}
