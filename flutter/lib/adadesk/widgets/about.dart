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

/// The "About" page of the settings. That Adadesk is based on RustDesk, its
/// licence, its copyright and the link to the source have to stay here.
class AdaAbout extends StatelessWidget {
  const AdaAbout({
    Key? key,
    required this.coreVersion,
    this.details = const [],
    this.license = '',
    this.onOpen = openAdaUrl,
  }) : super(key: key);

  final String coreVersion;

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
        SvgPicture.asset(
          c.isDark
              ? 'assets/adadesk/logo-yatay-koyu.svg'
              : 'assets/adadesk/logo-yatay.svg',
          height: 44,
          semanticsLabel: 'Adadesk',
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
              line(s.coreVersion(coreVersion)),
              for (final detail in details) line(detail),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 20, runSpacing: 8, children: [
          AdaTextLink(label: s.sourceCode, onTap: () => onOpen(kAdaSourceUrl)),
          AdaTextLink(label: s.privacy, onTap: () => onOpen(kAdaPrivacyUrl)),
        ]),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: c.field,
              borderRadius: BorderRadius.circular(AdaRadius.control)),
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.aboutBase,
                    style: adaText(13, 700, c.text, height: 1.45)),
                const SizedBox(height: 4),
                Text(
                    'Copyright © ${DateTime.now().year} Purslane Tech Pte. Ltd.'
                    '${license.isEmpty ? '' : '\n$license'}',
                    style: adaText(12.5, 500, c.text2, height: 1.45)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
