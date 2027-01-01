// The update of an installed Adadesk, as the main window sees it. The service
// does everything (src/adadesk/update.rs): it looks for the version itself and
// checks the signature itself. From here it is only told "now", and asked how
// far it is.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../common.dart';
import '../models/platform_model.dart';
import 'strings.dart';

/// Option of the service: "N" switches the automatic updates off.
const String kAdaAutoUpdateOption = 'kendiliginden-guncelle';

/// Key of `mainGetCommon` and `mainSetCommon`.
const String _kKey = 'adadesk-update';

/// The reason `SESSION` in update.rs.
const String kAdaUpdateSession = 'session';

/// The reason `CONNECTED` in update.rs.
const String kAdaUpdateConnected = 'connected';

/// The names are those of `Stage` in update.rs.
enum AdaUpdateStage {
  idle,
  checking,
  downloading,
  verifying,

  /// Downloaded; the service waits for a quiet moment, or with
  /// [kAdaUpdateConnected] for the end of a connection.
  waiting,
  installing,
  error,
}

class AdaUpdateStatus {
  const AdaUpdateStatus(this.stage, {this.percent, this.error = ''});

  final AdaUpdateStage stage;
  final int? percent;

  /// Why it did not work or what it waits for, see `AdaStrings.updateError`.
  final String error;

  /// Asked for while somebody was connected: it goes on by itself.
  bool get waitsForConnection =>
      stage == AdaUpdateStage.waiting && error == kAdaUpdateConnected;

  /// There is nothing to press.
  bool get isBusy => switch (stage) {
        AdaUpdateStage.waiting => waitsForConnection,
        AdaUpdateStage.checking ||
        AdaUpdateStage.downloading ||
        AdaUpdateStage.verifying ||
        AdaUpdateStage.installing =>
          true,
        _ => false,
      };

  /// The user has opened a session since pressing the button, which the update
  /// would close. It is ready, so the card offers it again.
  bool get asksAgain =>
      stage == AdaUpdateStage.error && error == kAdaUpdateSession;

  /// Null when the service has not given a status, so there is nobody who could
  /// install the update.
  static AdaUpdateStatus? parse(String text) {
    if (text.isEmpty) return null;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      final percent = json['percent'];
      return AdaUpdateStatus(
        AdaUpdateStage.values.byName(json['stage'] as String),
        percent: percent is int ? percent.clamp(0, 100) : null,
        error: json['error'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

class AdaUpdater extends ChangeNotifier {
  AdaUpdater({
    bool? isSupported,
    Future<String> Function()? read,
    Future<void> Function()? request,
    DateTime Function()? now,
  })  : _isSupported = isSupported ?? isWindows,
        _read = read ?? (() => bind.mainGetCommon(key: _kKey)),
        _request =
            request ?? (() => bind.mainSetCommon(key: _kKey, value: 'now')),
        _now = now ?? DateTime.now;

  static AdaUpdater? _instance;
  static AdaUpdater get instance => _instance ??= AdaUpdater();
  @visibleForTesting
  static set instance(AdaUpdater value) => _instance = value;

  /// Between two looks while nothing happens.
  static const pause = Duration(seconds: 5);

  /// The setup ends the service first and this window after it. So long the
  /// silence of the service is no reason to offer the download.
  static const installTime = Duration(minutes: 4);

  final bool _isSupported;
  final Future<String> Function() _read;
  final Future<void> Function() _request;
  final DateTime Function() _now;

  AdaUpdateStatus? _status;
  DateTime? _readAt;
  DateTime? _installingSince;
  bool _isReading = false;

  /// Null while Adadesk cannot update itself: not installed, or the service is
  /// not running.
  AdaUpdateStatus? get status => _status;

  /// To be called every second while the card is there.
  Future<void> poll() async {
    final last = _readAt;
    if (!_isSupported ||
        _isReading ||
        (last != null &&
            _status?.isBusy != true &&
            _now().difference(last) < pause)) {
      return;
    }
    await _readStatus();
  }

  Future<void> updateNow() async {
    if (_isReading || _status?.isBusy == true) return;
    _isReading = true;
    _set(const AdaUpdateStatus(AdaUpdateStage.checking));
    try {
      await _request();
    } catch (e) {
      debugPrint('Failed to ask for the update: $e');
    } finally {
      _isReading = false;
    }
    await _readStatus();
  }

  Future<void> _readStatus() async {
    _isReading = true;
    AdaUpdateStatus? status;
    try {
      status = AdaUpdateStatus.parse(await _read());
    } catch (e) {
      debugPrint('Failed to read the status of the update: $e');
    } finally {
      _isReading = false;
      _readAt = _now();
    }
    if (status?.stage == AdaUpdateStage.installing) {
      _installingSince ??= _now();
    } else {
      final since = _installingSince;
      if (status == null &&
          since != null &&
          _now().difference(since) < installTime) {
        return;
      }
      _installingSince = null;
    }
    _set(status);
  }

  void _set(AdaUpdateStatus? status) {
    final old = _status;
    _status = status;
    if (old?.stage != status?.stage ||
        old?.percent != status?.percent ||
        old?.error != status?.error) {
      notifyListeners();
    }
  }
}

/// The update ends every window of Adadesk, so with a session open the user is
/// asked first.
void adaUpdateNow({required bool hasSessions}) {
  if (!hasSessions) {
    unawaited(AdaUpdater.instance.updateNow());
    return;
  }
  final s = AdaStrings.current;
  gFFI.dialogManager.show((setState, close, context) {
    submit() {
      close();
      unawaited(AdaUpdater.instance.updateNow());
    }

    return CustomAlertDialog(
      title: Text(s.updateHeading),
      content: Text(s.updateClosesSessions),
      actions: [
        dialogButton(s.cancel, onPressed: close, isOutline: true),
        dialogButton(s.update, onPressed: submit),
      ],
      onSubmit: submit,
      onCancel: close,
    );
  });
}

// ---- In the setup window

/// Whether it renews an installation.
bool adaIsUpgrade() => bind.mainIsInstalled();

String adaSetupTitle() => adaIsUpgrade()
    ? AdaStrings.current.upgradeTitle
    : AdaStrings.current.setupTitle;
