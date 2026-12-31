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

/// The three views of the connections.
enum AdaPeerLayout { cards, compact, list }

/// The picture of an operating system as RustDesk reports it; null if unknown.
String? adaPlatformAsset(String platform) => switch (platform) {
      '' => null,
      'Mac OS' => 'assets/mac.svg',
      'Linux' => 'assets/linux.svg',
      'Android' => 'assets/android.svg',
      _ => 'assets/win.svg',
    };

/// Lays the cards out in as many equal columns as fit.
class AdaPeerGrid extends StatelessWidget {
  AdaPeerGrid({Key? key, required List<Widget> children, this.controller})
      : delegate = SliverChildListDelegate(children),
        layout = AdaPeerLayout.cards,
        super(key: key);

  AdaPeerGrid.builder(
      {Key? key,
      required int itemCount,
      required IndexedWidgetBuilder itemBuilder,
      this.layout = AdaPeerLayout.cards,
      this.controller})
      : delegate =
            SliverChildBuilderDelegate(itemBuilder, childCount: itemCount),
        super(key: key);

  static const double cardHeight = 68;
  static const double compactHeight = 50;

  final SliverChildDelegate delegate;
  final AdaPeerLayout layout;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => ClipRect(
        clipper: const AdaScrollClipper(EdgeInsets.all(6)),
        child: GridView.custom(
          controller: controller,
          clipBehavior: Clip.none,
          padding: const EdgeInsets.only(bottom: 4),
          gridDelegate: switch (layout) {
            AdaPeerLayout.cards =>
              const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 310,
                mainAxisExtent: cardHeight,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
            AdaPeerLayout.compact =>
              const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 240,
                mainAxisExtent: compactHeight,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
            AdaPeerLayout.list =>
              const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 1,
                mainAxisExtent: compactHeight,
                mainAxisSpacing: 6,
              ),
          },
          childrenDelegate: delegate,
        ),
      );
}

/// One computer. Clicks, keyboard focus, the context menu and selection stay
/// with the app: it gives its own [detector] and passes the state.
class AdaPeerCard extends StatefulWidget {
  const AdaPeerCard({
    Key? key,
    required this.name,
    required this.number,
    required this.platformAsset,
    this.online = false,
    this.selected = false,
    this.focused = false,
    this.layout = AdaPeerLayout.cards,
    this.detail = '',
    this.detector,
    this.trailing,
    this.previewHover = false,
  }) : super(key: key);

  /// Alias, or the computer's own name.
  final String name;
  final String number;

  /// `assets/win.svg`, `assets/mac.svg`, `assets/linux.svg`, `assets/android.svg`.
  final String? platformAsset;
  final bool online;
  final bool selected;

  /// Draws the keyboard focus ring.
  final bool focused;

  final AdaPeerLayout layout;

  /// User and note, only shown in the list.
  final String detail;

  /// Wraps the card but not [trailing]: the wait for a second click on the
  /// card would otherwise hold back the click on the button.
  final Widget Function(Widget child)? detector;

  /// The three-dot menu, or the check box while selecting several; 28 wide.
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
    final compact = widget.layout != AdaPeerLayout.cards;
    final radius = compact ? AdaRadius.control : AdaRadius.card;
    final body = CustomPaint(
      foregroundPainter:
          widget.focused ? AdaFocusRingPainter(radius: radius) : null,
      child: AnimatedContainer(
        duration: kAdaFast,
        padding: EdgeInsets.only(
            left: compact ? 8 : 13, right: widget.trailing == null ? 7 : 35),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: widget.selected ? c.primary : c.line),
          boxShadow: raised ? c.cardShadow : null,
        ),
        child: Row(children: [
          AdaIconBox(
            size: compact ? 34 : 40,
            icon: Icons.desktop_windows_outlined,
            child: widget.platformAsset == null
                ? null
                : SvgPicture.asset(
                    widget.platformAsset!,
                    width: compact ? 18 : 22,
                    height: compact ? 18 : 22,
                    colorFilter:
                        ColorFilter.mode(c.iconBoxIcon, BlendMode.srcIn),
                    excludeFromSemantics: true,
                  ),
          ),
          SizedBox(width: compact ? 10 : 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(compact ? 13 : 14, 700, c.text)),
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
          if (widget.layout == AdaPeerLayout.list &&
              widget.detail.isNotEmpty) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Text(widget.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adaText(12.5, 500, c.text2)),
            ),
          ],
        ]),
      ),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(fit: StackFit.passthrough, children: [
        widget.detector?.call(body) ?? body,
        if (widget.trailing != null)
          Positioned(
            top: 0,
            bottom: 0,
            right: 7,
            child: Center(child: widget.trailing),
          ),
      ]),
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

/// The suggestions under the number field.
class AdaSuggestions extends StatelessWidget {
  const AdaSuggestions(
      {Key? key,
      required this.width,
      required this.children,
      this.loading = false})
      : super(key: key);

  final double width;

  /// [AdaSuggestion]s.
  final List<Widget> children;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty && !loading) return const SizedBox();
    return Align(
      alignment: Alignment.topLeft,
      child: Container(
        width: width,
        margin: const EdgeInsets.only(top: 8),
        constraints: const BoxConstraints(maxHeight: 5 * 50 + 14),
        decoration: adaMenuDecoration(AdaColors.of(context)),
        child: Material(
          type: MaterialType.transparency,
          child: loading
              ? const SizedBox(
                  height: 80,
                  child: Center(
                      child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                )
              // Focus leaving the number field would close the list.
              : ExcludeFocus(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(6),
                    children: children,
                  ),
                ),
        ),
      ),
    );
  }
}

class AdaSuggestion extends StatelessWidget {
  const AdaSuggestion({
    Key? key,
    required this.name,
    required this.number,
    required this.platformAsset,
    required this.online,
    required this.onTap,
  }) : super(key: key);

  final String name;
  final String number;
  final String? platformAsset;
  final bool online;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return AdaPressable(
      onTap: onTap,
      radius: AdaRadius.small,
      ringGap: -2,
      builder: (context, states) => Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: states.contains(WidgetState.hovered) ? c.rowHover : null,
          borderRadius: BorderRadius.circular(AdaRadius.small),
        ),
        child: Row(children: [
          AdaIconBox(
            size: 34,
            icon: Icons.desktop_windows_outlined,
            child: platformAsset == null
                ? null
                : SvgPicture.asset(platformAsset!,
                    width: 18,
                    height: 18,
                    colorFilter:
                        ColorFilter.mode(c.iconBoxIcon, BlendMode.srcIn),
                    excludeFromSemantics: true),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(13, 700, c.text)),
                Text(number,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(12, 600, c.text2, tabular: true)),
              ],
            ),
          ),
          if (online)
            Tooltip(
              message: AdaStrings.current.online,
              child: Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                decoration:
                    BoxDecoration(color: c.success, shape: BoxShape.circle),
              ),
            ),
        ]),
      ),
    );
  }
}
