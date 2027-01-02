import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_hbb/adadesk/widgets/still_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _png(int red) {
  final picture = img.Image(width: 8, height: 8);
  img.fill(picture, color: img.ColorRgb8(red, 0, 0));
  return img.encodePng(picture);
}

void main() {
  test('the same content in another list is the same picture', () {
    final bytes = _png(10);
    final a = AdaStillImage(bytes);
    final b = AdaStillImage(Uint8List.fromList(bytes));
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('another content or another decode size is another picture', () {
    final bytes = _png(10);
    expect(AdaStillImage(bytes), isNot(AdaStillImage(_png(200))));
    final changed = Uint8List.fromList(bytes)..[bytes.length - 1] ^= 1;
    expect(AdaStillImage(bytes), isNot(AdaStillImage(changed)));
    expect(AdaStillImage(bytes), isNot(AdaStillImage.large(bytes)));
  });

  testWidgets('what is decoded is used again for the same content',
      (tester) async {
    final cache = PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final first = _png(10);

    Future<ui.Image> show(Uint8List bytes) async {
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Image(image: AdaStillImage(bytes), gaplessPlayback: true),
      ));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      return tester.widget<RawImage>(find.byType(RawImage)).image!;
    }

    final decoded = await show(first);
    final again = await show(Uint8List.fromList(first));
    expect(again.isCloneOf(decoded), isTrue);
    expect(cache.currentSize, 1);

    // Gone from the screen and back: still out of the cache.
    await tester.pumpWidget(const SizedBox());
    final back = await show(Uint8List.fromList(first));
    expect(back.isCloneOf(decoded), isTrue);
    expect(cache.currentSize, 1);

    final other = await show(_png(200));
    expect(other.isCloneOf(decoded), isFalse);
    expect(cache.currentSize, 2);
  });
}
