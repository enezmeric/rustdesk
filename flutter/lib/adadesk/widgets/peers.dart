import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../strings.dart';
import '../theme.dart';
import 'info_card.dart';
import 'pressable.dart';

/// Header of "Bağlantılarım": title, actions at the right, tabs below.
class AdaPeersSection extends StatelessWidget {
  const AdaPeersSection({
    Key? key,
    required this.tabs,
    required this.child,
    this.actions = const [],
  }) : super(key: key);

  /// Usually an [AdaSegmented] with `expand: false, outlined: true`.
  final Widget tabs;

  /// Search, view and the like, as [AdaIconButton]s.
  final List<Widget> actions;

  /// The computers, or [AdaPeersEmpty].
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 32,
          child: Row(children: [
            Expanded(
              child: Text(AdaStrings.current.myConnections,
                  style: adaText(16, 800, c.text)),
            ),
            ...actions,
          ]),
        ),
        const SizedBox(height: 8),
        tabs,
        const SizedBox(height: 12),
        Expanded(child: child),
      ],
    );
  }
}

/// Lays the cards out in as many equal columns as fit.
class AdaPeerGrid extends StatelessWidget {
  const AdaPeerGrid({Key? key, required this.children, this.controller})
      : super(key: key);

  static const double cardHeight = 68;

  final List<Widget> children;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => ClipRect(
        clipper: const AdaScrollClipper(EdgeInsets.all(6)),
        child: GridView(
          controller: controller,
          clipBehavior: Clip.none,
          padding: const EdgeInsets.only(bottom: 4),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 310,
            mainAxisExtent: cardHeight,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          children: children,
        ),
      );
}

/// One computer. Clicks, keyboard focus, the context menu and selection stay
/// with the app: it wraps this card in its own detectors and passes the state.
class AdaPeerCard extends StatefulWidget {
  const AdaPeerCard({
    Key? key,
    required this.name,
    required this.number,
    required this.platformAsset,
    this.online = false,
    this.selected = false,
    this.focused = false,
    this.trailing,
    this.previewHover = false,
  }) : super(key: key);

  /// Alias, or the computer's own name.
  final String name;
  final String number;

  /// `assets/win.svg`, `assets/mac.svg`, `assets/linux.svg`, `assets/android.svg`.
  final String platformAsset;
  final bool online;
  final bool selected;

  /// Draws the keyboard focus ring.
  final bool focused;

  /// The three-dot menu, or the check box while selecting several.
  final Widget? trailing;
  final bool previewHover;

  @override
  State<AdaPeerCard> createState() => _AdaPeerCardState();
}

class _AdaPeerCardState extends State<AdaPeerCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final raised = _hover || widget.previewHover;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: CustomPaint(
        foregroundPainter: widget.focused
            ? const AdaFocusRingPainter(radius: AdaRadius.card)
            : null,
        child: AnimatedContainer(
          duration: kAdaFast,
          padding: const EdgeInsets.only(left: 13, right: 7),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(AdaRadius.card),
            border: Border.all(color: widget.selected ? c.primary : c.line),
            boxShadow: raised ? c.cardShadow : null,
          ),
          child: Row(children: [
            AdaIconBox(
              child: SvgPicture.asset(
                widget.platformAsset,
                width: 22,
                height: 22,
                colorFilter: ColorFilter.mode(c.iconBoxIcon, BlendMode.srcIn),
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: adaText(14, 700, c.text)),
                  const SizedBox(height: 1),
                  Row(children: [
                    if (widget.online) ...[
                      Tooltip(
                        message: AdaStrings.current.online,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              color: c.success, shape: BoxShape.circle),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(widget.number,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: adaText(12.5, 600, c.text2, tabular: true)),
                    ),
                  ]),
                ],
              ),
            ),
            if (widget.trailing != null) widget.trailing!,
          ]),
        ),
      ),
    );
  }
}

class AdaPeersEmpty extends StatelessWidget {
  const AdaPeersEmpty({Key? key, this.title, this.text}) : super(key: key);

  /// Other tabs may say something else.
  final String? title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    return Center(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SvgPicture.asset(
            'assets/adadesk/ada.svg',
            width: 120,
            colorFilter: ColorFilter.mode(
                c.iconBoxIcon.withOpacity(0.14), BlendMode.srcIn),
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 14),
          Text(title ?? s.noConnections,
              textAlign: TextAlign.center, style: adaText(15, 800, c.text)),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(text ?? s.noConnectionsText,
                textAlign: TextAlign.center,
                style: adaText(13, 500, c.text2, height: 1.45)),
          ),
        ]),
      ),
    );
  }
}
