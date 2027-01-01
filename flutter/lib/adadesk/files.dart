// Sizes, times and folders as the file window shows them.

import 'strings.dart';

/// "16 B", "24,7 MB".
String adaFileSize(double bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var unit = 0;
  while (bytes >= 1024 && unit < units.length - 1) {
    bytes /= 1024;
    unit++;
  }
  var number = bytes.toStringAsFixed(unit == 0 || bytes >= 100 ? 0 : 1);
  if (number.endsWith('.0')) number = number.substring(0, number.length - 2);
  if (AdaStrings.current.isTurkish) number = number.replaceAll('.', ',');
  return '$number ${units[unit]}';
}

/// To the minute: "01.01.2027 18:55"; in English "2027-01-01 18:55".
String adaFileTime(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  final date = AdaStrings.current.isTurkish
      ? '${two(time.day)}.${two(time.month)}.${time.year}'
      : '${time.year}-${two(time.month)}-${two(time.day)}';
  return '$date ${two(time.hour)}:${two(time.minute)}';
}

/// What Windows and macOS themselves call the folder [name] in [parents], the
/// parts of its path. It is only shown so; the path keeps the real name.
String adaFolderName(String name, List<String> parents) {
  if (!AdaStrings.current.isTurkish) return name;
  if (parents.length == 1) {
    return name == 'Users' ? 'Kullanıcılar' : name;
  }
  if (parents.length != 3 || parents[1] != 'Users') return name;
  return const {
        'Desktop': 'Masaüstü',
        'Documents': 'Belgeler',
        'Downloads': 'İndirilenler',
        'Music': 'Müzik',
        'Pictures': 'Resimler',
        'Videos': 'Videolar',
      }[name] ??
      name;
}

/// The first part of a path to show, so that all from there on fit [room]: a
/// part is never cut in half. [more] is the width of the sign for the rest.
int adaPathStart(List<double> widths, double room, double more) {
  if (widths.fold(0.0, (sum, width) => sum + width) <= room) return 0;
  // The last one stays in any case.
  var start = widths.length - 1;
  var used = more + widths[start];
  while (start > 0 && used + widths[start - 1] <= room) {
    used += widths[--start];
  }
  return start;
}
