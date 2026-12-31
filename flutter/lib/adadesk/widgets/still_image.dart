import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A small picture out of the feed. Only its first frame is decoded, so nothing
/// moves, and the size in the header is checked before any pixel is unpacked.
@immutable
class AdaStillImage extends ImageProvider<AdaStillImage> {
  const AdaStillImage(this.bytes);

  /// Real ones have about 140 px on the short side.
  static const int maxSourceSide = 1024;

  /// 60 logical pixels on a 3x screen.
  static const int maxShortSide = 180;

  final Uint8List bytes;

  @override
  Future<AdaStillImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
          AdaStillImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final width = descriptor.width, height = descriptor.height;
      if (math.max(width, height) > maxSourceSide) {
        throw StateError('Picture of $width x $height is too large');
      }
      final wide = width > height;
      final shrink = math.min(width, height) > maxShortSide;
      codec = await descriptor.instantiateCodec(
        targetWidth: shrink && !wide ? maxShortSide : null,
        targetHeight: shrink && wide ? maxShortSide : null,
      );
      return ImageInfo(image: (await codec.getNextFrame()).image);
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AdaStillImage && identical(other.bytes, bytes);

  @override
  int get hashCode => identityHashCode(bytes);
}
