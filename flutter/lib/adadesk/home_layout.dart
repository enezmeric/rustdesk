// The three columns of the main window. What stands in them comes from outside.

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets/pressable.dart';

/// Sizes that depend on the width of the window and the organisation switch.
@immutable
class AdaHomeMetrics {
  const AdaHomeMetrics._(
      this.leftWidth, this.showPanel, this.showBanner, this.showSmallCard);

  factory AdaHomeMetrics.of(double windowWidth, {required bool kktcEnabled}) {
    final wide = windowWidth >= 1120;
    return AdaHomeMetrics._(
      windowWidth < 900 ? 260 : 300,
      kktcEnabled && wide,
      kktcEnabled && wide,
      kktcEnabled && !wide,
    );
  }

  static const double panelWidth = 320;

  final double leftWidth;
  final bool showPanel;
  final bool showBanner;
  final bool showSmallCard;
}

class AdaHomeLayout extends StatelessWidget {
  const AdaHomeLayout({
    Key? key,
    required this.kktcEnabled,
    required this.seaPanel,
    this.infoCard,
    required this.connect,
    required this.peers,
    required this.panel,
    required this.banner,
    required this.smallCard,
  }) : super(key: key);

  /// False when `kktc-kutu` is `N`: the KKTC.co slots are then never built.
  final bool kktcEnabled;

  final Widget seaPanel;

  /// Setup, update or help: one at a time, the most important first.
  final Widget? infoCard;
  final Widget connect;

  /// Fills the height under [connect].
  final Widget peers;
  final WidgetBuilder panel;
  final WidgetBuilder banner;
  final WidgetBuilder smallCard;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AdaColors.of(context).page,
      child: LayoutBuilder(builder: (context, box) {
        final m = AdaHomeMetrics.of(box.maxWidth, kktcEnabled: kktcEnabled);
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
                  bottom: m.showBanner
                      ? banner(context)
                      : m.showSmallCard
                          ? smallCard(context)
                          : null,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    connect,
                    const SizedBox(height: AdaSpace.column),
                    Expanded(child: peers),
                  ],
                ),
              ),
              if (m.showPanel) ...[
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

/// [bottom] stays at the bottom; when the window is too low for everything, the
/// column scrolls and shows a scroll bar.
class _LeftColumn extends StatefulWidget {
  const _LeftColumn({required this.seaPanel, this.infoCard, this.bottom});

  final Widget seaPanel;
  final Widget? infoCard;
  final Widget? bottom;

  @override
  State<_LeftColumn> createState() => _LeftColumnState();
}

class _LeftColumnState extends State<_LeftColumn> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        widget.seaPanel,
                        if (widget.infoCard != null) ...[
                          const SizedBox(height: 12),
                          widget.infoCard!,
                        ],
                      ],
                    ),
                    if (widget.bottom != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: widget.bottom),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
