// Joins the Adadesk widgets to RustDesk's own state: connection status, the
// organisation switch, the feed, the language and the window size.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';
import 'package:window_size/window_size.dart' as window_size;

import '../common.dart';
import '../common.dart' as common;
import '../consts.dart';
import '../models/platform_model.dart';
import '../models/state_model.dart';
import 'feed_client.dart';
import 'strings.dart';
import 'vitrin_model.dart';
import 'widgets/sea_panel.dart';

const String kAdaVitrinOption = 'kktc-kutu';
const String kAdaLastVitrinOption = 'kktc-kutu-son';
const String _kVitrinTabOption = 'vitrin-sekme';
const String _kVitrinChoiceOption = 'vitrin-sec-';
const String _kVitrinClosedOption = 'vitrin-kapali';
const String kAdaPinTipClosedOption = 'gorev-cubugu-ipucu-kapali';

// ---- Connection status

/// How long "not ready" has to last before the panel says "no connection". The
/// core also reports it at the start and while it is connecting anew.
const Duration kAdaOfflineAfter = Duration(seconds: 10);

/// Reads the connection status for the sea panel, as OnlineStatusWidget of
/// connection_page.dart does, and keeps [stateGlobal] up to date: the settings
/// page also reads it from there.
///
/// In the core, 1 is an answer from the server, 0 is waiting for the first one
/// or a few missed, -1 is many missed in a row or no local service to ask.
class AdaStatusWatcher {
  /// [clock] only has to go forward; tests give their own.
  AdaStatusWatcher({Duration Function()? clock})
      : _clock = clock ?? (() => _running.elapsed);

  static final _running = Stopwatch()..start();

  final Duration Function() _clock;
  Timer? _timer;
  bool _busy = false;

  /// False until the first answer; until then the panel says "connecting".
  final _known = false.obs;

  /// Start of the present "not ready", and whether it has lasted.
  Duration? _notReadySince;
  final _lasting = false.obs;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _read());
    unawaited(_read());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// To be read inside an Obx.
  AdaStatus status({required bool serviceStopped}) => adaStatusOf(
      serviceStopped: serviceStopped,
      known: _known.value,
      lasting: _lasting.value,
      status: stateGlobal.svcStatus.value);

  Future<void> _read() async {
    if (_busy) return;
    _busy = true;
    try {
      final status =
          jsonDecode(await bind.mainGetConnectStatus()) as Map<String, dynamic>;
      stateGlobal.svcStatus.value = switch (status['status_num']) {
        0 => SvcStatus.connecting,
        1 => SvcStatus.ready,
        _ => SvcStatus.notReady,
      };
      if (stateGlobal.svcStatus.value == SvcStatus.notReady) {
        final since = _notReadySince ??= _clock();
        _lasting.value = _clock() - since >= kAdaOfflineAfter;
      } else {
        _notReadySince = null;
        _lasting.value = false;
      }
      final count = status['video_conn_count'];
      if (count is int) stateGlobal.videoConnCount.value = count;
      _known.value = true;
    } catch (e) {
      debugPrint('Failed to read the connection status: $e');
    } finally {
      _busy = false;
    }
  }
}

/// [lasting] is whether "not ready" has gone on for [kAdaOfflineAfter].
AdaStatus adaStatusOf(
    {required bool serviceStopped,
    required bool known,
    required bool lasting,
    required SvcStatus status}) {
  if (serviceStopped) return AdaStatus.serviceStopped;
  if (!known) return AdaStatus.connecting;
  return switch (status) {
    SvcStatus.ready => AdaStatus.ready,
    SvcStatus.connecting => AdaStatus.connecting,
    SvcStatus.notReady => lasting ? AdaStatus.offline : AdaStatus.connecting,
  };
}

// ---- Organisation switch

/// The `kktc-kutu` option: `N` takes away the whole vitrin.
///
/// The option lives in the service and reaches this process a moment after the
/// start. Until then only the last known value counts, and nothing may be
/// requested, so that a computer with the switch off never shows or asks
/// anything.
class AdaVitrinSwitch extends ChangeNotifier {
  AdaVitrinSwitch({
    required this.readOption,
    required this.isSynced,
    required this.readLast,
    required this.writeLast,
  }) : _enabled = readOption() != 'N' && readLast() == 'Y';

