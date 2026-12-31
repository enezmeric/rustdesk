// Base of everything clickable: hover, press, keyboard focus ring, tooltip.

import 'package:flutter/material.dart';

import '../theme.dart';

typedef AdaStateBuilder = Widget Function(
    BuildContext context, Set<WidgetState> states);

class AdaPressable extends StatefulWidget {
  const AdaPressable({
    Key? key,
    required this.onTap,
    required this.builder,
    this.radius = AdaRadius.control,
    this.ringGap = 2,
    this.ringColor = AdaBrand.turkuaz,
    this.ringExtendRight = 0,
    this.tooltip,
    this.semanticLabel,
    this.selected,
    this.focusNode,
    this.previewStates,
  }) : super(key: key);

  /// Null disables it.
  final VoidCallback? onTap;
  final AdaStateBuilder builder;
  final double radius;

  /// Space between the shape and the focus ring; -2 draws the ring inside, for
  /// rows whose list would cut it off.
  final double ringGap;
  final Color ringColor;

  /// Lets the ring go around a neighbour that belongs to the same control.
  final double ringExtendRight;
  final String? tooltip;
  final String? semanticLabel;
  final bool? selected;
  final FocusNode? focusNode;

  /// Fixed states for the design preview.
  final Set<WidgetState>? previewStates;

  @override
  State<AdaPressable> createState() => _AdaPressableState();
}

class _AdaPressableState extends State<AdaPressable> {
  bool _hover = false;
  bool _focus = false;
  bool _pressed = false;

  bool get _enabled => widget.onTap != null;

  Set<WidgetState> get _states =>
      widget.previewStates ??
      {
        if (!_enabled) WidgetState.disabled,
        if (_enabled && _hover) WidgetState.hovered,
        if (_enabled && _focus) WidgetState.focused,
        if (_enabled && _pressed) WidgetState.pressed,
      };

  void _press(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final states = _states;
    final activate = CallbackAction<Intent>(onInvoke: (_) {
      widget.onTap?.call();
      return null;
    });
    Widget child = CustomPaint(
      foregroundPainter: states.contains(WidgetState.focused)
          ? _RingPainter(widget.radius, widget.ringGap, widget.ringColor,
              widget.ringExtendRight)
          : null,
      child: widget.builder(context, states),
    );
    child = FocusableActionDetector(
      enabled: _enabled,
      focusNode: widget.focusNode,
      mouseCursor:
          _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onShowHoverHighlight: (v) => setState(() => _hover = v),
      onShowFocusHighlight: (v) => setState(() => _focus = v),
      actions: {
        ActivateIntent: activate,
        ButtonActivateIntent: activate,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: _enabled ? (_) => _press(true) : null,
        onTapUp: _enabled ? (_) => _press(false) : null,
        onTapCancel: _enabled ? () => _press(false) : null,
        child: child,
      ),
    );
    child = Semantics(
      button: true,
      enabled: _enabled,
      selected: widget.selected,
      label: widget.semanticLabel ?? widget.tooltip,
      excludeSemantics: widget.semanticLabel != null,
      onTap: widget.semanticLabel != null ? widget.onTap : null,
      child: child,
    );
    final tooltip = widget.tooltip;
    return tooltip == null
        ? child
        : Tooltip(message: tooltip, excludeFromSemantics: true, child: child);
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.radius, this.gap, this.color, this.extendRight);

  final double radius;
  final double gap;
  final Color color;
  final double extendRight;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 2.0;
    final grow = gap + width / 2;
    final shortest = size.shortestSide / 2;
    final corner = (radius > shortest ? shortest : radius) + grow;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          (Offset.zero & Size(size.width + extendRight, size.height))
              .inflate(grow),
          Radius.circular(corner)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.radius != radius ||
      old.gap != gap ||
      old.color != color ||
      old.extendRight != extendRight;
}
