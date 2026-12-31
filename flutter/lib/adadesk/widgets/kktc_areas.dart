// The places of KKTC.co in the main window: the panel at the right, the banner
// at the bottom left, and the small card that replaces both in a narrow window.

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../feed_model.dart';
import '../links.dart';
import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';
import 'kktc_wordmark.dart';
import 'pressable.dart';
import 'segmented.dart';
import 'still_image.dart';

typedef AdaOpenUrl = void Function(String url);

void _openDefault(String url) => openAdaUrl(url);

enum KktcTab { news, ads }

class KktcPanel extends StatelessWidget {
  const KktcPanel({
    Key? key,
    required this.feed,
    required this.tab,
    required this.onTabChanged,
    this.loading = false,
    this.onOpen = _openDefault,
    this.now,
  }) : super(key: key);

  final AdaFeed feed;
  final bool loading;

  /// The app remembers the last choice.
  final KktcTab tab;
  final ValueChanged<KktcTab> onTabChanged;
  final AdaOpenUrl onOpen;

  /// For tests and previews.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    final empty = feed.isEmpty && !loading;
    // With only one kind there is nothing to choose.
    final both = feed.news.isNotEmpty && feed.ads.isNotEmpty;
    final shown =
        both || loading ? tab : (feed.ads.isEmpty ? KktcTab.news : KktcTab.ads);
    final items = shown == KktcTab.news ? feed.news : feed.ads;
    // Rows have 8 px of their own for the hover shape, so that pictures and
    // titles line up with everything else.
    Widget inset(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8), child: child);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      decoration: c.cardDecoration(AdaRadius.large),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          inset(SizedBox(
            height: 28,
            child: Row(children: [
              Expanded(
                child: Align(
                    alignment: Alignment.centerLeft, child: KktcText.from()),
              ),
              AdaIconButton(
                icon: Icons.open_in_new_rounded,
                tooltip: s.openKktc,
                onTap: () => onOpen(kAdaKktcUrl),
                size: 28,
                iconSize: 17,
              ),
            ]),
          )),
          const SizedBox(height: 12),
          if (feed.daily.isNotEmpty) ...[
            inset(_DailyStrip(daily: feed.daily, onOpen: onOpen)),
            const SizedBox(height: 12),
          ],
          if (both || loading) ...[
            inset(AdaSegmented<KktcTab>(
              segments: [
                AdaSegment(KktcTab.news, s.news),
                AdaSegment(KktcTab.ads, s.ads),
              ],
              selected: tab,
              onChanged: onTabChanged,
            )),
            const SizedBox(height: 8),
          ],
          Expanded(
            child: AnimatedSwitcher(
              duration: kAdaFade,
              child: loading
                  ? const _Skeleton()
                  : empty
                      ? const _KktcEmpty()
                      : ListView(
                          key: ValueKey(shown),
                          padding: EdgeInsets.zero,
                          children: [
                            for (final item in items)
                              KktcFeedRow(
                                item: item,
                                isAd: shown == KktcTab.ads,
                                onOpen: onOpen,
                                now: now,
                              ),
                          ],
                        ),
            ),
          ),
          const SizedBox(height: 12),
          inset(AdaButton(
            label: empty ? s.goToSite : s.seeAll,
            onTap: () => onOpen(kAdaKktcUrl),
            kind: AdaButtonKind.kktc,
            trailing: Icons.open_in_new_rounded,
            expand: true,
          )),
        ],
      ),
    );
  }
}

class _DailyStrip extends StatelessWidget {
  const _DailyStrip({required this.daily, required this.onOpen});

  final List<AdaDaily> daily;
  final AdaOpenUrl onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    Widget box(AdaDaily d) => AdaPressable(
          onTap: () => onOpen(d.url),
          radius: AdaRadius.small,
          builder: (context, states) => AnimatedContainer(
            duration: kAdaFast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: states.contains(WidgetState.hovered) ? c.iconBox : c.field,
              borderRadius: BorderRadius.circular(AdaRadius.small),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(d.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(11.5, 600, c.text2)),
                const SizedBox(height: 1),
                Text(d.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(14, 800, c.brandText, tabular: true)),
              ],
            ),
          ),
        );
    return Column(children: [
      for (var i = 0; i < daily.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 8),
        Row(children: [
          Expanded(child: box(daily[i])),
          if (i + 1 < daily.length) ...[
            const SizedBox(width: 8),
            Expanded(child: box(daily[i + 1])),
          ],
        ]),
      ],
    ]);
  }
}

/// A news item or an ad: picture, title, and when or how much.
class KktcFeedRow extends StatelessWidget {
  const KktcFeedRow({
    Key? key,
    required this.item,
    required this.isAd,
    this.onOpen = _openDefault,
    this.imageSize = 60,
    this.now,
  }) : super(key: key);

