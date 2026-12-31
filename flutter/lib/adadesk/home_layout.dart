// The three columns of the main window. What stands in them comes from outside.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'theme.dart';
import 'widgets/info_card.dart';
import 'widgets/pressable.dart';

/// What depends on the width of the window.
@immutable
class AdaHomeMetrics {
  const AdaHomeMetrics._(this.leftWidth, this.isWide);

  factory AdaHomeMetrics.of(double windowWidth) =>
      AdaHomeMetrics._(windowWidth < 900 ? 260 : 300, windowWidth >= 1120);

  static const double panelWidth = 320;

  final double leftWidth;

  /// Room for the panel and the banner; else the small card stands for both.
  final bool isWide;
}

class AdaHomeLayout extends StatelessWidget {
  const AdaHomeLayout({
    Key? key,
    required this.seaPanel,
    this.infoCard,
    this.tipCard,
    required this.center,
    this.panel,
    this.banner,
    this.smallCard,
  }) : super(key: key);

  final Widget seaPanel;

  /// One at a time, the most important first.
  final AdaInfoCard? infoCard;

  /// A hint under [infoCard], or in its place when there is none.
  final AdaInfoCard? tipCard;

  /// Fills the middle column: [AdaHomeCenter].
  final Widget center;

  /// Null when the vitrin has nothing for that place; the rest then takes it.
  final WidgetBuilder? panel;
  final WidgetBuilder? banner;

  /// [compact] is the lower one, for when the column has too little height.
  final Widget Function(BuildContext context, bool compact)? smallCard;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AdaColors.of(context).page,
      child: LayoutBuilder(builder: (context, box) {
        final m = AdaHomeMetrics.of(box.maxWidth);
        final panel = m.isWide ? this.panel : null;
        final smallCard = m.isWide ? null : this.smallCard;
        return Padding(
          // The title bar already leaves air above.
          padding: const EdgeInsets.fromLTRB(
              AdaSpace.edge, 8, AdaSpace.edge, AdaSpace.edge),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // With the gap, where its scroll bar has its place.
              SizedBox(
                width: m.leftWidth + AdaSpace.column,
                child: _LeftColumn(
                  seaPanel: seaPanel,
                  infoCard: infoCard,
                  tipCard: tipCard,
                  bottom: m.isWide
                      ? banner?.call(context)
                      : smallCard?.call(context, false),
                  bottomCompact: smallCard?.call(context, true),
                ),
              ),
              Expanded(child: center),
              if (panel != null) ...[
                const SizedBox(width: AdaSpace.column),
                SizedBox(
                    width: AdaHomeMetrics.panelWidth, child: panel(context)),
              ],
            ],
          ),
        );
      }),
    );
  }
}

/// The connect card with the connections under it.
class AdaHomeCenter extends StatelessWidget {
  const AdaHomeCenter({Key? key, required this.connect, required this.peers})
      : super(key: key);

  final Widget connect;

  /// Fills the height under [connect].
  final Widget peers;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          connect,
          const SizedBox(height: AdaSpace.column),
          Expanded(child: peers),
        ],
      );
}

/// The sea panel takes the height that the cards leave. When there is too
/// little, the info card shrinks to one line, then the tip under it, then the
/// small card to two
/// titles; only then the column scrolls and shows a scroll bar.
class _LeftColumn extends StatefulWidget {
  const _LeftColumn(
      {required this.seaPanel,
      this.infoCard,
      this.tipCard,
      this.bottom,
      this.bottomCompact});

  final Widget seaPanel;
  final AdaInfoCard? infoCard;
  final AdaInfoCard? tipCard;
  final Widget? bottom;
  final Widget? bottomCompact;

  @override
  State<_LeftColumn> createState() => _LeftColumnState();
}

class _LeftColumnState extends State<_LeftColumn> {
  final _scroll = ScrollController();

  /// The cards that are laid out but not shown.
  final _hidden = ValueNotifier<Set<_LeftSlot>>(const {});

  @override
  void dispose() {
    _scroll.dispose();
    _hidden.dispose();
    super.dispose();
  }

  Widget? _card(_LeftSlot slot, Widget? card) => card == null
      ? null
      : ValueListenableBuilder<Set<_LeftSlot>>(
          valueListenable: _hidden,
          builder: (_, hidden, child) =>
              ExcludeFocus(excluding: hidden.contains(slot), child: child!),
          child: card,
        );

