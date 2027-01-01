import 'package:flutter/material.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';
import 'pressable.dart';

/// Top of the connection window: who is connecting, or is connected.
class AdaRequestHeader extends StatelessWidget {
  const AdaRequestHeader({
    Key? key,
    required this.title,
    required this.name,
    required this.number,
    this.avatar,
    this.status,
  }) : super(key: key);

  /// The sentence with the name and the number in it.
  final String title;
  final String name;
  final String number;

  /// The app's own avatar at 44 px. Given the first letter, for when there is no
  /// picture or it cannot be drawn.
  final Widget? Function(Widget initial)? avatar;

  /// Slot under the title: the number and the running time. Its text is white
  /// by default.
  final Widget? status;

  @override
  Widget build(BuildContext context) {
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
      padding: const EdgeInsets.all(12),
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
                message: trimmed.isEmpty ? number : trimmed,
                child: Text(title,
                    style: adaText(15, 800, Colors.white, height: 1.25)),
              ),
              if (status != null) ...[
                const SizedBox(height: 4),
                DefaultTextStyle(
                    style: adaText(12.5, 600, Colors.white, tabular: true),
                    child: status!),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}

/// A line that shows and hides what is under it ("İzinleri değiştir").
class AdaFold extends StatelessWidget {
  const AdaFold({
    Key? key,
    required this.label,
    required this.isOpen,
    required this.onTap,
    required this.children,
    this.summary = '',
  }) : super(key: key);

  final String label;

  /// Under the label while it is folded; never cut.
  final String summary;
  final bool isOpen;
  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Container(
      decoration: c.cardDecoration(AdaRadius.control, withShadow: false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdaPressable(
            onTap: onTap,
            ringGap: -2,
            builder: (context, states) => Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: adaText(
                              13,
                              700,
                              states.contains(WidgetState.hovered)
                                  ? c.link
                                  : c.text)),
                      if (!isOpen && summary.isNotEmpty)
                        Text(summary, style: adaText(12, 600, c.text2)),
                    ],
                  ),
                ),
                Icon(
                    isOpen
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 20,
                    color: c.text2),
              ]),
            ),
          ),
          if (isOpen) ...[...children, const SizedBox(height: 4)],
        ],
      ),
    );
  }
}

/// Only the picture of a switch: on and off differ in colour and in place.
class AdaSwitchFace extends StatelessWidget {
  const AdaSwitchFace({Key? key, required this.value, this.enabled = true})
      : super(key: key);

  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: AnimatedContainer(
        duration: kAdaFast,
        width: 36,
        height: 20,
        padding: const EdgeInsets.all(3),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        decoration: BoxDecoration(
          color: value ? c.primary : (c.isDark ? c.segment : c.text3),
          borderRadius: BorderRadius.circular(AdaRadius.pill),
        ),
        child: Container(
          width: 14,
          height: 14,
          decoration:
              const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// A switch with its name; the whole row can be clicked.
class AdaSwitchRow extends StatelessWidget {
  const AdaSwitchRow({
    Key? key,
    required this.label,
    required this.value,
    required this.onChanged,
  }) : super(key: key);

  final String label;
  final bool value;

  /// Null when it cannot be changed.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final enabled = onChanged != null;
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: AdaPressable(
          onTap: enabled ? () => onChanged!(!value) : null,
          ringGap: -2,
          builder: (context, states) => Container(
            constraints: const BoxConstraints(minHeight: 34),
            color: states.contains(WidgetState.hovered) ? c.rowHover : null,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: Text(label,
                    style: adaText(13, 600, enabled ? c.text : c.text3)),
              ),
              const SizedBox(width: 8),
              AdaSwitchFace(value: value, enabled: enabled),
            ]),
          ),
        ),
      ),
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