  final AdaFeedItem item;
  final bool isAd;
  final AdaOpenUrl onOpen;
  final double imageSize;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final time = item.time;
    final info = isAd
        ? item.price ?? ''
        : time == null
            ? ''
            : AdaStrings.current.relativeTime(time, now ?? DateTime.now());
    return AdaPressable(
      onTap: () => onOpen(item.url),
      ringGap: -2,
      builder: (context, states) {
        final hover = states.contains(WidgetState.hovered);
        return AnimatedContainer(
          duration: kAdaFast,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: hover ? c.rowHover : c.rowHover.withOpacity(0),
            borderRadius: BorderRadius.circular(AdaRadius.control),
          ),
          child: Row(children: [
            _Thumb(bytes: item.thumb, isAd: isAd, size: imageSize),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: adaText(13.5, 700, hover ? c.link : c.text)),
                  if (info.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(info,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: isAd
                            ? adaText(13, 800, c.brandText, tabular: true)
                            : adaText(12, 600, c.text2)),
                  ],
                ],
              ),
            ),
          ]),
        );
      },
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.bytes, required this.isAd, required this.size});

  final Uint8List? bytes;
  final bool isAd;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final placeholder = ColoredBox(
      color: isAd ? c.adBox : c.iconBox,
      child: Icon(
        isAd ? Icons.sell_outlined : Icons.newspaper_rounded,
        size: size * 0.42,
        color: isAd ? AdaBrand.turuncu : c.iconBoxIcon,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(AdaRadius.small),
      child: SizedBox(
        width: size,
        height: size,
        child: bytes == null
            ? placeholder
            : Image(
                image: AdaStillImage(bytes!),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    Widget bar(double height, double width, double radius) => Container(
          height: height,
          width: width,
          decoration: BoxDecoration(
              color: c.skeleton, borderRadius: BorderRadius.circular(radius)),
        );
    return ListView(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              bar(60, 60, AdaRadius.small),
              const SizedBox(width: 12),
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
    );
  }
}

class _KktcEmpty extends StatelessWidget {
  const _KktcEmpty();

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const KktcMark(kHeight: 26),
          const SizedBox(height: 14),
          Text(AdaStrings.current.kktcAbout,
              textAlign: TextAlign.center,
              style: adaText(13.5, 600, AdaColors.of(context).text2)),
        ]),
      );
}

/// Banner at the bottom of the left column; all of it is one link.
class KktcBanner extends StatelessWidget {
  const KktcBanner({Key? key, this.announcement, this.onOpen = _openDefault})
      : super(key: key);

  final AdaAnnouncement? announcement;
  final AdaOpenUrl onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    final a = announcement;
    return AdaPressable(
      onTap: () => onOpen(a?.url ?? kAdaKktcUrl),
      radius: AdaRadius.card,
      builder: (context, states) => ClipRRect(
        borderRadius: BorderRadius.circular(AdaRadius.card),
        child: CustomPaint(
          painter: _BannerPainter(c.banner),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const KktcMark(kHeight: 14, onDark: true),
                const SizedBox(height: 11),
                Text(a?.title ?? s.bannerTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(15, 800, Colors.white)),
                if ((a?.text ?? s.bannerText).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(a?.text ?? s.bannerText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: adaText(12.5, 500, Colors.white.withOpacity(0.78),
                          height: 1.4)),
                ],
                const SizedBox(height: 12),
                AdaButtonFace(
                  label: s.goToSite,
                  states: states,
                  kind: AdaButtonKind.kktc,
                  height: 32,
                  fontSize: 12.5,
                  radius: AdaRadius.pill,
                  padding: 14,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerPainter extends CustomPainter {
  const _BannerPainter(this.background);

  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    canvas.drawCircle(
      size.bottomRight(Offset.zero),
      72,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 28
        ..color = AdaBrand.turuncu.withOpacity(0.18),
    );
  }

  @override
  bool shouldRepaint(_BannerPainter old) => old.background != background;
}

/// Titles only: the small card and the tight session end use it.
class KktcTitleList extends StatelessWidget {
  const KktcTitleList(
      {Key? key,
      required this.feed,
      this.onOpen = _openDefault,
      this.short = false})
      : super(key: key);

  final AdaFeed feed;

  /// Two titles instead of three, for when there is little height.
  final bool short;
  final AdaOpenUrl onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in short ? feed.shortHighlights : feed.highlights)
          AdaPressable(
            onTap: () => onOpen(item.url),
            radius: 6,
            builder: (context, states) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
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
                if (item.price != null)
                  Text(' · ${item.price}',
                      style: adaText(13, 800, c.brandText, tabular: true)),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Takes the place of the banner when the window has no room for the panel.
class KktcSmallCard extends StatelessWidget {
  const KktcSmallCard(
      {Key? key,
      required this.feed,
      this.onOpen = _openDefault,
      this.compact = false})
      : super(key: key);

  final AdaFeed feed;

  /// Two titles, for a low window.
  final bool compact;
  final AdaOpenUrl onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    return Container(
      padding:
          EdgeInsets.symmetric(horizontal: 16, vertical: compact ? 10 : 16),
      decoration: c.cardDecoration(AdaRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (feed.isEmpty) ...[
            const KktcMark(kHeight: 14),
            const SizedBox(height: 8),
            Text(s.kktcAbout, style: adaText(13, 600, c.text2)),
          ] else ...[
            KktcText.from(fontSize: 14),
            SizedBox(height: compact ? 2 : 6),
            KktcTitleList(feed: feed, onOpen: onOpen, short: compact),
          ],
          SizedBox(height: compact ? 2 : 6),
          AdaTextLink(
            label: feed.isEmpty ? s.goToSite : s.seeAll,
            onTap: () => onOpen(kAdaKktcUrl),
            color: c.kktcText,
            fontSize: 12.5,
            weight: 800,
          ),
        ],
      ),
    );
  }
}