  @override
  Widget build(BuildContext context) {
    final info = widget.infoCard;
    final tip = widget.tipCard;
    return LayoutBuilder(
      builder: (context, box) => Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: ClipRect(
            clipper: const AdaScrollClipper(EdgeInsets.fromLTRB(16, 8, 0, 16)),
            child: SingleChildScrollView(
              controller: _scroll,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.only(right: AdaSpace.column),
              child: _LeftFit(
                height: box.maxHeight,
                hidden: _hidden,
                children: {
                  _LeftSlot.sea: widget.seaPanel,
                  _LeftSlot.info: _card(_LeftSlot.info, info),
                  _LeftSlot.infoCompact:
                      _card(_LeftSlot.infoCompact, info?.asCompact()),
                  _LeftSlot.tip: _card(_LeftSlot.tip, tip),
                  _LeftSlot.tipCompact:
                      _card(_LeftSlot.tipCompact, tip?.asCompact()),
                  _LeftSlot.bottom: _card(_LeftSlot.bottom, widget.bottom),
                  _LeftSlot.bottomCompact:
                      _card(_LeftSlot.bottomCompact, widget.bottomCompact),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _LeftSlot {
  sea,
  info,
  infoCompact,
  tip,
  tipCompact,
  bottom,
  bottomCompact
}

/// Measures both sizes of each card and shows the ones that fit [height].
class _LeftFit
    extends SlottedMultiChildRenderObjectWidget<_LeftSlot, RenderBox> {
  const _LeftFit(
      {required this.height, required this.hidden, required this.children});

  final double height;
  final ValueNotifier<Set<_LeftSlot>> hidden;
  final Map<_LeftSlot, Widget?> children;

  @override
  Iterable<_LeftSlot> get slots => _LeftSlot.values;

  @override
  Widget? childForSlot(_LeftSlot slot) => children[slot];

  @override
  _RenderLeftFit createRenderObject(BuildContext context) =>
      _RenderLeftFit(height, hidden);

  @override
  void updateRenderObject(BuildContext context, _RenderLeftFit renderObject) =>
      renderObject.height = height;
}

class _RenderLeftFit extends RenderBox
    with SlottedContainerRenderObjectMixin<_LeftSlot, RenderBox> {
  _RenderLeftFit(this._height, this._hidden);

  static const _gap = 12.0;

  final ValueNotifier<Set<_LeftSlot>> _hidden;

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  var _shown = const <_LeftSlot>[];

  Iterable<RenderBox> get _shownChildren =>
      _shown.map(childForSlot).whereType<RenderBox>();

  @override
  void performLayout() {
    final width = BoxConstraints.tightFor(width: constraints.maxWidth);
    double measure(_LeftSlot slot) {
      final child = childForSlot(slot);
      if (child == null) return 0;
      child.layout(width, parentUsesSize: true);
      return child.size.height;
    }

    final heights = {for (final slot in _LeftSlot.values) slot: measure(slot)};
    double needs(List<_LeftSlot> cards) => cards.fold(0,
        (sum, slot) => sum + (heights[slot]! > 0 ? heights[slot]! + _gap : 0));

    final compactBottom = childForSlot(_LeftSlot.bottomCompact) == null
        ? _LeftSlot.bottom
        : _LeftSlot.bottomCompact;
    final choices = [
      const [_LeftSlot.info, _LeftSlot.tip, _LeftSlot.bottom],
      const [_LeftSlot.infoCompact, _LeftSlot.tip, _LeftSlot.bottom],
      const [_LeftSlot.infoCompact, _LeftSlot.tipCompact, _LeftSlot.bottom],
      [_LeftSlot.infoCompact, _LeftSlot.tipCompact, compactBottom],
    ];
    final cards = choices.firstWhere(
        (cards) => heights[_LeftSlot.sea]! + needs(cards) <= _height,
        orElse: () => choices.last);

    final sea = childForSlot(_LeftSlot.sea)!;
    final rest = needs(cards);
    sea.layout(
        width.copyWith(
            minHeight: math.max(heights[_LeftSlot.sea]!, _height - rest)),
        parentUsesSize: true);
    var y = 0.0;
    _shown = [_LeftSlot.sea, ...cards];
    for (final child in _shownChildren) {
      (child.parentData! as BoxParentData).offset = Offset(0, y);
      y += child.size.height + _gap;
    }
    size = constraints
        .constrain(Size(constraints.maxWidth, sea.size.height + rest));

    final hidden = {
      for (final slot in _LeftSlot.values)
        if (!_shown.contains(slot)) slot
    };
    if (hidden.length != _hidden.value.length ||
        !hidden.containsAll(_hidden.value)) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (attached) _hidden.value = hidden;
      });
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _shownChildren) {
      context.paintChild(
          child, offset + (child.parentData! as BoxParentData).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _shownChildren) {
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as BoxParentData).offset,
        position: position,
        hitTest: (result, position) =>
            child.hitTest(result, position: position),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      _shownChildren.forEach(visitor);
}
