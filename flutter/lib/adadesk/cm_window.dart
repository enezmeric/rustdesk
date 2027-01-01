// The window of the computer that is connected to is only as high as what it
// shows: the request, the open connection, the card of the session end.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;

import '../common.dart';
import '../consts.dart';
import '../desktop/widgets/windows_cm_window_position.dart';

class AdaCmWindow {
  AdaCmWindow._();

  static final instance = AdaCmWindow._();

  static const double _lowest = 120;

  /// What window_manager takes from the height of a window without a system
  /// title bar.
  static double get _frame => isWindows ? 9 : 0;

  final _heights = <int, double>{};
  int? _selected;
  Size? _applied;
  bool _ready = false;
  bool _applying = false;

  /// Whether the user has dragged the window; it lives as long as its connections.
  bool _moved = false;

  double get _height =>
      _heights[_selected] ?? kConnectionManagerWindowSizeClosedChat.height;

  /// Without and with the chat or the file list beside it.
  Size get closedSize =>
      Size(kConnectionManagerWindowSizeClosedChat.width, _height);
  Size get openSize => Size(kConnectionManagerWindowSizeOpenChat.width,
      math.max(_height, kConnectionManagerWindowSizeOpenChat.height));

  /// Only Windows tells a move by the user from one by the program.
  void wasMoved() => _moved = isWindows;

  /// Gives the window [size], in its corner unless it was moved.
  Future<void> place(Size size) => isWindows
      ? setWindowsCmWindowBounds(size, moved: _moved)
      : windowManager.setSizeAlignment(size, Alignment.topRight);

  /// The window has its first [size], from now on it follows its content.
  void start(Size size) {
    _ready = true;
    _applied = size;
    unawaited(apply());
  }

  /// The connection whose tab is in front; null when there is none.
  void select(int? connection) {
    if (_selected == connection) return;
    _selected = connection;
    if (connection == null) _heights.clear();
    unawaited(apply());
  }

  void _measured(int connection, double height) {
    _heights[connection] = (height + _frame).ceilToDouble();
    if (connection == _selected) unawaited(apply());
  }

  /// To be called when the window was given [size] in another way.
  void wasSetTo(Size size) => _applied = size;

  Future<void> apply() async {
    if (!_ready || _applying) return;
    _applying = true;
    try {
      while (true) {
        // A minimized window gets its size when it comes back.
        if (await windowManager.isMinimized()) return;
        final highest = await _highest();
        final size = gFFI.chatModel.isShowCMSidePage ? openSize : closedSize;
        final fitting = Size(size.width,
            size.height.clamp(_lowest, math.max(_lowest, highest)).toDouble());
        if (fitting == _applied) return;
        _applied = fitting;
        if (isWindows) {
          await place(fitting);
        } else {
          await windowManager.setSize(fitting);
        }
      }
    } catch (e) {
      debugPrint('Failed to fit the connection window: $e');
    } finally {
      _applying = false;
    }
  }

  Future<double> _highest() async {
    if (!isWindows) return double.infinity;
    try {
      final window = await window_size.getWindowInfo();
      final screen = window.screen;
      if (screen == null) return double.infinity;
      // Both are physical pixels.
      return screen.visibleFrame.height / window.scaleFactor;
    } catch (_) {
      return double.infinity;
    }
  }
}

/// Shows [child] from the top and tells [AdaCmWindow] how high the window has to
/// be for it. Scrolls where the window cannot become that high.
class AdaCmFit extends StatefulWidget {
  const AdaCmFit({Key? key, required this.connection, required this.child})
      : super(key: key);

  final int connection;
  final Widget child;

  @override
  State<AdaCmFit> createState() => _AdaCmFitState();
}

class _AdaCmFitState extends State<AdaCmFit> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context).height;
    return LayoutBuilder(
      // The bar is there whenever something is out of sight, not only while
      // scrolling: nothing else says that the list goes on.
      builder: (context, constraints) => Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            controller: _scroll,
            child: _Measure(
              // The title bar and the borders around this place.
              onHeight: (height) => AdaCmWindow.instance._measured(
                  widget.connection, height + window - constraints.maxHeight),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required this.onHeight, required Widget child})
      : super(child: child);

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasure(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure renderObject) =>
      renderObject.onHeight = onHeight;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _last) return;
    _last = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onHeight(height);
    });
  }
}
