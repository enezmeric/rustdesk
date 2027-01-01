// The places of the vitrin in the main window: the panel at the right and its
// boxes at the bottom left; in a narrow window the card of the boxes stands for
// the panel too. The banner has no place there at present; the end of a session
// still shows one. What stands in them, texts included, comes from the server.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../links.dart';
import '../strings.dart';
import '../theme.dart';
import '../vitrin_images.dart';
import '../vitrin_model.dart';
import 'buttons.dart';
import 'kktc_wordmark.dart';
import 'pressable.dart';
import 'still_image.dart';

typedef AdaOpenUrl = void Function(String url);

void _openDefault(String url) => openAdaUrl(url);

/// The clock behind "5 dk önce".
@visibleForTesting
DateTime Function() vitrinNow = DateTime.now;

Color? _colorOf(int? value) => value == null ? null : Color(value);

// Rows have 8 px of their own for the hover shape, so that pictures and titles
// line up with everything else.
Widget _inset(Widget child) =>
    Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: child);

/// Whether the panel would have a list or a picture in it.
bool isVitrinPanelReady(VitrinPanel? panel, VitrinImages images) =>
    panel != null && panel.tabs.any((t) => !images.hasFailed(t.image));

/// What stands in the panel: of each list the same number of whole rows, from
/// two to five. Where not even two fit, the last section gives its place to the
/// ones before it; the first one stays. [lists] is false for a section that is
/// one picture.
@visibleForTesting
({int sections, int rows, double rowHeight, double pictureHeight})
    vitrinPanelFit(
        {required double height,
        required double rowHeight,
        required List<bool> lists}) {
  for (var count = lists.length; count > 0; count--) {
    final listCount = lists.take(count).where((isList) => isList).length;
    final pictures = count - listCount;
    final room = math.max(
        0.0,
        height -
            count * VitrinPanelCard._headerHeight -
            (count - 1) * VitrinPanelCard._sectionGap);
    // Beside a picture a list has its two rows, and the picture the rest.
    final pictureHeight =
        pictures == 0 ? 0.0 : (room - listCount * 2 * rowHeight) / pictures;
    final fitting = listCount == 0
        ? 0
        : pictures > 0
            ? 2
            : room ~/ (listCount * rowHeight);
    final isEnough = (listCount == 0 || fitting >= 2) &&
        (pictures == 0 || pictureHeight >= 2 * rowHeight);
    if (!isEnough && count > 1) continue;
    final rows = listCount == 0 ? 0 : fitting.clamp(1, 5);
    return (
      sections: count,
      rows: rows,
      // What is left over goes between the rows, as far as it looks well.
      rowHeight: rows == 0 || pictures > 0
          ? rowHeight
          : (room / (listCount * rows))
              .floorToDouble()
              .clamp(rowHeight, rowHeight * 1.3),
      pictureHeight: math.max(0.0, pictureHeight),
    );
  }
  return (sections: 0, rows: 0, rowHeight: rowHeight, pictureHeight: 0.0);
}

/// Every list of the server under its name, one below the other. To be built
/// only when [isVitrinPanelReady].
class VitrinPanelCard extends StatelessWidget {
  const VitrinPanelCard({
    Key? key,
    required this.panel,
    required this.images,
    this.onOpen = _openDefault,
  }) : super(key: key);

  final VitrinPanel panel;
  final VitrinImages images;
  final AdaOpenUrl onOpen;

  static const _headerHeight = 30.0;
  static const _sectionGap = 10.0;

  @override
  Widget build(BuildContext context) {
    final button = panel.button;
    // A tab whose picture cannot be had is left out.
    final tabs = panel.tabs.where((t) => !images.hasFailed(t.image)).toList();
    return _PanelFrame(children: [
      Expanded(
        child: LayoutBuilder(
          // What is in it fits; the list only keeps an odd height from being
          // an error.
          builder: (context, box) => ListView(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: _sections(context, tabs, box),
          ),
        ),
      ),
      if (button != null) ...[
        const SizedBox(height: 10),
        _inset(VitrinMainButton(button: button, onOpen: onOpen)),
      ],
    ]);
  }

