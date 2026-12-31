import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';
import 'pressable.dart';

enum AdaStatus { ready, connecting, offline, serviceStopped }

Color _white(double opacity) => Colors.white.withOpacity(opacity);

/// "Bu bilgisayar": the number, what to do with it, and the status.
class AdaSeaPanel extends StatefulWidget {
  const AdaSeaPanel({
    Key? key,
    required this.number,
    required this.status,
    this.menu,
    this.password,
    this.onStartService,
    this.onCopy,
  }) : super(key: key);

  /// In groups of three, as `formatID` gives it. Empty until it is known.
  final String number;
  final AdaStatus status;

  /// Slot at the right of the label: the existing three-dot menu. See
  /// [AdaSeaIconButton].
  final Widget? menu;

  /// Slot for [AdaPasswordRow]; null while access by password is off.
  final Widget? password;
  final VoidCallback? onStartService;

  /// Puts text on the clipboard; the system clipboard when null.
  final Future<void> Function(String text)? onCopy;

  @override
  State<AdaSeaPanel> createState() => _AdaSeaPanelState();
}

class _AdaSeaPanelState extends State<AdaSeaPanel> {
  String? _notice;
  Timer? _timer;

  Future<void> _copy(String text, String notice) async {
    final copy = widget.onCopy;
    if (copy != null) {
      await copy(text);
    } else {
      await Clipboard.setData(ClipboardData(text: text));
    }
    if (!mounted) return;
    setState(() => _notice = notice);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AdaStrings.current;
    final number = widget.number;
    final hasNumber = number.isNotEmpty;
    final copyNumber = hasNumber
        ? () => _copy(number.replaceAll(RegExp(r'\s'), ''), s.copied)
        : null;
    final notice = _notice;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AdaBrand.seaGradient,
        borderRadius: BorderRadius.circular(AdaRadius.large),
        boxShadow: AdaColors.of(context).cardShadow,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AdaRadius.large),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    right: -36,
                    bottom: -36,
                    child: SvgPicture.asset(
                      'assets/adadesk/ada.svg',
                      width: 250,
                      colorFilter:
                          ColorFilter.mode(_white(0.10), BlendMode.srcIn),
                      excludeFromSemantics: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AdaSpace.card),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 24,
                  child: Row(children: [
                    Expanded(
                      child: Text(s.thisComputer,
                          style: adaText(13, 700, _white(0.72))),
                    ),
                    if (widget.menu != null) widget.menu!,
                  ]),
                ),
                const SizedBox(height: 4),
                AdaPressable(
                  onTap: copyNumber,
                  radius: 6,
                  ringColor: Colors.white,
                  semanticLabel:
                      hasNumber ? '${s.thisComputer}: $number' : null,
                  builder: (context, states) => SizedBox(
                    height: 46,
                    // Fixed-width digits have air at the left; without it the
                    // number starts where the lines around it start.
                    child: Transform.translate(
                      offset: const Offset(-3, 0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(hasNumber ? number : '–',
                            style: adaText(36, 800, Colors.white,
                                height: 1.2, tabular: true)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                // The notice takes the place of the hint, so nothing moves.
                AnimatedSwitcher(
                  duration: kAdaFast,
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, if (current != null) current],
                  ),
                  child: Row(
                    key: ValueKey(notice),
                    children: [
                      if (notice != null) ...[
                        const Icon(Icons.check_circle_rounded,
                            size: 15, color: Colors.white),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Semantics(
                          liveRegion: notice != null,
                          child: Text(
                            notice ?? s.tellThisNumber,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: notice == null
                                ? adaText(13, 500, _white(0.72))
                                : adaText(13, 700, Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _SeaButton(label: s.copy, onTap: copyNumber)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SeaButton(
                      label: s.inviteText,
                      onTap: hasNumber
                          ? () => _copy(s.invitation(number), s.inviteCopied)
                          : null,
                    ),
                  ),
                ]),
                if (widget.password != null) ...[
                  const SizedBox(height: 14),
                  widget.password!,
                ],
                const SizedBox(height: 16),
                _StatusPill(
                    status: widget.status, onStart: widget.onStartService),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon button for the sea panel: the three-dot menu, refresh and edit.
class AdaSeaIconButton extends StatelessWidget {
  const AdaSeaIconButton(
      {Key? key, required this.icon, required this.tooltip, this.onTap})
      : super(key: key);

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AdaPressable(
        onTap: onTap,
        radius: AdaRadius.tooltip,
        ringColor: Colors.white,
        tooltip: tooltip,
        builder: (context, states) => AnimatedContainer(
          duration: kAdaFast,
          width: 28,
          height: 24,
          decoration: BoxDecoration(
            color: _white(states.contains(WidgetState.hovered) ? 0.18 : 0),
            borderRadius: BorderRadius.circular(AdaRadius.tooltip),
          ),
          child: Icon(icon, size: 18, color: _white(0.86)),
        ),
      );
}

/// Label, password and its actions, for the password slot of [AdaSeaPanel].
class AdaPasswordRow extends StatelessWidget {
  const AdaPasswordRow({
    Key? key,
    required this.password,
    this.onRefresh,
    this.onEdit,
    this.refreshButton,
  }) : super(key: key);

  final String password;
  final VoidCallback? onRefresh;
  final VoidCallback? onEdit;

  /// Instead of the plain refresh button, e.g. the app's rotating one.
  final Widget? refreshButton;

  @override
  Widget build(BuildContext context) {
    final s = AdaStrings.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.oneTimePassword, style: adaText(12.5, 600, _white(0.72))),
        const SizedBox(height: 2),
        Row(children: [
          Expanded(
            child: Text(
              password,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: adaText(20, 700, Colors.white, tabular: true),
            ),
          ),
          if (refreshButton != null)
            refreshButton!
          else if (onRefresh != null)
            AdaSeaIconButton(
                icon: Icons.refresh_rounded,
                tooltip: s.refreshPassword,
                onTap: onRefresh),
          if (onEdit != null) ...[
            const SizedBox(width: 4),
            AdaSeaIconButton(
                icon: Icons.edit_outlined,
                tooltip: s.editPassword,
                onTap: onEdit),
          ],
        ]),
      ],
    );
  }
}

class _SeaButton extends StatelessWidget {
  const _SeaButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AdaPressable(
        onTap: onTap,
        radius: AdaRadius.small,
        ringColor: Colors.white,
        builder: (context, states) => AnimatedContainer(
          duration: kAdaFast,
          height: 34,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: _white(states.contains(WidgetState.hovered) ? 0.24 : 0.16),
            borderRadius: BorderRadius.circular(AdaRadius.small),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: adaText(12.5, 700,
                _white(states.contains(WidgetState.disabled) ? 0.5 : 1)),
          ),
        ),
      );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, this.onStart});

  final AdaStatus status;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final s = AdaStrings.current;
    final (label, dot) = switch (status) {
      AdaStatus.ready => (s.statusReady, AdaBrand.statusReady),
      AdaStatus.connecting => (s.statusConnecting, AdaBrand.statusConnecting),
      AdaStatus.offline => (s.statusOffline, AdaBrand.statusOffline),
      AdaStatus.serviceStopped => (s.statusStopped, AdaBrand.statusOffline),
    };
    return Row(children: [
      Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _white(0.14),
          borderRadius: BorderRadius.circular(AdaRadius.pill),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(label, style: adaText(12, 700, Colors.white)),
        ]),
      ),
      if (status == AdaStatus.serviceStopped && onStart != null) ...[
        const SizedBox(width: 10),
        AdaTextLink(
          label: s.start,
          onTap: onStart,
          color: Colors.white,
          fontSize: 12.5,
          alwaysUnderlined: true,
        ),
      ],
    ]);
  }
}
