import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';
import 'pressable.dart';

/// "Uzak bilgisayara bağlan". [field] is usually the app's autocomplete with an
/// [AdaNumberField] as its field view.
class AdaConnectCard extends StatelessWidget {
  const AdaConnectCard({
    Key? key,
    required this.field,
    required this.onConnect,
    required this.onMore,
    this.menuOpen = false,
  }) : super(key: key);

  final Widget field;

  /// Null while the field is empty; the whole button is then disabled.
  final VoidCallback? onConnect;

  /// Gets the bottom right corner of the button on the screen, where the menu
  /// of the other connection types opens.
  final ValueChanged<Offset> onMore;
  final bool menuOpen;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    return Container(
      padding: const EdgeInsets.all(AdaSpace.connectCard),
      decoration: c.cardDecoration(AdaRadius.large),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.connectTitle, style: adaText(20, 800, c.text)),
          const SizedBox(height: 2),
          Text(s.connectText, style: adaText(13.5, 500, c.text2)),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: field),
            const SizedBox(width: 12),
            AdaConnectButton(
                onConnect: onConnect, onMore: onMore, menuOpen: menuOpen),
          ]),
        ],
      ),
    );
  }
}

/// "Bağlan" with a separate part for the other connection types.
class AdaConnectButton extends StatelessWidget {
  const AdaConnectButton({
    Key? key,
    required this.onConnect,
    required this.onMore,
    this.menuOpen = false,
    this.previewStates,
  }) : super(key: key);

  final VoidCallback? onConnect;
  final ValueChanged<Offset> onMore;
  final bool menuOpen;
  final Set<WidgetState>? previewStates;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    final style = adaPrimaryButtonStyle(c);
    Color fill(Set<WidgetState> states) =>
        style.backgroundColor!.resolve(states)!;
    Color ink(Set<WidgetState> states) =>
        style.foregroundColor!.resolve(states)!;
    const corner = Radius.circular(AdaRadius.card);
    final enabled = onConnect != null;
    const menuWidth = 40.0;
    const beside = menuWidth + 1;
    final state = previewStates ??
        (enabled ? const <WidgetState>{} : const {WidgetState.disabled});
    // "Bağlan" is painted last, so its focus ring lies over the menu part.
    return SizedBox(
      height: 54,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          child: Row(children: [
            Container(
              width: 1,
              color:
                  Color.alphaBlend(Colors.white.withOpacity(0.28), fill(state)),
            ),
            Builder(
              builder: (anchor) => AdaPressable(
                onTap: enabled
                    ? () {
                        final box = anchor.findRenderObject() as RenderBox;
                        onMore(box.localToGlobal(
                            box.size.bottomRight(const Offset(0, 6))));
                      }
                    : null,
                radius: AdaRadius.small,
                ringGap: -6,
                ringColor: Colors.white,
                tooltip: s.otherConnections,
                previewStates: previewStates
                    ?.where((e) => e != WidgetState.focused)
                    .toSet(),
                builder: (context, states) => AnimatedContainer(
                  duration: kAdaFast,
                  width: menuWidth,
                  height: 54,
                  decoration: BoxDecoration(
                    color: fill(states),
                    borderRadius: const BorderRadius.horizontal(right: corner),
                  ),
                  child: AnimatedRotation(
                    duration: kAdaFast,
                    turns: menuOpen ? 0.5 : 0,
                    child: Icon(Icons.keyboard_arrow_down_rounded,
                        size: 22, color: ink(states)),
                  ),
                ),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(right: beside),
          child: AdaPressable(
            onTap: onConnect,
            radius: AdaRadius.card,
            ringExtendRight: beside,
            previewStates: previewStates,
            builder: (context, states) => AnimatedContainer(
              duration: kAdaFast,
              height: 54,
              constraints: const BoxConstraints(minWidth: 132 - beside),
              padding: const EdgeInsets.only(left: 20, right: 14),
              decoration: BoxDecoration(
                color: fill(states),
                borderRadius: const BorderRadius.horizontal(left: corner),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(s.connect, style: adaText(16, 800, ink(states))),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded,
                      size: 19, color: ink(states)),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

TextStyle adaNumberTextStyle(AdaColors c) =>
    adaText(22, 700, c.text, tabular: true);

/// The number field with its halo and clear button. Everything about the number
/// itself (formatter, suggestions, submit) comes from outside.
class AdaNumberField extends StatefulWidget {
  const AdaNumberField({
    Key? key,
    required this.controller,
    required this.focusNode,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.enabled = true,
    this.previewFocused = false,
  }) : super(key: key);

  final TextEditingController controller;
  final FocusNode focusNode;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// After the field was emptied; [onChanged] is called with '' as well.
  final VoidCallback? onClear;
  final bool enabled;
  final bool previewFocused;

  @override
  State<AdaNumberField> createState() => _AdaNumberFieldState();
}

class _AdaNumberFieldState extends State<AdaNumberField> {
  bool _hover = false;

  void _clear() {
    widget.controller.clear();
    widget.onChanged?.call('');
    widget.onClear?.call();
    widget.focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.focusNode]),
      builder: (context, _) {
        final focused = widget.previewFocused || widget.focusNode.hasFocus;
        final filled = widget.controller.text.isNotEmpty;
        return MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: AnimatedContainer(
            duration: kAdaFast,
            height: 54,
            decoration: BoxDecoration(
              color: c.field,
              borderRadius: BorderRadius.circular(AdaRadius.card),
              border: Border.all(
                width: 1.5,
                color: focused
                    ? AdaBrand.turkuaz
                    : _hover && widget.enabled
                        ? c.line
                        : c.line.withOpacity(0),
              ),
              boxShadow: [
                BoxShadow(
                  color: AdaBrand.turkuaz.withOpacity(focused ? 0.18 : 0),
                  spreadRadius: focused ? 4 : 0,
                ),
              ],
            ),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  enabled: widget.enabled,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  maxLines: 1,
                  inputFormatters: widget.inputFormatters,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  cursorColor: c.primary,
                  style: adaNumberTextStyle(c)
                      .copyWith(color: widget.enabled ? c.text : c.text3),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.only(left: 16, right: 6),
                    hintText: s.number,
                    hintStyle: adaText(22, 600, c.text3),
                  ),
                ),
              ),
              if (filled && widget.enabled)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: AdaIconButton(
                    icon: Icons.close_rounded,
                    tooltip: s.clear,
                    onTap: _clear,
                    size: 30,
                    hoverColor: c.line,
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}