  List<Widget> _sections(
      BuildContext context, List<VitrinTab> tabs, BoxConstraints box) {
    final fit = vitrinPanelFit(
      height: box.maxHeight,
      rowHeight: VitrinRow.denseHeight(context),
      lists: [for (final tab in tabs) tab.image == null],
    );
    return [
      for (final (i, tab) in tabs.take(fit.sections).indexed) ...[
        if (i > 0) const SizedBox(height: _sectionGap),
        _header(context, tab),
        if (tab.image != null)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: fit.pictureHeight),
            child: _TabPicture(tab: tab, images: images, onOpen: onOpen),
          )
        else
          for (final item in tab.items.take(fit.rows))
            SizedBox(
              height: fit.rowHeight,
              child: VitrinRow(
                  item: item,
                  strong: tab.strong,
                  imageSize: VitrinRow.denseImage,
                  dense: true,
                  onOpen: onOpen),
            ),
      ],
    ];
  }

  Widget _header(BuildContext context, VitrinTab tab) {
    final c = AdaColors.of(context);
    // A picture is its own link.
    final all = tab.image != null ? null : tab.all ?? panel.button?.url;
    return _inset(SizedBox(
      height: _headerHeight,
      child: Row(children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(tab.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: adaText(15, 800, c.text)),
          ),
        ),
        if (all != null)
          AdaTextLink(
            label: AdaStrings.current.seeAll,
            onTap: () => onOpen(all),
            color: c.link,
            fontSize: 12.5,
            weight: 700,
          ),
      ]),
    ));
  }
}

/// The card at the bottom of the left column, from the largest to the smallest
/// one; the column shows the first that fits. Empty without anything to show.
/// In a wide window the lists have the panel for themselves.
List<Widget> vitrinCards({
  required VitrinPanel? panel,
  required bool isWide,
  VitrinBrand? brand,
  required VitrinImages images,
  required String Function(String box) choiceOf,
  required void Function(String box, String option) onChoice,
  AdaOpenUrl onOpen = _openDefault,
}) {
  final hasBoxes = panel != null && panel.boxes.isNotEmpty;
  if (panel == null || !hasBoxes && (isWide || !panel.hasSummary)) {
    return const [];
  }
  return [
    for (final (rows, bare) in [
      if (!isWide && panel.hasSummary) ...const [
        (4, false),
        (2, false),
        (1, false),
      ],
      if (hasBoxes) ...const [(0, false), (0, true)],
    ])
      VitrinBoxesCard(
          panel: panel,
          brand: brand,
          images: images,
          choiceOf: choiceOf,
          onChoice: onChoice,
          onOpen: onOpen,
          rows: rows,
          bare: bare),
  ];
}

/// The boxes of the panel (rates, fuel, weather) and, in a narrow window, the
/// first [rows] of its lists under them.
class VitrinBoxesCard extends StatelessWidget {
  const VitrinBoxesCard({
    Key? key,
    required this.panel,
    this.brand,
    required this.images,
    required this.choiceOf,
    required this.onChoice,
    this.onOpen = _openDefault,
    this.rows = 0,
    this.bare = false,
  }) : super(key: key);

  final VitrinPanel panel;
  final VitrinBrand? brand;
  final VitrinImages images;

  /// The remembered option of a [VitrinChoiceBox], by the ids of both.
  final String Function(String box) choiceOf;
  final void Function(String box, String option) onChoice;
  final AdaOpenUrl onOpen;
  final int rows;

