// The three columns of the main window. What stands in them comes from outside.

import 'package:flutter/material.dart';

import 'theme.dart';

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
    required this.left,
    required this.connect,
    required this.peers,
    required this.panel,
    required this.banner,
    required this.smallCard,
  }) : super(key: key);

  /// False when `kktc-kutu` is `N`: the KKTC.co slots are then never built.
  final bool kktcEnabled;

  /// From the top: the sea panel, then any setup and help cards.
  final List<Widget> left;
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
              SizedBox(width: m.leftWidth, child: _leftColumn(context, m)),
              const SizedBox(width: AdaSpace.column),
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

  /// The KKTC.co card stays at the bottom; when the window is too low for
  /// everything, the column scrolls.
  Widget _leftColumn(BuildContext context, AdaHomeMetrics m) {
    final bottom = m.showBanner
        ? banner(context)
        : m.showSmallCard
            ? smallCard(context)
            : null;
    return LayoutBuilder(
      builder: (context, box) => ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ClipRect(
          clipper: const _ColumnClipper(),
          child: SingleChildScrollView(
            clipBehavior: Clip.none,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < left.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        left[i],
                      ],
                    ],
                  ),
                  if (bottom != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 12), child: bottom),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Leaves room at the sides and below for shadows and focus rings, but cuts
/// what scrolls up under the title bar.
class _ColumnClipper extends CustomClipper<Rect> {
  const _ColumnClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-16, -8, size.width + 16, size.height + 16);

  @override
  bool shouldReclip(_ColumnClipper old) => false;
}