  /// Polls without an answer from the service (it may be off) before the
  /// option as this process has it is taken for the truth.
  static const _patience = 5;

  final String Function() readOption;
  final Future<bool> Function() isSynced;
  final String Function() readLast;
  final void Function(String value) writeLast;

  bool _enabled;
  bool _known = false;
  bool _synced = false;
  int _polls = 0;

  /// Whether the places of the vitrin are built.
  bool get enabled => _enabled;

  /// Whether the feed and the counter may be asked.
  bool get mayRequest => _known && _enabled;

  /// The option may change while the app runs: to be called every second.
  Future<void> poll() async {
    if (!_synced) {
      try {
        _synced = await isSynced();
      } catch (_) {}
      if (!_synced && ++_polls < _patience) return;
    }
    final last = readLast();
    // Without the service, a switch that was off last time stays off.
    final enabled = readOption() != 'N' && (_synced || last != 'N');
    if (_synced && last != (enabled ? 'Y' : 'N')) {
      writeLast(enabled ? 'Y' : 'N');
    }
    if (_known && enabled == _enabled) return;
    _known = true;
    _enabled = enabled;
    notifyListeners();
  }
}

/// Switch, feed, and what the user has chosen or closed in the vitrin of the
/// main window.
class AdaVitrinState extends ChangeNotifier {
  AdaVitrinState(
      {AdaVitrinSwitch? vitrinSwitch,
      AdaFeedController Function(bool Function())? newFeed,
      bool? isWindows,
      String? executable})
      : _isWindows = isWindows ?? common.isWindows,
        _executable = executable ?? Platform.resolvedExecutable,
        _switch = vitrinSwitch ??
            AdaVitrinSwitch(
              readOption: () => bind.mainGetOptionSync(key: kAdaVitrinOption),
              isSynced: bind.optionSynced,
              readLast: () =>
                  bind.mainGetLocalOption(key: kAdaLastVitrinOption),
              writeLast: (value) => bind.mainSetLocalOption(
                  key: kAdaLastVitrinOption, value: value),
            ) {
    feedController = (newFeed ??
        (e) => AdaFeedController(
            isEnabled: e,
            isInSight: adaMainWindowInSight))(() => _switch.mayRequest);
    _switch.addListener(_switchChanged);
    feedController.addListener(notifyListeners);
  }

  static AdaVitrinState? _instance;

  /// The one of this process. Every window but the main one is an isolate or a
  /// process of its own and does not see it.
  static AdaVitrinState get instance => _instance ??= AdaVitrinState();
  @visibleForTesting
  static set instance(AdaVitrinState value) => _instance = value;

  final AdaVitrinSwitch _switch;
  final bool _isWindows;

  /// Path of the running program.
  final String _executable;
  late final AdaFeedController feedController;
  bool _opened = false;

  /// Local options as read or written last.
  final _local = <String, String>{};

  bool get enabled => _switch.enabled;

  Future<void> poll() => _switch.poll();

  void _switchChanged() {
    if (_opened) {
      feedController.enabledChanged();
    } else {
      _opened = true;
      feedController.start();
      unawaited(feedController.count(AdaEvent.opened));
    }
    notifyListeners();
  }

  /// Null while the switch is off or the server shows nothing.
  Vitrin? get vitrin => enabled ? feedController.feed.vitrin : null;

  String _read(String key) => _local[key] ??= bind.mainGetLocalOption(key: key);

  void _write(String key, String value) {
    _local[key] = value;
    bind.mainSetLocalOption(key: key, value: value);
    notifyListeners();
  }

  /// The hint about the taskbar: in the window of the installed copy until it
  /// is closed. The organisation switch of the vitrin has no say in it.
  bool get showsPinTip =>
      _isWindows &&
      bind.mainGetBuildinOption(key: kOptionHideHelpCards) != 'Y' &&
      _read(kAdaPinTipClosedOption) != 'Y' &&
      _isInstalledCopy() &&
      !bind.mainIsInstalledLowerVersion();