  /// Nothing but the boxes, for the lowest window.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final button = bare ? null : panel.button;
    final brand = bare ? null : this.brand;
    final wanted = _colorOf(button?.color);
    final hasTitle = brand != null || button != null && rows == 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: c.cardDecoration(AdaRadius.card),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasTitle)
            SizedBox(
              height: 24,
              child: Row(children: [
                const SizedBox(width: 2),
                Expanded(
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: brand == null
                          ? null
                          : VitrinBrandLine(
                              brand: brand, images: images, fontSize: 14)),
                ),
                // Under the rows there is a link of the same.
                if (button != null && rows == 0)
                  AdaIconButton(
                    icon: Icons.open_in_new_rounded,
                    tooltip: AdaStrings.current.openInBrowser,
                    onTap: () => onOpen(button.url),
                    size: 24,
                    iconSize: 16,
                  ),
              ]),
            ),
          if (panel.boxes.isNotEmpty) ...[
            if (hasTitle) const SizedBox(height: 8),
            _Boxes([for (final box in panel.boxes) _box(box)]),
          ],
          if (rows > 0) ...[
            if (panel.boxes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(height: 1, color: c.line),
              const SizedBox(height: 4),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VitrinTitleList(highlights: panel.few(rows), onOpen: onOpen),
                  if (button != null) ...[
                    const SizedBox(height: 4),
                    AdaTextLink(
                      label: AdaStrings.current.serverButton(button.label),
                      onTap: () => onOpen(button.url),
                      color: wanted != null &&
                              adaContrast(wanted, c.card) >= kAdaMinContrast
                          ? wanted
                          : c.vitrinText,
                      fontSize: 12.5,
                      weight: 800,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _box(VitrinBox box) {
    switch (box) {
      case VitrinValueBox(:final url):
        return _BoxFace(
            label: box.label,
            value: box.value,
            onTap: url == null ? null : (_) => onOpen(url));
      case VitrinChoiceBox():
        final chosen = box.chosen(choiceOf(box.id));
        return _BoxFace(
          label: '${box.label}, ${chosen.name}',
          value: chosen.value,
          isChoice: true,
          onTap: (context) async {
            final option = await _showOptions(context, box, chosen);
            if (option != null) onChoice(box.id, option);
          },
        );
    }
  }
}

/// The picture of a tab: whole, as wide as the list, or smaller when it would be
/// higher than its place.
class _TabPicture extends StatelessWidget {
  const _TabPicture(
      {Key? key, required this.tab, required this.images, required this.onOpen})
      : super(key: key);

  final VitrinTab tab;
  final VitrinImages images;
  final AdaOpenUrl onOpen;

  /// What the server is told to send; holds the place until the picture is there.
  static const _usual = Size(560, 720);

  @override
  Widget build(BuildContext context) {
    final picture = images[tab.image];
    Widget round(Widget child) => ClipRRect(
        borderRadius: BorderRadius.circular(AdaRadius.control), child: child);
    return _inset(Align(
      alignment: Alignment.topCenter,
      child: AspectRatio(
        aspectRatio: (images.sizeOf(tab.image) ?? _usual).aspectRatio,
        child: picture == null
            ? round(ColoredBox(color: AdaColors.of(context).skeleton))
            : AdaPressable(
                onTap: () => onOpen(tab.url!),
                semanticLabel: tab.name,
                builder: (_, __) => round(Image(
                  image: picture,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                )),
              ),
      ),
    ));
  }
}

/// Grey shapes until the first answer of the server.
class VitrinPanelSkeleton extends StatelessWidget {
  const VitrinPanelSkeleton({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    Widget bar(double height, double width, double radius) => Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
              color: c.skeleton, borderRadius: BorderRadius.circular(radius)),
        );
    return _PanelFrame(children: [
      _inset(Container(
          height: 30, alignment: Alignment.centerLeft, child: bar(14, 90, 7))),
      Expanded(
        child: LayoutBuilder(
            builder: (context, box) => ListView(
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < math.min(5, box.maxHeight ~/ 64); i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 7),
                        child: Row(children: [
                          bar(46, 46, AdaRadius.small),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                bar(12, double.infinity, 6),
                                const SizedBox(height: 7),
                                bar(12, 130, 6),
                                const SizedBox(height: 9),
                                bar(10, 70, 5),
                              ],
                            ),
                          ),
                        ]),
                      ),
                  ],
                )),
      ),
    ]);
  }
}

class _PanelFrame extends StatelessWidget {
  const _PanelFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 16),
        decoration: AdaColors.of(context).cardDecoration(AdaRadius.large),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// Logo and suffix, "KKTC.co'dan"; without a logo the name of the brand.
class VitrinBrandLine extends StatelessWidget {
  const VitrinBrandLine(
      {Key? key, required this.brand, required this.images, this.fontSize = 15})
      : super(key: key);

