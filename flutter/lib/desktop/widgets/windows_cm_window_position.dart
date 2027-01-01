import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;

/// Adadesk: where the connection window of [size] belongs in [workArea]: at the
/// bottom right, just above the taskbar. One that the user has [moved] keeps
/// its top right corner there. All in physical pixels.
Rect windowsCmWindowBounds(Size size, Rect workArea, {Rect? moved}) {
  final width = math.min(size.width, workArea.width);
  final height = math.min(size.height, workArea.height);
  final left = (moved?.right ?? workArea.right) - width;
  final top = moved?.top ?? workArea.bottom - height;
  return Rect.fromLTWH(
    left.clamp(workArea.left, workArea.right - width).toDouble(),
    top.clamp(workArea.top, workArea.bottom - height).toDouble(),
    width,
    height,
  );
}

/// [moved] is whether the user has dragged the window: then it stays on its
/// screen, otherwise it is on the primary one.
Future<void> setWindowsCmWindowBounds(Size size, {bool moved = false}) async {
  window_size.PlatformWindow? window;
  window_size.Screen? screen;
  try {
    window = await window_size.getWindowInfo();
    screen = window.screen;
    if (!moved) {
      for (final s in await window_size.getScreenList()) {
        // The primary screen is the origin of the coordinates of Windows.
        if (s.frame.topLeft == Offset.zero) screen = s;
      }
    }
  } catch (e) {
    debugPrint('Failed to get the CM window screen: $e');
  }
  if (window == null || screen == null) {
    await windowManager.setSizeAlignment(size, Alignment.bottomRight);
    return;
  }

  // Between screens of a different scale Windows resizes a window by itself, so
  // it has to be over there before it gets its size.
  final crosses = !moved && window.scaleFactor != screen.scaleFactor;
  final scale = crosses ? screen.scaleFactor : window.scaleFactor;
  // Keep monitor coordinates and window dimensions in physical pixels.
  final bounds = windowsCmWindowBounds(size * scale, screen.visibleFrame,
      moved: moved ? window.frame : null);
  if (crosses) {
    await windowManager.setPosition(bounds.topLeft,
        ignoreDevicePixelRatio: true);
  }
  await windowManager.setBounds(bounds, ignoreDevicePixelRatio: true);
}
