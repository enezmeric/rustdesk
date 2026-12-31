import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';
import 'pressable.dart';

const double kAdaTitleBarHeight = 40;

/// Small icon and "Adadesk", at the left of the title bar.
class AdaTitleBrand extends StatelessWidget {
  const AdaTitleBrand({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset('assets/adadesk/simge-kucuk.svg',
            width: 20, height: 20, excludeFromSemantics: true),
        const SizedBox(width: 8),
        // The drawn name of the logo: "AdaDesk" in two colours. In texts, and
        // for Windows, the name stays "Adadesk".
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Ada'),
            TextSpan(
                text: 'Desk',
                style: TextStyle(
                    color: c.isDark ? AdaBrand.turkuaz : AdaBrand.deniz)),
          ]),
          semanticsLabel: 'Adadesk',
          style: adaText(14, 800, c.brandText),
        ),
      ],
    );
  }
}

/// One tab of the title bar.
class AdaTitleTab extends StatelessWidget {
  const AdaTitleTab({
    Key? key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onClose,
    this.maxLabelWidth = 200,
  }) : super(key: key);

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Null for a tab that cannot be closed.
  final VoidCallback? onClose;
  final double maxLabelWidth;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final closable = onClose != null;
    // The close button stands beside the tab's own click area, not inside it.
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        AdaPressable(
          onTap: onTap,
          radius: AdaRadius.pill,
          selected: selected,
          builder: (context, states) => AnimatedContainer(
            duration: kAdaFast,
            height: 28,
            alignment: Alignment.center,
            padding: EdgeInsets.only(left: 14, right: closable ? 30 : 14),
            decoration: BoxDecoration(
              color: selected
                  ? c.card
                  : c.card.withOpacity(
                      states.contains(WidgetState.hovered) ? 0.55 : 0),
              borderRadius: BorderRadius.circular(AdaRadius.pill),
              boxShadow: selected ? c.softShadow : null,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxLabelWidth),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: selected
                    ? adaText(13, 700, c.text)
                    : adaText(13, 600, c.text2),
              ),
            ),
          ),
        ),
        if (closable)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: AdaIconButton(
              icon: Icons.close_rounded,
              tooltip: AdaStrings.current.closeTab,
              onTap: onClose,
              size: 20,
              iconSize: 14,
            ),
          ),
      ],
    );
  }
}