  final VitrinBrand brand;
  final VitrinImages images;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final logo = brand.logoFor(dark: c.isDark);
    if (logo == kVitrinKktcLogo) {
      final words = AdaStrings.current.aroundKktc(brand.suffix);
      return KktcText(
          before: words.before, after: words.after, fontSize: fontSize);
    }
    final suffix =
        TextSpan(text: brand.suffix, style: adaText(fontSize, 700, c.text));
    final picture = images[logo];
    if (picture != null) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        _Logo(picture: picture, name: brand.name, height: 20, maxWidth: 160),
        if (brand.suffix.isNotEmpty) ...[
          const SizedBox(width: 2),
          Flexible(
              child: Text.rich(suffix,
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ]);
    }
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: brand.name, style: adaText(fontSize, 800, c.brandText)),
        suffix,
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo(
      {required this.picture,
      required this.name,
      required this.height,
      required this.maxWidth});

  final AdaStillImage picture;
  final String name;
  final double height;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Image(
          image: picture,
          height: height,
          fit: BoxFit.contain,
          alignment: Alignment.centerLeft,
          semanticLabel: name,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        ),
      );
}

/// The button of the panel, as wide as its place.
class VitrinMainButton extends StatelessWidget {
  const VitrinMainButton(
      {Key? key, required this.button, this.onOpen = _openDefault})
      : super(key: key);

  final VitrinButton button;
  final AdaOpenUrl onOpen;

  @override
  Widget build(BuildContext context) => AdaButton(
        label: AdaStrings.current.serverButton(button.label),
        onTap: () => onOpen(button.url),
        kind: AdaButtonKind.vitrin,
        color: _colorOf(button.color),
        trailing: Icons.open_in_new_rounded,
        expand: true,
      );
}

/// Up to four small boxes, two in a row.
class _Boxes extends StatelessWidget {
  const _Boxes(this.boxes);

  final List<Widget> boxes;

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var i = 0; i < boxes.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(children: [
            Expanded(child: boxes[i]),
            if (i + 1 < boxes.length) ...[
              const SizedBox(width: 8),
              Expanded(child: boxes[i + 1]),
            ],
          ]),
        ],
      ]);
}

class _BoxFace extends StatelessWidget {
  const _BoxFace(
      {required this.label,
      required this.value,
      required this.onTap,
      this.isChoice = false});

  final String label;
  final String value;

  /// Gets the context of the box.
  final void Function(BuildContext context)? onTap;
  final bool isChoice;

  Widget _face(AdaColors c, Set<WidgetState> states) => AnimatedContainer(
        duration: kAdaFast,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: states.contains(WidgetState.hovered) ? c.iconBox : c.field,
          borderRadius: BorderRadius.circular(AdaRadius.small),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(11.5, 600, c.text2)),
              ),
              if (isChoice)
                // No higher than the text, so that all boxes are equal.
                SizedBox(
                  width: 12,
                  height: 14,
                  child: OverflowBox(
                    maxWidth: 16,
                    maxHeight: 16,
                    child: Icon(Icons.expand_more_rounded,
                        size: 16, color: c.text2),
                  ),
                ),
            ]),
            const SizedBox(height: 1),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: adaText(14, 800, c.brandText, tabular: true)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final onTap = this.onTap;
    if (onTap == null) return _face(c, const {});
    return AdaPressable(
      onTap: () => onTap(context),
      radius: AdaRadius.small,
      builder: (_, states) => _face(c, states),
    );
  }
}

/// The menu under a box; null when it is closed without a choice.
Future<String?> _showOptions(
    BuildContext context, VitrinChoiceBox box, VitrinOption chosen) {
  final c = AdaColors.of(context);
  final area = context.findRenderObject()! as RenderBox;
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final place = area.localToGlobal(Offset.zero, ancestor: overlay) & area.size;
  return showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(
        place.translate(0, area.size.height + 4), Offset.zero & overlay.size),
    constraints: BoxConstraints(minWidth: area.size.width, maxWidth: 280),
    items: [
      for (final option in box.options)
        PopupMenuItem(
          value: option.id,
          height: 36,
          child: Row(children: [
            Expanded(
              child: Text(option.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: option.id == chosen.id
                      ? adaText(13, 800, c.link)
                      : adaText(13, 600, c.text)),
            ),
            const SizedBox(width: 16),
            Text(option.value, style: adaText(13, 700, c.text2, tabular: true)),
          ]),
        ),
    ],
  );
}

