import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../feed_model.dart';
import '../links.dart';
import '../strings.dart';
import '../theme.dart';
import '../version.dart';
import 'buttons.dart';
import 'kktc_wordmark.dart';
import 'pressable.dart';

/// As on the site: it does not move on with the clock of the computer.
const int kAdaCopyrightYear = 2026;

/// The "About" page of the settings. The copyright of the core, the licence,
/// "no warranty" and the link to the licence page have to stay here (AGPL-3.0).
class AdaAbout extends StatelessWidget {
  const AdaAbout({
    Key? key,
    this.details = const [],
    this.license = '',
    this.onOpen = openAdaUrl,
  }) : super(key: key);

  /// Build date, fingerprint, number: ready lines.
  final List<String> details;
  final String license;
  final void Function(String url) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    Widget line(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(text, style: adaText(14, 500, c.text, height: 1.45)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The drawing has a tenth of its height as margin; the symbol lines up
        // with the text under it.
        Transform.translate(
          offset: const Offset(-4.4, 0),
          child: SvgPicture.asset(
            c.isDark
                ? 'assets/adadesk/logo-yatay-koyu.svg'
                : 'assets/adadesk/logo-yatay.svg',
            height: 44,
            semanticsLabel: kAdaDisplayName,
          ),
        ),
        const SizedBox(height: 14),
        AdaPressable(
          onTap: () => onOpen(kAdaKktcUrl),
          radius: 4,
          builder: (_, __) =>
              KktcText(before: s.kktcProductBefore, after: s.kktcProductAfter),
        ),
        const SizedBox(height: 14),
        SelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line(s.adadeskVersion(kAdadeskVersion)),
              for (final detail in details) line(detail),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            AdaTextLink(label: s.terms, onTap: () => onOpen(adaTermsUrl)),
            AdaTextLink(label: s.privacy, onTap: () => onOpen(adaPrivacyUrl)),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 6,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SelectionArea(
              child: Text(
                  'Copyright © $kAdaCopyrightYear Purslane Tech Pte. Ltd. '
                  '${s.licenseNote}${license.isEmpty ? '' : '\n$license'}',
                  style: adaText(12, 500, c.text3, height: 1.45)),
            ),
            AdaTextLink(
                label: s.license,
                onTap: () => onOpen(kAdaLicenseUrl),
                color: c.text2,
                fontSize: 12,
                weight: 600,
                alwaysUnderlined: true),
          ],
        ),
      ],
    );
  }
}
