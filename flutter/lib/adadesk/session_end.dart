// The card shown when a remote session has ended, on both sides. The widget is
// widgets/session_end.dart; here is when it appears.
//
// The connecting side has its sessions in windows of their own, each with its
// own isolate. They tell the main window when a session starts and ends, and
// the main window, which has the vitrin, shows the card. On the other side the
// connection manager is a process of its own: it gets the feed itself.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:window_manager/window_manager.dart';

import '../common.dart';
import '../consts.dart';
import '../main.dart';
import '../models/platform_model.dart';
import '../models/server_model.dart';
import '../models/state_model.dart';
import '../utils/multi_window_manager.dart';
import 'app_state.dart';
import 'feed_client.dart';
import 'vitrin_images.dart';
import 'vitrin_model.dart';

const String _kStarted = 'adadesk_session_started';
const String _kEnded = 'adadesk_session_ended';
const String _kSwitched = 'adadesk_session_switched';

/// How long the card of the session end, on both sides, and the tab of an ended
/// connection stay when nobody closes them.
const Duration kAdaEndedTabStays = Duration(seconds: 5);

// ---- In a session window

/// The other side has answered; also called again after a reconnection and
/// when the session has moved to another window.
void adaSessionStarted(Object sessionId) => _tellMain(_kStarted, sessionId);

void adaSessionEnded(Object sessionId) => _tellMain(_kEnded, sessionId);

/// The two sides change places, so the session is not over when it closes.
void adaSessionSwitched(Object sessionId) => _tellMain(_kSwitched, sessionId);

Future<void> _tellMain(String method, Object sessionId) async {
  if (!isDesktop || kWindowId == null) return;
  try {
    await rustDeskWinManager.call(WindowType.Main, method, '$sessionId');
  } catch (e) {
    debugPrint('Failed to tell the main window: $e');
  }
}

// ---- In the main window

class AdaMainSessionEnd extends ChangeNotifier {
  AdaMainSessionEnd({
    Set<int> Function()? sessionWindows,
    Future<bool> Function()? canShow,
  })  : _sessionWindows = sessionWindows ?? _activeSessionWindows,
        _canShow = canShow ?? _mainWindowInSight;

  final Set<int> Function() _sessionWindows;
  final Future<bool> Function() _canShow;

  final _starts = <String, DateTime>{};
  ({int window, Duration duration})? _ended;
  Duration? _duration;
  Timer? _timer;
  bool _disposed = false;

  /// Null while there is no card.
  Duration? get duration => _duration;

  /// Whether the call was one of a session window to this class.
  bool handleCall(String method, dynamic arguments, int fromWindowId) {
    switch (method) {
      case _kStarted:
        _starts.putIfAbsent('$arguments', DateTime.now);
        close();
        return true;
      case _kSwitched:
        _starts.remove('$arguments');
        return true;
      case _kEnded:
        final start = _starts.remove('$arguments');
        // One that was never connected has not ended either.
        if (start != null) {
          _ended = (window: fromWindowId, duration: _since(start));
          unawaited(_check(fromWindowId));
        }
        return true;
    }
    return false;
  }

  /// To be called when a session window has gone out of sight. This may come
  /// before or after the end of its last session.
  void windowHidden(int windowId) => unawaited(_check(windowId));

  Future<void> _check(int windowId) async {
    final ended = _ended;
    if (ended == null || ended.window != windowId) return;
    final windows = _sessionWindows();
    if (windows.contains(windowId)) return;
    _ended = null;
    if (windows.isNotEmpty || !await _canShow()) return;
    if (_disposed || _sessionWindows().isNotEmpty) return;
    final shown = _duration;
    if (shown != null && shown >= ended.duration) return;
    _duration = ended.duration;
    _timer?.cancel();
    _timer = Timer(kAdaEndedTabStays, close);
    if (shown == null) {
      unawaited(
          AdaVitrinState.instance.feedController.count(AdaEvent.sessionEnd));
    }
    notifyListeners();
  }