/// One entry of a tab: picture, title, and a line such as when or how much.
class VitrinRow extends StatelessWidget {
  const VitrinRow({
    Key? key,
    required this.item,
    required this.strong,
    this.onOpen = _openDefault,
    this.imageSize = 60,
    this.dense = false,
  }) : super(key: key);

  final VitrinItem item;

  /// [VitrinTab.strong] of its tab.
  final bool strong;
  final AdaOpenUrl onOpen;

  final double imageSize;

  /// For the long lists of the panel.
  final bool dense;

  static const double denseImage = 46;

  /// The height of a dense one with a title of two lines.
  static double denseHeight(BuildContext context) {
    final text = MediaQuery.textScalerOf(context).scale(13) * 1.3;
    return (10 + math.max(denseImage, 3 * text + 3)).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return AdaPressable(
      onTap: () => onOpen(item.url),
      ringGap: -2,
      builder: (context, states) {
        final hover = states.contains(WidgetState.hovered);
        return AnimatedContainer(
          duration: kAdaFast,
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: dense ? 5 : 8),
          decoration: BoxDecoration(
            color: hover ? c.rowHover : c.rowHover.withOpacity(0),
            borderRadius: BorderRadius.circular(AdaRadius.control),
          ),
          child: Row(children: [
            _Thumb(item: item, strong: strong, size: imageSize),
            SizedBox(width: dense ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: adaText(
                          dense ? 13 : 13.5, 700, hover ? c.link : c.text)),
                  _ItemInfo(
                    item: item,
                    builder: (info) => info.isEmpty && item.label.isEmpty
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(children: [
                              if (item.label.isNotEmpty) ...[
                                VitrinLabel(item.label),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(info,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: strong
                                        ? adaText(13, 800, c.brandText,
                                            tabular: true)
                                        : adaText(12, 600, c.text2)),
                              ),
                            ]),
                          ),
                  ),
                ],
              ),
            ),
          ]),
        );
      },
    );
  }
}

/// Gives [builder] the line under a title: how long ago it was, kept up to date,
/// or else what the server wrote.
class _ItemInfo extends StatefulWidget {
  const _ItemInfo({required this.item, required this.builder});

  final VitrinItem item;
  final Widget Function(String info) builder;

  @override
  State<_ItemInfo> createState() => _ItemInfoState();
}

class _ItemInfoState extends State<_ItemInfo> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _setTimer();
  }

  @override
  void didUpdateWidget(_ItemInfo old) {
    super.didUpdateWidget(old);
    _setTimer();
  }

  void _setTimer() {
    if (widget.item.time == null) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??=
          Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = widget.item.time;
    final ago =
        time == null ? '' : AdaStrings.current.timeAgo(time, vitrinNow());
    return widget.builder(ago.isEmpty ? widget.item.info : ago);
  }
}

/// A small, pale pill: "Reklam".
class VitrinLabel extends StatelessWidget {
  const VitrinLabel(this.text, {Key? key, this.fill, this.ink})
      : super(key: key);

  final String text;

