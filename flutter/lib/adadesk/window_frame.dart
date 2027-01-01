// Where a window may come back to. Everything in the physical pixels of Windows.

import 'dart:math' as math;
import 'dart:ui';

import '../consts.dart';

/// [work] is the [frame] without the taskbar.
typedef AdaScreen = ({Rect frame, Rect work, double scale});

/// Whether [frame] is only where a session window was first put, and no choice
/// of the user: versions up to 1.7.2 saved it all the same. That is a size of
/// 1280x720 and 20 more for each window, no larger than the screen with its
/// borders, in the middle of the screen or some [kNewWindowOffset]s off it.
bool adaIsFirstFrame(Rect frame, Iterable<Rect> screens) {
  bool isSize(double size, double first, double screen) => first <= screen
      ? (size - first).abs() <= 1
      : size >= screen - 1 && size <= screen + 80;
  for (final screen in screens) {
    final off = frame.center - screen.center;
    final steps = (off.dx / kNewWindowOffset).round();
    if (steps < 0 ||
        (off.dx - steps * kNewWindowOffset).abs() > 2 ||
        (off.dy - steps * kNewWindowOffset).abs() > 2) {
      continue;
    }
    for (var more = 0; more <= 400; more += 20) {
      if (isSize(frame.width, 1280.0 + more, screen.width) &&
          isSize(frame.height, 720.0 + more, screen.height)) {
        return true;
      }
    }
  }
  return false;
}

/// The most a tab label may take when labels as wide as [wanted] share [room]:
/// the short ones keep their width, only the longer ones are cut.
double adaLabelWidth(List<double> wanted, double room) {
  final widths = [...wanted]..sort();
  for (var i = 0; i < widths.length; i++) {
    final share = room / (widths.length - i);
    if (widths[i] > share) return math.max(share, 40);
    room -= widths[i];
  }
  return double.infinity;
}

/// [frame] as it is when all its corners are on a screen, else moved into the
/// screen that shows most of it, and no larger than that.
Rect adaFrameOnScreen(Rect frame, List<AdaScreen> screens) {
  if (screens.isEmpty) return frame;
  // Windows counts the invisible borders at the sides and below to the window.
  final areas = [
    for (final s in screens)
      Rect.fromLTRB(s.work.left - 8 * s.scale, s.work.top,
          s.work.right + 8 * s.scale, s.work.bottom + 8 * s.scale)
  ];
  bool isOn(Offset corner) => areas.any((a) =>
      corner.dx >= a.left &&
      corner.dx <= a.right &&
      corner.dy >= a.top &&
      corner.dy <= a.bottom);
  if ([frame.topLeft, frame.topRight, frame.bottomLeft, frame.bottomRight]
      .every(isOn)) {
    return frame;
  }
  double shown(Rect area) {
    final part = frame.intersect(area);
    return part.width <= 0 || part.height <= 0 ? 0 : part.width * part.height;
  }

  final area = areas.reduce((a, b) => shown(b) > shown(a) ? b : a);
  final width = math.min(frame.width, area.width);
  final height = math.min(frame.height, area.height);
  return Rect.fromLTWH(
      frame.left.clamp(area.left, area.right - width).toDouble(),
      frame.top.clamp(area.top, area.bottom - height).toDouble(),
      width,
      height);
}
