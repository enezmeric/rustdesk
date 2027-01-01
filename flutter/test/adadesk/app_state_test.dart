import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_hbb/adadesk/app_state.dart';
import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/models/state_model.dart';

import 'preview_data.dart';

/// The option as this process has it, the service, and the remembered value.
class _World {
  _World({this.synced = true, this.last = ''});

  String option = '';
  bool synced;
  String last;
  final requests = <String>[];

  late final kktc = AdaVitrinState(
    vitrinSwitch: AdaVitrinSwitch(
      readOption: () => option,
      isSynced: () async => synced,
      readLast: () => last,
      writeLast: (value) => last = value,
    ),
    newFeed: (isEnabled) => AdaFeedController(
      isEnabled: isEnabled,
      newClient: () => MockClient((request) async {
        requests.add('${request.method} ${request.url.path}');
        return http.Response(
            request.method == 'GET' ? previewFeedJson : '', 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    ),
  );

  Future<void> poll(WidgetTester tester, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await kktc.poll();
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  void close() => kktc.feedController.dispose();
}

void main() {
  testWidgets('feed and one count at the start', (tester) async {
    final w = _World();
    expect(w.kktc.enabled, isFalse, reason: 'not known yet');
    await w.poll(tester, 3);
    expect(w.kktc.enabled, isTrue);
    expect(w.requests, unorderedEquals(['GET /akis.json', 'POST /say/acilis']));
    expect(w.kktc.vitrin, isNotNull);
    expect(w.last, 'Y');
    w.close();
  });

  testWidgets('the switch is off: nothing shown, nothing asked',
      (tester) async {
    // The service's N arrives only with the second poll.
    final w = _World(synced: false);
    await w.poll(tester);
    w
      ..option = 'N'
      ..synced = true;
    await w.poll(tester, 10);
    await tester.pump(const Duration(hours: 3));
    expect(w.kktc.enabled, isFalse);
    expect(w.requests, isEmpty);
    expect(w.last, 'N');
    w.close();
  });

  testWidgets('without the service the last known value counts',
      (tester) async {
    final off = _World(synced: false, last: 'N');
    await off.poll(tester, 10);
    expect(off.kktc.enabled, isFalse);
    expect(off.requests, isEmpty);
    off.close();

    final on = _World(synced: false, last: 'Y');
    expect(on.kktc.enabled, isTrue);
    await on.poll(tester, 4);
    expect(on.requests, isEmpty);
    await on.poll(tester);
    expect(on.requests, hasLength(2));
    on.close();
  });

  testWidgets('a change while the app runs', (tester) async {
    final w = _World();
    await w.poll(tester);
    w.option = 'N';
    await w.poll(tester);
    expect(w.kktc.enabled, isFalse);
    expect(w.kktc.vitrin, isNull);
    w.requests.clear();
    await tester.pump(const Duration(hours: 2));
    expect(w.requests, isEmpty);
    w.option = '';
    await w.poll(tester);
    expect(w.kktc.enabled, isTrue);
    // The start is counted once.
    expect(w.requests, ['GET /akis.json']);
    w.close();
  });

  test('status of the sea panel', () {
    AdaStatus of(SvcStatus status,
            {bool stopped = false, bool known = true, bool lasting = false}) =>
        adaStatusOf(
            serviceStopped: stopped,
            known: known,
            lasting: lasting,
            status: status);
    expect(of(SvcStatus.ready), AdaStatus.ready);
    expect(of(SvcStatus.connecting), AdaStatus.connecting);
    expect(of(SvcStatus.notReady), AdaStatus.connecting);
    expect(of(SvcStatus.notReady, lasting: true), AdaStatus.offline);
    expect(of(SvcStatus.connecting, lasting: true), AdaStatus.offline);
    expect(of(SvcStatus.notReady, known: false), AdaStatus.connecting);
    expect(of(SvcStatus.ready, stopped: true), AdaStatus.serviceStopped);
  });

  test('sizes of the main window', () {
    expect(adaMainWindowSizes(null).size, const Size(1180, 870));
    for (final (area, size) in const [
      (Size(1920, 1032), Size(1180, 870)),
      (Size(1366, 728), Size(1180, 618.8)),
      // 1920x1080 at 150 %: with the panel.
      (Size(1280, 672), Size(1180, 571.2)),
      (Size(1024, 720), Size(870.4, 612)),
    ]) {
      final first = adaMainWindowSizes(area).size;
      expect(first.width, closeTo(size.width, 0.01));
      expect(first.height, closeTo(size.height, 0.01));
    }
    final small = adaMainWindowSizes(const Size(911, 480));
    expect(small.size, const Size(800, 480));
    expect(small.minimum, const Size(800, 480));
  });
}
