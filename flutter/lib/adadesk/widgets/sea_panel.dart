import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../strings.dart';
import '../theme.dart';
import 'buttons.dart';
import 'pressable.dart';

const double kAdaSeaPanelMinHeight = 226;

enum AdaStatus {
  ready,
  connecting,
  offline,
  serviceStopped,

  /// Another copy, the installed one, holds the connection and does not tell
  /// this window about it.
  installedRuns,
}

Color _white(double opacity) => Colors.white.withOpacity(opacity);
Color _glass(double opacity) => AdaBrand.seaGlass.withOpacity(opacity);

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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AdaRadius.large),
        child: _SeaLayout(
          island: SvgPicture.asset(
            'assets/adadesk/ada.svg',
            colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
            excludeFromSemantics: true,
          ),
          status: _StatusPill(
              status: widget.status, onStart: widget.onStartService),
          top: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 24,
                child: Row(children: [
                  Expanded(
                    child: Text(s.thisComputer,
                        style: adaText(13, 700, _white(0.90))),
                  ),
                  if (widget.menu != null) widget.menu!,
                ]),
              ),
              const SizedBox(height: 4),
              AdaPressable(
                onTap: copyNumber,
                radius: 6,
                ringColor: Colors.white,
                semanticLabel: hasNumber ? '${s.thisComputer}: $number' : null,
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
                              ? adaText(13, 500, _white(0.90))
                              : adaText(13, 700, Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                    child: _SeaButton(
                        label: s.copy, onTap: copyNumber, filled: true)),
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
            ],
          ),
        ),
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
            color: _glass(states.contains(WidgetState.hovered) ? 0.38 : 0),
            borderRadius: BorderRadius.circular(AdaRadius.tooltip),
          ),
          child: Icon(icon, size: 18, color: _white(0.90)),
        ),
      );
}

/// Label, password and its actions, for the password slot of [AdaSeaPanel].
class AdaPasswordRow extends StatelessWidget {
  const AdaPasswordRow({
    Key? key,
    required this.password,
    this.onCopy,
    this.onRefresh,
    this.onEdit,
  }) : super(key: key);

  final String password;

  /// Called by a click on the password.
  final VoidCallback? onCopy;
  final VoidCallback? onRefresh;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final s = AdaStrings.current;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.oneTimePassword, style: adaText(12.5, 600, _white(0.90))),
        const SizedBox(height: 2),
        Row(children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: AdaPressable(
                onTap: onCopy,
                radius: 6,
                ringColor: Colors.white,
                tooltip: onCopy == null ? null : s.copy,
                builder: (context, states) => Text(
                  password,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adaText(20, 700, Colors.white, tabular: true),
                ),
              ),
            ),
          ),
          if (onRefresh != null)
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
  const _SeaButton(
      {required this.label, required this.onTap, this.filled = false});

  final String label;
  final VoidCallback? onTap;

  /// White with sea coloured text; otherwise dark glass with white text.
  final bool filled;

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
            color: filled
                ? states.contains(WidgetState.disabled)
                    ? _white(0.55)
                    : states.contains(WidgetState.hovered)
                        ? AdaBrand.buz
                        : Colors.white
                : _glass(states.contains(WidgetState.hovered) ? 0.50 : 0.38),
            borderRadius: BorderRadius.circular(AdaRadius.small),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: adaText(
                12.5,
                700,
                filled
                    ? AdaBrand.denizHover
                    : _white(states.contains(WidgetState.disabled) ? 0.5 : 1)),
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
      AdaStatus.installedRuns => (
          s.statusInstalledRuns,
          AdaBrand.statusConnecting
        ),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _glass(0.38),
            borderRadius: BorderRadius.circular(AdaRadius.pill),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: adaText(12, 700, Colors.white)),
            ),
          ]),
        ),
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

enum _SeaSlot { island, top, status }

