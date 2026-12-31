import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../vitrin_model.dart';

/// A picture from the server. Only its first frame is decoded, so nothing moves,
/// and the size in the header is checked before any pixel is unpacked.
@immutable
class AdaStillImage extends ImageProvider<AdaStillImage> {
  /// A small one out of the feed: 60 logical pixels on a 3x screen.
  const AdaStillImage(this.bytes)
      : maxSourceSide = kAdaThumbMaxSide,
        maxShortSide = 180;

  /// A logo, or the picture of a banner or a tab: at most 464 logical pixels wide.
  const AdaStillImage.large(this.bytes)
      : maxSourceSide = kVitrinImageMaxSide,
        maxShortSide = 640;

  final Uint8List bytes;

  /// Larger ones are refused.
  final int maxSourceSide;

  /// Larger ones are made smaller.
  final int maxShortSide;

  /// Its size as drawn, null when it cannot be.
  Future<Size?> measure() async {
    try {
      final info = await _load();
      final size =
          Size(info.image.width.toDouble(), info.image.height.toDouble());
      info.dispose();
      return size;
    } catch (_) {
      return null;
    }
  }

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
      other is AdaStillImage &&
      identical(other.bytes, bytes) &&
      other.maxSourceSide == maxSourceSide;

  @override
  int get hashCode => identityHashCode(bytes);
}
