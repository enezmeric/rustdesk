import 'package:flutter/material.dart';

import '../links.dart';
import '../strings.dart';
import '../theme.dart';
import '../vitrin_images.dart';
import '../vitrin_model.dart';
import 'buttons.dart';
import 'vitrin.dart';

void _openDefault(String url) => openAdaUrl(url);

/// What both sides see when a remote session has ended. Fills its place with
/// the window background and centres the card. The app shows it only when the
/// organisation switch is on; what stands under the length is up to the server.
class AdaSessionEnd extends StatelessWidget {
  const AdaSessionEnd({
    Key? key,
    required this.duration,
    required this.vitrin,
    required this.images,
    required this.onClose,
    this.onOpen = _openDefault,
    this.compact = false,
  }) : super(key: key);

  final Duration duration;
  final Vitrin? vitrin;
  final VitrinImages images;
  final VoidCallback onClose;
  final AdaOpenUrl onOpen;

  /// For the narrow connection window: no pictures, buttons on top of each other.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    final open = vitrin?.end?.open ?? false;
    final banner = open && isVitrinBannerReady(vitrin!.end!.banner, images)
        ? vitrin!.end!.banner
        : null;
    // The banner takes the place of the entries and their button.
    final panel = open && banner == null ? vitrin!.panel : null;
    final brand = vitrin?.brand;
    // None when the panel has only pictures; then its button stands alone.
    final highlights = panel?.highlights ?? const [];
    final button = panel?.button;
    final edge = compact ? 20.0 : 28.0;
    // As in the panel: rows keep 8 px of their own for the hover shape.
    Widget inset(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8), child: child);
    final close = AdaButton(
      label: s.close,
      onTap: onClose,
      kind: AdaButtonKind.secondary,
      expand: true,
    );
    final card = Container(
      constraints: const BoxConstraints(maxWidth: 520),
      padding: EdgeInsets.symmetric(horizontal: edge - 8, vertical: edge),
      decoration: c.cardDecoration(AdaRadius.large),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 44,
              decoration:
                  BoxDecoration(color: c.iconBox, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: 24, color: c.iconBoxIcon),
            ),
          ),
          const SizedBox(height: 12),
          Text(s.sessionEnded,
              textAlign: TextAlign.center,
              style: adaText(compact ? 18 : 22, 800, c.text)),
          const SizedBox(height: 2),
          Text(s.sessionLength(duration),
              textAlign: TextAlign.center, style: adaText(13.5, 500, c.text2)),
          if (banner != null || highlights.isNotEmpty) ...[
            SizedBox(height: compact ? 16 : 20),
            inset(Container(height: 1, color: c.line)),
            SizedBox(height: compact ? 14 : 18),
          ],
          if (banner != null)
            inset(VitrinBannerCard(
                banner: banner, brand: brand, images: images, onOpen: onOpen)),
          if (highlights.isNotEmpty) ...[
            if (brand != null) ...[
              inset(Align(
                  alignment: Alignment.centerLeft,
                  child: VitrinBrandLine(
                      brand: brand,
                      images: images,
                      fontSize: compact ? 14 : 15))),
              SizedBox(height: compact ? 4 : 6),
            ],
            if (compact)
              inset(VitrinTitleList(highlights: highlights, onOpen: onOpen))
            else
              for (final (:item, :strong) in highlights)
                VitrinRow(
                    item: item, strong: strong, imageSize: 52, onOpen: onOpen),
          ],
          SizedBox(height: compact ? 14 : 18),
          if (button == null)
            inset(close)
          else if (compact) ...[
            inset(VitrinMainButton(button: button, onOpen: onOpen)),
            const SizedBox(height: 8),
            inset(close),
          ] else
            inset(Row(children: [
              Expanded(child: VitrinMainButton(button: button, onOpen: onOpen)),
              const SizedBox(width: 12),
              Expanded(child: close),
            ])),
        ],
      ),
    );
    return ColoredBox(
      color: c.page,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 12 : 24),
          child: card,
        ),
      ),
    );
  }
}