/// [top] at the top and [status] at the bottom, whatever the height is. The
/// island never goes under either of them: with enough height it stands in the
/// gap between the two, otherwise in the corner beside the status.
class _SeaLayout
    extends SlottedMultiChildRenderObjectWidget<_SeaSlot, RenderBox> {
  const _SeaLayout(
      {required this.island, required this.top, required this.status});

  final Widget island;
  final Widget top;
  final Widget status;

  @override
  Iterable<_SeaSlot> get slots => _SeaSlot.values;

  @override
  Widget childForSlot(_SeaSlot slot) => switch (slot) {
        _SeaSlot.island => island,
        _SeaSlot.top => top,
        _SeaSlot.status => status,
      };

  @override
  _RenderSeaLayout createRenderObject(BuildContext context) =>
      _RenderSeaLayout();
}

class _RenderSeaLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_SeaSlot, RenderBox> {
  static const _edge = AdaSpace.card;
  static const _ratio = 112.72 / 75.72;

  /// Air between the island and what stands around it.
  static const _air = 10.0;

  /// How far the island goes past the corner, where it is cut off.
  static const _past = 36.0;

  double _islandOpacity = 0;

  void _place(RenderBox child, Offset offset) =>
      (child.parentData! as BoxParentData).offset = offset;

  @override
  void performLayout() {
    final island = childForSlot(_SeaSlot.island)!;
    final top = childForSlot(_SeaSlot.top)!;
    final status = childForSlot(_SeaSlot.status)!;
    final width = constraints.maxWidth;
    final inner = width - 2 * _edge;
    top.layout(BoxConstraints.tightFor(width: inner), parentUsesSize: true);
    status.layout(BoxConstraints(maxWidth: inner), parentUsesSize: true);
    final natural = _edge + top.size.height + 16 + status.size.height + _edge;
    size = constraints
        .constrain(Size(width, math.max(kAdaSeaPanelMinHeight, natural)));
    final statusTop = size.height - _edge - status.size.height;
    _place(top, const Offset(_edge, _edge));
    _place(status, Offset(_edge, statusTop));

    final gapTop = _edge + top.size.height + _air;
    final gapHeight = statusTop - _air - gapTop;
    final centred = math.min(math.min(width * 0.92, 300.0), gapHeight * _ratio);
    if (size.height >= 300 && centred >= 140) {
      final box = Size(centred, centred / _ratio);
      island.layout(BoxConstraints.tight(box));
      _place(
          island,
          Offset(
              (width - box.width) / 2, gapTop + (gapHeight - box.height) / 2));
      _islandOpacity = 0.12;
      return;
    }
    final right = width + _past;
    final bottom = size.height + _past;
    final corner = math.max(
        0.0,
        math.min(math.min(250.0, right - (_edge + status.size.width + _air)),
            (bottom - gapTop) * _ratio));
    final box = Size(corner, corner / _ratio);
    island.layout(BoxConstraints.tight(box));
    _place(island, Offset(right - box.width, bottom - box.height));
    // A scrap of it would only look like a stain.
    _islandOpacity = corner < 90 ? 0 : 0.10;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    void draw(PaintingContext context, Offset offset, _SeaSlot slot) {
      final child = childForSlot(slot)!;
      context.paintChild(
          child, offset + (child.parentData! as BoxParentData).offset);
    }

    if (_islandOpacity > 0) {
      context.pushOpacity(offset, (_islandOpacity * 255).round(),
          (context, offset) => draw(context, offset, _SeaSlot.island));
    }
    draw(context, offset, _SeaSlot.top);
    draw(context, offset, _SeaSlot.status);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final slot in const [_SeaSlot.status, _SeaSlot.top]) {
      final child = childForSlot(slot)!;
      final hit = result.addWithPaintOffset(
        offset: (child.parentData! as BoxParentData).offset,
        position: position,
        hitTest: (result, position) =>
            child.hitTest(result, position: position),
      );
      if (hit) return true;
    }
    return false;
  }
}
