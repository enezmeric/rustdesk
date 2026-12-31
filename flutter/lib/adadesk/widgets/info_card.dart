import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';

/// Setup and help card of the left column (install, service, permission...).
class AdaInfoCard extends StatelessWidget {
  const AdaInfoCard({
    Key? key,
    required this.icon,
    required this.text,
    this.title,
    this.actionLabel,
    this.onAction,
    this.helpLabel,
    this.onHelp,
    this.onClose,
  }) : super(key: key);

  factory AdaInfoCard.install({Key? key, required VoidCallback onInstall}) {
    final s = AdaStrings.current;
    return AdaInfoCard(
      key: key,
      icon: Icons.install_desktop_rounded,
      title: s.installTitle,
      text: s.installText,
      actionLabel: s.install,
      onAction: onInstall,
    );
  }

  /// [onDownload] opens only `kAdaHomeUrl`.
  factory AdaInfoCard.update(
      {Key? key,
      required String version,
      required VoidCallback onDownload,
      VoidCallback? onClose}) {
    final s = AdaStrings.current;
    return AdaInfoCard(
      key: key,
      icon: Icons.system_update_alt_rounded,
      title: s.updateTitle,
      text: s.updateText(version),
      actionLabel: s.download,
      onAction: onDownload,
      onClose: onClose,
    );
  }

  final IconData icon;
  final String? title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? helpLabel;
  final VoidCallback? onHelp;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final title = this.title ?? '';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: c.cardDecoration(AdaRadius.card),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdaIconBox(icon: icon, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty) ...[
                  Text(title, style: adaText(14, 800, c.text)),
                  const SizedBox(height: 3),
                ],
                Text(text, style: adaText(13, 500, c.text2, height: 1.4)),
                if (actionLabel != null || helpLabel != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (actionLabel != null)
                        AdaButton(
                          label: actionLabel!,
                          onTap: onAction,
                          kind: AdaButtonKind.secondary,
                          height: 34,
                          fontSize: 13,
                          padding: 16,
                        ),
                      if (helpLabel != null)
                        AdaTextLink(label: helpLabel!, onTap: onHelp),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null)
            AdaIconButton(
              icon: Icons.close_rounded,
              tooltip: AdaStrings.current.close,
              onTap: onClose,
              size: 24,
              iconSize: 16,
            ),
        ],
      ),
    );
  }
}

/// Pale box with an icon or the picture of an operating system in it.
class AdaIconBox extends StatelessWidget {
  const AdaIconBox({Key? key, this.icon, this.child, this.size = 40})
      : super(key: key);

  final IconData? icon;
  final Widget? child;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.iconBox,
        borderRadius: BorderRadius.circular(AdaRadius.small),
      ),
      child: child ?? Icon(icon, size: size * 0.55, color: c.iconBoxIcon),
    );
  }
}
