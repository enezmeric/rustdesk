import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';

/// Top of the connection window: who is connecting.
class AdaRequestHeader extends StatelessWidget {
  const AdaRequestHeader({
    Key? key,
    required this.name,
    required this.number,
    this.avatar,
    this.status,
    this.trailing,
  }) : super(key: key);

  final String name;
  final String number;

  /// The app's own avatar at 44 px. Given the first letter, for when there is no
  /// picture or it cannot be drawn.
  final Widget? Function(Widget initial)? avatar;

  /// Slot under the number: the app's state line and running time. Its text is
  /// white by default.
  final Widget? status;

  /// Slot at the right: the chat or file list button.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final white92 = Colors.white.withOpacity(0.92);
    final trimmed = name.trim();
    // Only "i" needs care: its capital depends on the language.
    var initial = trimmed.isEmpty ? '?' : trimmed.characters.first;
    initial = initial == 'i' && AdaStrings.current.isTurkish
        ? 'İ'
        : initial.toUpperCase();
    final letter = Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.18), shape: BoxShape.circle),
      child: Text(initial, style: adaText(18, 800, Colors.white)),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AdaBrand.seaGradient,
        borderRadius: BorderRadius.circular(AdaRadius.card),
      ),
      child: Row(children: [
        avatar?.call(letter) ?? letter,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The whole name, for when it is cut.
              Tooltip(
                message: trimmed,
                child: Text(trimmed,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: adaText(16, 800, Colors.white)),
              ),
              Text(number,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adaText(13, 600, white92, tabular: true)),
              if (status != null) ...[
                const SizedBox(height: 4),
                DefaultTextStyle(
                    style: adaText(12.5, 600, Colors.white), child: status!),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}

/// "Reddet" and "Kabul et" of the connection window.
class AdaRequestButtons extends StatelessWidget {
  const AdaRequestButtons({
    Key? key,
    required this.onReject,
    this.onAccept,
    this.extra,
  }) : super(key: key);

  final VoidCallback onReject;

  /// Null hides the button (access by password only).
  final VoidCallback? onAccept;

  /// Slot above the two, e.g. the app's "accept and elevate".
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final s = AdaStrings.current;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (extra != null) ...[extra!, const SizedBox(height: 8)],
        Row(children: [
          Expanded(
            child: AdaButton(
              label: s.reject,
              onTap: onReject,
              kind: AdaButtonKind.danger,
              expand: true,
            ),
          ),
          if (onAccept != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: AdaButton(label: s.accept, onTap: onAccept, expand: true),
            ),
          ],
        ]),
      ],
    );
  }
}
