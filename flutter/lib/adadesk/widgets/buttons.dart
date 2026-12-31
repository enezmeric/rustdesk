import 'package:flutter/material.dart';

import '../theme.dart';
import 'pressable.dart';

enum AdaButtonKind {
  primary,
  secondary,

  /// Secondary with the label in the error colour ("Reddet").
  danger,

  /// Filled with the error colour, for the one main action that ends something
  /// ("Bağlantıyı kes").
  dangerFilled,

  /// Only for the vitrin: orange, or the colour that the server gives.
  vitrin,
}

class AdaButton extends StatelessWidget {
  const AdaButton({
    Key? key,
    required this.label,
    required this.onTap,
    this.kind = AdaButtonKind.primary,
    this.height = 42,
    this.fontSize = 14,
    this.radius = AdaRadius.control,
    this.padding = 18,
    this.icon,
    this.trailing,
    this.expand = false,
    this.color,
    this.previewStates,
  }) : super(key: key);

  final String label;
  final VoidCallback? onTap;
  final AdaButtonKind kind;
  final double height;
  final double fontSize;
  final double radius;
  final double padding;
  final IconData? icon;
  final IconData? trailing;
  final bool expand;

  /// Only with [AdaButtonKind.vitrin].
  final Color? color;
  final Set<WidgetState>? previewStates;

  @override
  Widget build(BuildContext context) {
    return AdaPressable(
      onTap: onTap,
      radius: radius,
      previewStates: previewStates,
      builder: (context, states) => AdaButtonFace(
        label: label,
        states: states,
        kind: kind,
        height: height,
        fontSize: fontSize,
        radius: radius,
        padding: padding,
        icon: icon,
        trailing: trailing,
        expand: expand,
        color: color,
      ),
    );
  }
}

/// Only the picture of the button, for places where a bigger area is clickable.
class AdaButtonFace extends StatelessWidget {
  const AdaButtonFace({
    Key? key,
    required this.label,
    required this.states,
    this.kind = AdaButtonKind.primary,
    this.height = 42,
    this.fontSize = 14,
    this.radius = AdaRadius.control,
    this.padding = 18,
    this.icon,
    this.trailing,
    this.expand = false,
    this.color,
  }) : super(key: key);

  final String label;
  final Set<WidgetState> states;
  final AdaButtonKind kind;
  final double height;
  final double fontSize;
  final double radius;
  final double padding;
  final IconData? icon;
  final IconData? trailing;
  final bool expand;

  /// Only with [AdaButtonKind.vitrin].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final style = switch (kind) {
      AdaButtonKind.primary => adaPrimaryButtonStyle(c),
      AdaButtonKind.secondary => adaSecondaryButtonStyle(c),
      AdaButtonKind.danger => adaSecondaryButtonStyle(c, danger: true),
      AdaButtonKind.dangerFilled => adaDangerButtonStyle(c),
      AdaButtonKind.vitrin => adaVitrinButtonStyle(c, color: color),
    };
    final outlined =
        kind == AdaButtonKind.secondary || kind == AdaButtonKind.danger;
    final ink = style.foregroundColor!.resolve(states)!;
    final weight = kind == AdaButtonKind.vitrin ? 800 : 700;
    Widget glyph(IconData data) => Icon(data, size: fontSize + 3, color: ink);
    return AnimatedContainer(
      duration: kAdaFast,
      height: height,
      padding: EdgeInsets.symmetric(horizontal: padding),
      decoration: BoxDecoration(
        color: style.backgroundColor!.resolve(states),
        borderRadius: BorderRadius.circular(radius),
        border: outlined ? Border.all(color: c.line) : null,
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[glyph(icon!), const SizedBox(width: 8)],
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: adaText(fontSize, weight, ink)),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), glyph(trailing!)],
        ],
      ),
    );
  }
}

/// Small square button with only an icon. The tooltip is required.
class AdaIconButton extends StatelessWidget {
  const AdaIconButton({
    Key? key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 32,
    this.iconSize = 18,
    this.color,
    this.hoverColor,
    this.previewStates,
  }) : super(key: key);

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? hoverColor;
  final Set<WidgetState>? previewStates;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return AdaPressable(
      onTap: onTap,
      radius: AdaRadius.small,
      tooltip: tooltip,
      previewStates: previewStates,
      builder: (context, states) => AnimatedContainer(
        duration: kAdaFast,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: states.contains(WidgetState.hovered)
              ? hoverColor ?? c.field
              : (hoverColor ?? c.field).withOpacity(0),
          borderRadius: BorderRadius.circular(AdaRadius.small),
        ),
        child: Icon(icon,
            size: iconSize,
            color: states.contains(WidgetState.disabled)
                ? c.text3
                : color ?? c.text2),
      ),
    );
  }
}

/// Text that acts as a button ("Yardım").
class AdaTextLink extends StatelessWidget {
  const AdaTextLink({
    Key? key,
    required this.label,
    required this.onTap,
    this.color,
    this.fontSize = 13,
    this.weight = 700,
    this.trailing,
    this.alwaysUnderlined = false,
  }) : super(key: key);

  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final double fontSize;
  final int weight;
  final IconData? trailing;
  final bool alwaysUnderlined;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? AdaColors.of(context).link;
    return AdaPressable(
      onTap: onTap,
      radius: 4,
      builder: (context, states) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: adaText(fontSize, weight, ink).copyWith(
                decoration:
                    alwaysUnderlined || states.contains(WidgetState.hovered)
                        ? TextDecoration.underline
                        : TextDecoration.none,
                decorationColor: ink,
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 4),
            Icon(trailing, size: fontSize + 2, color: ink),
          ],
        ],
      ),
    );
  }
}