  void close() {
    _timer?.cancel();
    if (_duration == null) return;
    _duration = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

Set<int> _activeSessionWindows() =>
    rustDeskWinManager.getActiveWindows().difference({kMainWindowId});

/// No card where nobody would see it: the main window is not opened for it.
Future<bool> _mainWindowInSight() async {
  return AdaVitrinState.instance.enabled &&
      stateGlobal.videoConnCount.value == 0 &&
      isInHomePage() &&
      await adaMainWindowInSight();
}

// ---- In the connection manager

class AdaCmSessionEnd extends ChangeNotifier {
  AdaCmSessionEnd({
    AdaFeedController Function(bool Function())? newFeed,
    this.pollInterval = const Duration(seconds: 1),
  }) {
    _feedController = (newFeed ??
            (e) => AdaFeedController(isEnabled: e, sessionEndOnly: true))(
        () => _switch.mayRequest);
    // A picture may arrive while the card is already there.
    _feedController.addListener(() {
      if (_duration != null) notifyListeners();
    });
  }

  static AdaCmSessionEnd? _instance;
  static AdaCmSessionEnd get instance => _instance ??= AdaCmSessionEnd();
  @visibleForTesting
  static set instance(AdaCmSessionEnd value) => _instance = value;

  final Duration pollInterval;

  // This process must not write the local options: it would write its own, old
  // copy of the whole file over what the main window has saved.
  final _switch = AdaVitrinSwitch(
    readOption: () => bind.mainGetOptionSync(key: kAdaVitrinOption),
    isSynced: bind.optionSynced,
    readLast: () => bind.mainGetLocalOption(key: kAdaLastVitrinOption),
    writeLast: (_) {},
  );
  late final AdaFeedController _feedController;

  /// Accepted connections that are still open, with their start.
  final _open = <int, DateTime>{};
  Duration? _duration;
  Timer? _timer;
  bool _loading = false;
  bool _stopped = false;

  /// Null while there is no card.
  Duration? get duration => _duration;
  Vitrin? get vitrin => _feedController.feed.vitrin;
  VitrinImages get images => _feedController.images;

  /// To be called whenever [clients] may have changed. True while the card
  /// needs the window, which then must be neither hidden nor closed.
  bool update(List<Client> clients) {
    if (_stopped) return false;
    if (clients.isEmpty) {
      if (_open.isNotEmpty) _show();
      return _duration != null;
    }
    _hide();
    final open = clients.where((c) =>
        c.authorized &&
        !c.disconnected &&
        // Only the sides change, or changed: the other direction goes on.
        !c.fromSwitch);
    _open.removeWhere((id, _) => !open.any((c) => c.id == id));
    for (final client in open) {
      _open.putIfAbsent(client.id, () {
        unawaited(_load());
        return DateTime.now();
      });
    }
    return false;
  }

  /// When a connection is accepted, but no sooner than the feed allows; silent
  /// when it fails.
  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      // The switch is known a moment after the start of the process.
      for (var i = 0; i < 6 && !_stopped; i++) {
        await _switch.poll();
        if (_switch.mayRequest) {
          await _feedController.refreshIfDue();
          return;
        }
        await Future<void>.delayed(pollInterval);
      }
    } finally {
      _loading = false;
    }
  }

  void _show() {
    final duration = _open.values.map(_since).reduce((a, b) => a > b ? a : b);
    _open.clear();
    final model = gFFI.serverModel;
    // The switch may have been turned off during the session.
    if (!_switch.mayRequest || _switch.readOption() == 'N' || model.hideCm) {
      return;
    }
    _duration = duration;
    _timer = Timer(kAdaEndedTabStays, windowManager.close);
    unawaited(windowOnTop(null));
    unawaited(_feedController.count(AdaEvent.sessionEnd));
    notifyListeners();
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    if (_duration == null) return;
    _duration = null;
    notifyListeners();
  }

  /// The window is closing.
  void stop() {
    _stopped = true;
    _timer?.cancel();
  }
}

Duration _since(DateTime start) {
  final passed = DateTime.now().difference(start);
  return passed.isNegative ? Duration.zero : passed;
}
