import 'dart:ui';

import 'package:flutter_hbb/adadesk/window_frame.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_test/flutter_test.dart';

AdaScreen _screen(double x, double width, double height, [double scale = 1]) =>
    (
      frame: Rect.fromLTWH(x, 0, width, height),
      work: Rect.fromLTWH(x, 0, width, height - 40 * scale),
      scale: scale
    );

void main() {
  final small = _screen(0, 1024, 768);
  final large = _screen(0, 1920, 1080);

  test('a window that was never moved counts as not saved', () {
    bool isFirst(Rect frame, AdaScreen screen) =>
        adaIsFirstFrame(frame, [screen.frame]);
    // As 1.7.2 left it on a screen of 1024x768, and one window further.
    const saved = Rect.fromLTWH(-10, 14, 1044, 740);
    expect(isFirst(saved, small), isTrue);
    expect(isFirst(saved.translate(kNewWindowOffset, kNewWindowOffset), small),
        isTrue);
    expect(
        isFirst(
            Rect.fromCenter(
                center: large.frame.center, width: 1300, height: 740),
            large),
        isTrue);
    // Moved, or given another size.
    expect(isFirst(saved.translate(0, -14), small), isFalse);
    expect(isFirst(const Rect.fromLTWH(310, 100, 1300, 740), large), isFalse);
    expect(
        isFirst(
            Rect.fromCenter(
                center: large.frame.center, width: 1200, height: 740),
            large),
        isFalse);
  });

  test('a saved frame comes back into the work area', () {
    // The close button was past the right edge.
    expect(adaFrameOnScreen(const Rect.fromLTWH(46, 70, 1044, 740), [small]),
        const Rect.fromLTRB(-8, 0, 1032, 736));
    expect(adaFrameOnScreen(const Rect.fromLTWH(1500, 900, 800, 600), [large]),
        const Rect.fromLTWH(1128, 448, 800, 600));
    // Snapped to a half of the screen, with its invisible borders.
    const half = Rect.fromLTRB(-7, 0, 967, 1047);
    expect(adaFrameOnScreen(half, [large]), half);
    // Across two screens, or wholly on the second one.
    final two = [large, _screen(1920, 2560, 1440, 1.5)];
    for (final frame in const [
      Rect.fromLTWH(1500, 100, 1000, 700),
      Rect.fromLTWH(2000, 600, 1500, 780),
    ]) {
      expect(adaFrameOnScreen(frame, two), frame);
    }
    expect(adaFrameOnScreen(half, const []), half);
  });

  test('what is saved from now on was chosen', () {
    final saved = LastWindowPosition(1044, 740, -10, 14, false, false);
    expect(
        LastWindowPosition.loadFromString(saved.toString())!.isChosen, isTrue);
    expect(
        LastWindowPosition.loadFromString(
                '{"width":1044.0,"height":740.0,"offsetWidth":-10.0,'
                '"offsetHeight":14.0,"isMaximized":false,"isFullscreen":false}')!
            .isChosen,
        isFalse);
  });

  test('labels share the room of the tabs', () {
    expect(adaLabelWidth([40, 92], 150), double.infinity);
    // The short one stays whole.
    expect(adaLabelWidth([40, 200], 150), 110);
    expect(adaLabelWidth([200, 40], 150), 110);
    expect(adaLabelWidth([200, 200], 150), 75);
    expect(adaLabelWidth([200], 150), 150);
    expect(adaLabelWidth([90, 90, 90, 90], 100), 40);
    expect(adaLabelWidth([], 100), double.infinity);
  });
}