  /// On a banner; else those of the theme.
  final Color? fill;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
          color: fill ?? c.label,
          borderRadius: BorderRadius.circular(AdaRadius.pill)),
      child: Text(text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: adaText(10.5, 700, ink ?? c.text2)),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.item, required this.strong, required this.size});

  final VitrinItem item;
  final bool strong;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final placeholder = ColoredBox(
      color: strong ? c.adBox : c.iconBox,
      child: item.play
          ? null
          : Icon(
              strong ? Icons.sell_outlined : Icons.newspaper_rounded,
              size: size * 0.42,
              color: strong ? AdaBrand.turuncu : c.iconBoxIcon,
            ),
    );
    final bytes = item.thumb;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AdaRadius.small),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(fit: StackFit.expand, children: [
          if (bytes == null)
            placeholder
          else
            Image(
              image: AdaStillImage(bytes),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => placeholder,
            ),
          if (item.play)
            Center(
              child: Container(
                width: size * 0.46,
                height: size * 0.46,
                decoration: BoxDecoration(
                    color: AdaBrand.gece.withOpacity(0.72),
                    shape: BoxShape.circle),
                child: Icon(Icons.play_arrow_rounded,
                    size: size * 0.34, color: Colors.white),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Whether there is anything to draw: a picture alone may still be missing.
bool isVitrinBannerReady(VitrinBanner? banner, VitrinImages images) =>
    banner != null && (banner.hasText || images[banner.image] != null);

/// Banner at the bottom of the left column; all of it is one link. To be built
/// only when [isVitrinBannerReady].
class VitrinBannerCard extends StatelessWidget {
  const VitrinBannerCard({
    Key? key,
    required this.banner,
    this.brand,
    required this.images,
    this.onOpen = _openDefault,
  }) : super(key: key);

  final VitrinBanner banner;
  final VitrinBrand? brand;
  final VitrinImages images;
  final AdaOpenUrl onOpen;

  /// The pictures should be 600 by 320.
  static const double _shape = 320 / 600;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final picture = images[banner.image];
    Widget face(Set<WidgetState> states) => ClipRRect(
          borderRadius: BorderRadius.circular(AdaRadius.card),
          child: picture == null ? _plain(c, states) : _full(picture, states),
        );
    final target = banner.target;
    if (target == null) return face(const {});
    return AdaPressable(
      onTap: () => onOpen(target),
      radius: AdaRadius.card,
      // The button is not drawn on a picture without text.
      semanticLabel: banner.hasText
          ? null
          : banner.button?.label ??
              brand?.name ??
              AdaStrings.current.openInBrowser,
      builder: (_, states) => face(states),
    );
  }

  Widget _plain(AdaColors c, Set<WidgetState> states) {
    final wanted = _colorOf(banner.background);
    final custom = wanted == null ? null : adaInkOn(wanted);
    final background = custom == null ? c.banner : wanted!;
    final ink = custom ?? Colors.white;
    return CustomPaint(
      painter: _BannerPainter(
          background,
          custom == null
              ? AdaBrand.turuncu.withOpacity(0.18)
              : ink.withOpacity(0.10)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (brand != null) ...[
              _besideLabel(_brandMark(brand!, ink), background, ink),
              const SizedBox(height: 11),
              ..._texts(states, ink, background),
            ] else
              _besideLabel(
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: _texts(states, ink, background)),
                  background,
                  ink),
          ],
        ),
      ),
    );
  }

  /// [child] with the label at its right, in the corner of the banner.
  Widget _besideLabel(Widget child, Color background, Color ink) => banner
          .label.isEmpty
      ? child
      : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Align(alignment: Alignment.centerLeft, child: child)),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: VitrinLabel(banner.label,
                // Away from the ink, so that it can be read as well.
                fill: Color.lerp(background,
                    ink == Colors.white ? Colors.black : Colors.white, 0.22),
                ink: ink),
          ),
        ]);

  Widget _brandMark(VitrinBrand brand, Color ink) {
    final dark = ink == Colors.white;
    final logo = brand.logoFor(dark: dark);
    if (logo == kVitrinKktcLogo) return KktcMark(kHeight: 14, onDark: dark);
    final picture = images[logo];
    return picture == null
        ? Text(brand.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: adaText(16, 800, ink))
        : _Logo(picture: picture, name: brand.name, height: 22, maxWidth: 180);
  }

  /// The picture at its full size. Text stands on a dark shade that starts below
  /// the middle of the picture; when it needs more room the banner grows.
  Widget _full(AdaStillImage picture, Set<WidgetState> states) => LayoutBuilder(
        builder: (context, box) {
          final height = box.maxWidth * _shape;
          return Stack(alignment: Alignment.bottomLeft, children: [
            // Without text this alone gives the size.
            SizedBox(width: box.maxWidth, height: height),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: height,
              child: Image(
                image: picture,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                filterQuality: FilterQuality.medium,
              ),
            ),
            if (banner.hasText)
              Padding(
                padding: EdgeInsets.only(top: height / 2),
                child: CustomPaint(
                  painter: _ShadePainter(height),
                  child: Container(
                    width: box.maxWidth,
                    padding: const EdgeInsets.fromLTRB(
                        16, _ShadePainter.fade, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: _texts(states, Colors.white, AdaBrand.gece),
                    ),
                  ),
                ),
              ),
            if (banner.label.isNotEmpty)
              Positioned(
                top: 10,
                right: 10,
                child: VitrinLabel(banner.label,
                    fill: AdaBrand.gece.withOpacity(0.72), ink: Colors.white),
              ),
          ]);
        },
      );

  List<Widget> _texts(Set<WidgetState> states, Color ink, Color background) {
    final button = banner.button;
    final pale = Color.lerp(background, ink, 0.78)!;
    return [
      if (banner.title.isNotEmpty)
        Text(banner.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: adaText(15, 800, ink)),
      if (banner.text.isNotEmpty) ...[
        if (banner.title.isNotEmpty) const SizedBox(height: 4),
        Text(banner.text,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: adaText(12.5, 500,
                adaContrast(pale, background) >= kAdaMinContrast ? pale : ink,
                height: 1.4)),
      ],
      if (button != null) ...[
        const SizedBox(height: 12),
        AdaButtonFace(
          label: button.label,
          states: states,
          kind: AdaButtonKind.vitrin,
          color: _colorOf(button.color),
          height: 32,
          fontSize: 12.5,
          radius: AdaRadius.pill,
          padding: 14,
        ),
      ],
    ];
  }
}

