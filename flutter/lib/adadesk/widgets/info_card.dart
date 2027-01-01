import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';
import '../updater.dart';
import '../vitrin_model.dart';
import 'buttons.dart';

/// The card of the left column (security, notice, new version, setup, help).
class AdaInfoCard extends StatelessWidget {
  const AdaInfoCard({
    Key? key,
    required this.icon,
    required this.text,
    this.title,
    this.label,
    this.actionLabel,
    this.actionColor,
    this.onAction,
    this.helpLabel,
    this.onHelp,
    this.onClose,
    this.showTextFirst = false,
    this.compact = false,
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

  /// Windows lets no program pin itself to the taskbar, so an installed one
  /// says once how to do it.
  factory AdaInfoCard.pinTip({Key? key, required VoidCallback onClose}) {
    final s = AdaStrings.current;
    return AdaInfoCard(
      key: key,
      icon: Icons.push_pin_outlined,
      title: s.pinTitle,
      text: s.pinText,
      actionLabel: s.ok,
      onAction: onClose,
    );
  }

  /// [onDownload] opens only `kAdaHomeUrl`. With a [status] Adadesk can update
  /// itself: then the button is [onUpdate] and the card shows how far it is.
  factory AdaInfoCard.update(
          {Key? key,
          required String version,
          required VoidCallback onDownload,
          AdaUpdateStatus? status,
          VoidCallback? onUpdate,
          VoidCallback? onClose}) =>
      AdaInfoCard._update(
        key: key,
        icon: Icons.system_update_alt_rounded,
        title: AdaStrings.current.updateTitle,
        version: version,
        onDownload: onDownload,
        status: status,
        onUpdate: onUpdate,
        onClose: onClose,
      );

  factory AdaInfoCard._update(
      {Key? key,
      required IconData icon,
      required String title,
      required String version,
      required VoidCallback onDownload,
      AdaUpdateStatus? status,
      VoidCallback? onUpdate,
      VoidCallback? onClose}) {
    final s = AdaStrings.current;
    final text = switch (status?.stage) {
      AdaUpdateStage.checking => s.updateChecking,
      AdaUpdateStage.downloading => s.updateDownloading(status?.percent),
      AdaUpdateStage.verifying => s.updateVerifying,
      AdaUpdateStage.installing => s.updateInstalling,
      AdaUpdateStage.waiting => status!.waitsForConnection
          ? s.updateError(status.error)
          : s.updateReady,
      AdaUpdateStage.error => s.updateError(status!.error),
      _ => null,
    };
    final isBusy = status?.isBusy == true;
    final hasFailed =
        status?.stage == AdaUpdateStage.error && !status!.asksAgain;
    final canUpdate = status != null && onUpdate != null && !hasFailed;
    return AdaInfoCard(
      key: key,
      icon: icon,
      title: title,
      text: text ?? s.updateText(version),
      actionLabel: isBusy
          ? null
          : canUpdate
              ? status.stage == AdaUpdateStage.waiting
                  ? s.installNow
                  : s.update
              : hasFailed
                  ? s.downloadFromSite
                  : s.download,
      onAction: canUpdate ? onUpdate : onDownload,
      onClose: isBusy ? null : onClose,
      showTextFirst: text != null,
    );
  }

  /// [version] or an earlier one closes a security hole, so this one cannot be
  /// closed.
  factory AdaInfoCard.security(
          {Key? key,
          required String version,
          required VoidCallback onDownload,
          AdaUpdateStatus? status,
          VoidCallback? onUpdate}) =>
      AdaInfoCard._update(
        key: key,
        icon: Icons.security_update_warning_rounded,
        title: AdaStrings.current.securityTitle,
        version: version,
        onDownload: onDownload,
        status: status,
        onUpdate: onUpdate,
      );

  /// A notice of the vitrin. Unlike a new version it is not signed, so the app
  /// itself says above the text of the server what it is.
  factory AdaInfoCard.notice(VitrinNotice notice,
      {Key? key,
      required void Function(String url) onOpen,
      required VoidCallback onClose}) {
    final button = notice.button;
    return AdaInfoCard(
      key: key,
      icon: Icons.campaign_outlined,
      label: AdaStrings.current.notice,
      title: notice.title,
      text: notice.text,
      actionLabel: button?.label,
      actionColor: button?.color == null ? null : Color(button!.color!),
      onAction: button == null ? null : () => onOpen(button.url),
      onClose: notice.closable ? onClose : null,
    );
  }

  final IconData icon;
  final String? title;
  final String text;

  /// Small line above the title.
  final String? label;
  final String? actionLabel;

  /// A wish of the server, see [adaVitrinButtonStyle].
  final Color? actionColor;
  final VoidCallback? onAction;
  final String? helpLabel;
  final VoidCallback? onHelp;
  final VoidCallback? onClose;

  /// In one line the text is shown and not the title: it says what is going on.
  final bool showTextFirst;

  /// One line, for a low window: the text moves into a tooltip.
  final bool compact;

  /// The same card in one line.
  AdaInfoCard asCompact() => AdaInfoCard(
        icon: icon,
        title: title,
        text: text,
        label: label,
        actionLabel: actionLabel,
        actionColor: actionColor,
        onAction: onAction,
        helpLabel: helpLabel,
        onHelp: onHelp,
        onClose: onClose,
        showTextFirst: showTextFirst,
        compact: true,
      );

  AdaButtonKind get _actionKind =>
      actionColor == null ? AdaButtonKind.secondary : AdaButtonKind.vitrin;

  Widget _label(AdaColors c) =>
      Text(label!, style: adaText(11.5, 700, c.text2));

  Widget _close() => AdaIconButton(
        icon: Icons.close_rounded,
        tooltip: AdaStrings.current.close,
        onTap: onClose,
        size: 24,
        iconSize: 16,
      );

  Widget _buildCompact(AdaColors c) {
    final title = showTextFirst ? '' : this.title ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: c.cardDecoration(AdaRadius.card),
      child: Row(children: [
        AdaIconBox(icon: icon, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Tooltip(
            message: text,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (label != null) _label(c),
                Text(title.isEmpty ? text : title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(13, title.isEmpty ? 600 : 800, c.text,
                        height: 1.25)),
              ],
            ),
          ),
        ),
        if (helpLabel != null)
          AdaIconButton(
              icon: Icons.help_outline_rounded,
              tooltip: helpLabel!,
              onTap: onHelp,
              size: 28),
        if (actionLabel != null) ...[
          const SizedBox(width: 8),
          // A label of the server may be long.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 104),
            child: AdaButton(
              label: actionLabel!,
              onTap: onAction,
              kind: _actionKind,
              color: actionColor,
              height: 32,
              fontSize: 12.5,
              padding: 12,
            ),
          ),
        ],
        if (onClose != null) _close(),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    if (compact) return _buildCompact(c);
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
                if (label != null) ...[
                  _label(c),
                  const SizedBox(height: 2),
                ],
                if (title.isNotEmpty) ...[
                  Text(title, style: adaText(14, 800, c.text)),
                  const SizedBox(height: 3),
                ],
                if (text.isNotEmpty)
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
                          kind: _actionKind,
                          color: actionColor,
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
          if (onClose != null) _close(),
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
