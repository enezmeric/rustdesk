// Joins the Adadesk widgets to RustDesk's own state: connection status, the
// organisation switch, the feed, the language and the window size.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:window_size/window_size.dart' as window_size;

import '../common.dart';
import '../consts.dart';
import '../models/platform_model.dart';
import '../models/state_model.dart';
import 'feed_client.dart';
import 'strings.dart';
import 'widgets/kktc_areas.dart';
import 'widgets/sea_panel.dart';

const String kAdaKktcOption = 'kktc-kutu';
const String kAdaLastKktcOption = 'kktc-kutu-son';
const String _kKktcTabOption = 'kktc-sekme';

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

/// The `kktc-kutu` option: `N` takes away everything of KKTC.co.
///
/// The option lives in the service and reaches this process a moment after the
/// start. Until then only the last known value counts, and nothing may be
/// requested, so that a computer with the switch off never shows or asks
/// anything.
class AdaKktcSwitch extends ChangeNotifier {
  AdaKktcSwitch({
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

  /// Whether the KKTC.co areas are built.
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

/// Switch, feed and the chosen tab of the KKTC.co panel in the main window.
class AdaKktc extends ChangeNotifier {
  AdaKktc(
      {AdaKktcSwitch? kktcSwitch,
      AdaFeedController Function(bool Function())? newFeed})
      : _switch = kktcSwitch ??
            AdaKktcSwitch(
              readOption: () => bind.mainGetOptionSync(key: kAdaKktcOption),
              isSynced: bind.optionSynced,
              readLast: () => bind.mainGetLocalOption(key: kAdaLastKktcOption),
              writeLast: (value) => bind.mainSetLocalOption(
                  key: kAdaLastKktcOption, value: value),
            ) {
    feedController = (newFeed ??
        (e) => AdaFeedController(isEnabled: e))(() => _switch.mayRequest);
    _switch.addListener(_switchChanged);
    feedController.addListener(notifyListeners);
  }

  static AdaKktc? _instance;

  /// The one of this process. Every window but the main one is an isolate or a
  /// process of its own and does not see it.
  static AdaKktc get instance => _instance ??= AdaKktc();
  @visibleForTesting
  static set instance(AdaKktc value) => _instance = value;

  final AdaKktcSwitch _switch;
  late final AdaFeedController feedController;
  bool _opened = false;
  KktcTab? _tab;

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

  KktcTab get tab =>
      _tab ??= bind.mainGetLocalOption(key: _kKktcTabOption) == KktcTab.ads.name
          ? KktcTab.ads
          : KktcTab.news;

  set tab(KktcTab value) {
    _tab = value;
    bind.mainSetLocalOption(key: _kKktcTabOption, value: value.name);
    notifyListeners();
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