/// Behind the text on a picture: gets dark over [fade], and is solid from the
/// bottom edge of the picture on.
class _ShadePainter extends CustomPainter {
  const _ShadePainter(this.pictureHeight);

  static const double fade = 16;

  final double pictureHeight;

  @override
  void paint(Canvas canvas, Size size) {
    // The shade ends where the banner ends and never starts above the middle.
    final onPicture = math.min(size.height, pictureHeight / 2);
    final grown = size.height > onPicture;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AdaBrand.gece.withOpacity(0),
            AdaBrand.gece.withOpacity(0.78),
            AdaBrand.gece.withOpacity(grown ? 1 : 0.90),
          ],
          stops: [0, fade / onPicture, 1],
        ).createShader(Offset.zero & Size(size.width, onPicture)),
    );
  }

  @override
  bool shouldRepaint(_ShadePainter old) => old.pictureHeight != pictureHeight;
}

class _BannerPainter extends CustomPainter {
  const _BannerPainter(this.background, this.ring);

  final Color background;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    canvas.drawCircle(
      size.bottomRight(Offset.zero),
      72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28
        ..color = ring,
    );
  }

  @override
  bool shouldRepaint(_BannerPainter old) =>
      old.background != background || old.ring != ring;
}

/// Titles only: the card of a narrow window and the tight session end use it.
class VitrinTitleList extends StatelessWidget {
  const VitrinTitleList(
      {Key? key, required this.highlights, this.onOpen = _openDefault})
      : super(key: key);

  final List<VitrinHighlight> highlights;
  final AdaOpenUrl onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (:item, :strong) in highlights)
          AdaPressable(
            onTap: () => onOpen(item.url),
            radius: 6,
            builder: (context, states) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: LayoutBuilder(
                builder: (context, box) => Row(children: [
                  if (item.label.isNotEmpty) ...[
                    ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: box.maxWidth * 0.3),
                        child: VitrinLabel(item.label)),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: adaText(
                            13,
                            700,
                            states.contains(WidgetState.hovered)
                                ? c.link
                                : c.text)),
                  ),
                  // Outside the title, so a long title never hides the price.
                  if (strong)
                    _ItemInfo(
                      item: item,
                      builder: (info) => info.isEmpty
                          ? const SizedBox.shrink()
                          : ConstrainedBox(
                              constraints: BoxConstraints(
                                  // A label must leave room for the title too.
                                  maxWidth: box.maxWidth *
                                      (item.label.isEmpty ? 0.6 : 0.4)),
                              child: Text(' · $info',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: adaText(13, 800, c.brandText,
                                      tabular: true)),
                            ),
                    ),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}