  /// Not so for a downloaded file run without installing, also on a computer
  /// that has Adadesk: pinned, its window would leave an icon of the copy in
  /// the folder it unpacked to.
  bool _isInstalledCopy() {
    if (!bind.mainIsInstalled()) return false;
    final folder = bind.installInstallPath().toLowerCase();
    return _executable.toLowerCase().startsWith('$folder\\');
  }

  /// Started without installing, while the service of the installed copy runs:
  /// it answers only its own program, so this window hears nothing from it.
  bool get isBesideInstalledCopy =>
      _isWindows &&
      !_switch._synced &&
      bind.mainIsInstalled() &&
      !_isInstalledCopy();

  void closePinTip() => _write(kAdaPinTipClosedOption, 'Y');

  /// Name of the chosen tab, empty before the first choice.
  String get tab => _read(_kVitrinTabOption);
  set tab(String value) => _write(_kVitrinTabOption, value);

  /// Id of the option chosen in a [VitrinChoiceBox], empty before the first
  /// choice.
  String choiceOf(String box) => _read('$_kVitrinChoiceOption$box');
  void choose(String box, String option) =>
      _write('$_kVitrinChoiceOption$box', option);

  List<String> get _closed => _read(_kVitrinClosedOption)
      .split(',')
      .where((id) => id.isNotEmpty)
      .toList();

  /// Null once the user has closed it.
  VitrinNotice? get notice {
    final notice = vitrin?.notice;
    return notice == null || _closed.contains(notice.id) ? null : notice;
  }

  void closeNotice(String id) {
    final closed = [..._closed.where((e) => e != id), id];
    _write(_kVitrinClosedOption,
        closed.skip(math.max(0, closed.length - 50)).join(','));
  }
}

// ---- Language

/// Called with every rebuild of a window's root, which is what a change of the
/// language in the settings causes.
void updateAdaLanguage() {
  var language = '';
  try {
    language = bind.mainGetLocalOption(key: kCommConfKeyLang);
  } catch (_) {}
  if (language.isEmpty || language == 'default') {
    language = PlatformDispatcher.instance.locale.languageCode;
  }
  AdaStrings.current = AdaStrings.forLanguage(language);
  AdaStrings.languageCode = AdaStrings.languageCodeOf(language);
}

/// Flutter's own texts (cut, copy, paste) follow the language of the system.
/// Under this they are Turkish whenever the app is.
class AdaLocale extends StatelessWidget {
  const AdaLocale({Key? key, required this.child}) : super(key: key);

  final Widget child;

  @override
  Widget build(BuildContext context) => Localizations.override(
        context: context,
        locale: AdaStrings.current.isTurkish ? const Locale('tr') : null,
        child: child,
      );
}

// ---- Window

const Size kAdaMainWindowSize = Size(1180, 740);
const Size kAdaMainWindowMinSize = Size(800, 560);

/// First and smallest size of the main window; on a small screen no larger
/// than [workArea], which is in logical pixels.
({Size size, Size minimum}) adaMainWindowSizes(Size? workArea) {
  Size fit(Size size) => workArea == null || workArea.isEmpty
      ? size
      : Size(math.min(size.width, workArea.width),
          math.min(size.height, workArea.height));
  return (size: fit(kAdaMainWindowSize), minimum: fit(kAdaMainWindowMinSize));
}

/// Whether the main window is open and not minimised. Asked, not remembered from
/// events: on Windows a second start of the app shows the window from outside.
Future<bool> adaMainWindowInSight() async =>
    await windowManager.isVisible() && !await windowManager.isMinimized();

Future<Size?> adaWorkArea() async {
  try {
    final screen = await window_size.getCurrentScreen();
    if (screen == null) return null;
    // Only Windows reports physical pixels.
    final scale =
        isWindows && screen.scaleFactor > 0 ? screen.scaleFactor : 1.0;
    return screen.visibleFrame.size / scale;
  } catch (e) {
    debugPrint('Failed to read the screen: $e');
    return null;
  }
}
