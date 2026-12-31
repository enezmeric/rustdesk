import 'package:flutter/material.dart';

import '../theme.dart';
import 'pressable.dart';

class AdaSegment<T> {
  const AdaSegment(this.value, this.label, {this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Segmented control: one track, the selected part is a raised pill.
class AdaSegmented<T> extends StatelessWidget {
  const AdaSegmented({
    Key? key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 36,
    this.fontSize = 13,
    this.expand = true,
    this.outlined = false,
    this.partPadding = 12,
    this.onReorder,
    this.previewStates = const {},
  }) : super(key: key);

  final List<AdaSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final double fontSize;

  /// Equal parts over the whole width; otherwise each is as wide as its label.
  final bool expand;

  /// A thin line around the track, for when it lies on the window background.
  final bool outlined;

  /// Beside each label.
  final double partPadding;

  /// Lets the parts be dragged to another place; only without [expand].
  final ReorderCallback? onReorder;
  final Map<T, Set<WidgetState>> previewStates;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    const inset = 3.0;
    Widget part(AdaSegment<T> s) {
      final isSelected = s.value == selected;
      return AdaPressable(
        onTap: () => onChanged(s.value),
        radius: AdaRadius.small - inset,
        ringGap: -2,
        selected: isSelected,
        previewStates: previewStates[s.value],
        builder: (context, states) {
          final ink = isSelected || states.contains(WidgetState.hovered)
              ? c.text
              : c.text2;
          return AnimatedContainer(
            duration: kAdaFast,
            alignment: expand ? Alignment.center : null,
            padding: EdgeInsets.symmetric(horizontal: partPadding),
            decoration: BoxDecoration(
              color: isSelected ? c.segment : c.segment.withOpacity(0),
              borderRadius: BorderRadius.circular(AdaRadius.small - inset),
              boxShadow: isSelected ? c.softShadow : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (s.icon != null) ...[
                  Icon(s.icon, size: fontSize + 3, color: ink),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(s.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: adaText(fontSize, 700, ink)),
                ),
              ],
            ),
          );
        },
      );
    }

    return Container(
      height: height,
      padding: EdgeInsets.all(outlined ? inset - 1 : inset),
      decoration: BoxDecoration(
        color: c.field,
        borderRadius: BorderRadius.circular(AdaRadius.small),
        border: outlined ? Border.all(color: c.line) : null,
      ),
      child: onReorder != null && !expand
          ? ReorderableListView(
              scrollDirection: Axis.horizontal,
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              physics: const ClampingScrollPhysics(),
              proxyDecorator: (child, _, __) =>
                  Material(type: MaterialType.transparency, child: child),
              onReorder: onReorder!,
              children: [
                for (final (i, s) in segments.indexed)
                  ReorderableDragStartListener(
                      key: ValueKey(s.value), index: i, child: part(s)),
              ],
            )
          : Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in segments)
                  expand ? Expanded(child: part(s)) : Flexible(child: part(s)),
              ],
            ),
    );
  }
}
