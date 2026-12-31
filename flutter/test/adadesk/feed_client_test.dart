import 'dart:async';
import 'dart:convert';

import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _good = utf8.encode(jsonEncode({
  's': 2,
  'vitrin': {
    'marka': {'ad': 'Işık'},
    'afis': {'b': 'x', 'resim': '/vitrin/r/a.png'},
  }
}));

void main() {
  late List<String> requests;
  late List<String> pictures;
  late List<String> bodies;
  late List<Map<String, String>> headers;
  late Future<http.StreamedResponse> Function() answer;
  late bool enabled;
  late AdaFeedController controller;

  http.StreamedResponse ok(List<List<int>> chunks, {int status = 200}) =>
      http.StreamedResponse(Stream.fromIterable(chunks), status);

  setUp(() {
    requests = [];
    pictures = [];
    bodies = [];
    headers = [];
    enabled = true;
    answer = () async => ok([_good]);
    controller = AdaFeedController(
      isEnabled: () => enabled,
      newClient: () => MockClient.streaming((request, body) async {
        if (request.url.path.startsWith('/vitrin/')) {
          pictures.add(request.url.path);
          return ok([
            [1]
          ]);
        }
        requests.add('${request.method} ${request.url}');
        bodies.add(await body.bytesToString());
        headers.add(request.headers);
        return answer();
      }),
    );
  });
  tearDown(() => controller.dispose());

  test('reads the feed from its one address', () async {
    expect(controller.loading, isTrue);
    await controller.refresh();
    expect(requests, ['GET https://adadesk.kktc.co/akis.json']);
    expect(bodies, ['']);
    expect(headers.single, isEmpty);
    expect(pictures, ['/vitrin/r/a.png']);
    expect(controller.loading, isFalse);
    expect(controller.feed.vitrin!.brand!.name, 'Işık');
  });

  test('errors stay silent', () async {
    final failures = <Future<http.StreamedResponse> Function()>[
      () async => throw Exception('offline'),
      () async => ok([_good], status: 500),
      () async => ok([_good], status: 302),
      () async => ok([utf8.encode('{"s":1}')]),
      () async => ok([
            [0xFF, 0xFE, 0x00]
          ]),
      () async =>
          http.StreamedResponse(Stream.error(Exception('cut off')), 200),
    ];
    for (final failure in failures) {
      answer = failure;
      await controller.refresh();
      expect(controller.loading, isFalse);
      expect(controller.feed.vitrin, isNull);
    }
    answer = () async => ok([_good]);
    await controller.refresh();
    // No complete answer: the old feed stays. A wrong one empties it.
    for (final i in [0, 1, 2, 5]) {
      answer = failures[i];
      await controller.refresh();
      expect(controller.feed.vitrin, isNotNull, reason: 'failure $i');
    }
    for (final i in [3, 4]) {
      answer = () async => ok([_good]);
      await controller.refresh();
      answer = failures[i];
      await controller.refresh();
      expect(controller.feed.vitrin, isNull, reason: 'failure $i');
    }
  });

  test('asks only for a feed that has changed', () async {
    http.StreamedResponse tagged(List<int> body, String tag) =>
        http.StreamedResponse(Stream.value(body), 200, headers: {'etag': tag});
    answer = () async => tagged(_good, 'W/"1"');
    await controller.refresh();
    expect(headers.last, isEmpty);
    answer = () async => ok([], status: 304);
    await controller.refresh();
    expect(headers.last, {'If-None-Match': 'W/"1"'});
    expect(controller.feed.vitrin, isNotNull);
    // The picture could not be drawn, so it is asked for again.
    expect(pictures, hasLength(2));

    // A wrong feed is not remembered.
    answer = () async => tagged(utf8.encode('{}'), 'W/"2"');
    await controller.refresh();
    expect(controller.feed.vitrin, isNull);
    answer = () async => tagged(_good, 'W/"1"');
    await controller.refresh();
    expect(headers.last, isEmpty);

    // Nor is one that the switch took away.
    enabled = false;
    controller.enabledChanged();
    await pumpEventQueue();
    enabled = true;
    controller.enabledChanged();
    await pumpEventQueue();
    expect(headers.last, isEmpty);
    expect(controller.feed.vitrin, isNotNull);
  });

  test('stops reading past 300 KB', () async {
    var sent = 0;
    Stream<List<int>> endless() async* {
      while (true) {
        sent += 50 * 1024;
        yield List.filled(50 * 1024, 0x20);
      }
    }

    answer = () async => http.StreamedResponse(endless(), 200);
    await controller.refresh();
    expect(controller.feed.vitrin, isNull);
    expect(sent, lessThanOrEqualTo(400 * 1024));
    // Exactly the limit is still fine.
    final padding = List.filled(kAdaFeedMaxBytes - _good.length, 0x20);
    answer = () async => ok([_good, padding]);
    await controller.refresh();
    expect(controller.feed.vitrin, isNotNull);
  });

  testWidgets('gives up after 5 seconds, asks again every five minutes',
      (tester) async {
    answer = () => Completer<http.StreamedResponse>().future;
    controller.start();
    controller.start();
    await tester.pump(const Duration(seconds: 4));
    expect(controller.loading, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.loading, isFalse);
    expect(requests.length, 1);
    await tester.pump(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 6));
    expect(requests.length, 2);
    controller.stop();
  });

  testWidgets('sends nothing while the organisation switch is off',
      (tester) async {
    enabled = false;
    controller.start();
    await controller.count(AdaEvent.opened);
    await tester.pump(const Duration(hours: 5));
    expect(requests, isEmpty);
    expect(pictures, isEmpty);
    expect(controller.loading, isFalse);
    expect(controller.feed.vitrin, isNull);
    controller.stop();
  });

  test('switching off empties the feed at the next refresh', () async {
    await controller.refresh();
    enabled = false;
    await controller.refresh();
    expect(controller.feed.vitrin, isNull);
    expect(requests.length, 1);
  });

  test('the switch acts at once, also while a request is on its way', () async {
    await controller.refresh();
    enabled = false;
    controller.enabledChanged();
    expect(controller.feed.vitrin, isNull);
    expect(controller.loading, isFalse);
    await pumpEventQueue();
    expect(requests.length, 1);

    enabled = true;
    controller.enabledChanged();
    expect(controller.loading, isTrue);
    await pumpEventQueue();
    expect(requests.length, 2);
    expect(controller.feed.vitrin, isNotNull);

    final late = Completer<http.StreamedResponse>();
    answer = () => late.future;
    final pending = controller.refresh();
    await pumpEventQueue();
    enabled = false;
    controller.enabledChanged();
    late.complete(ok([_good]));
    await pending;
    expect(controller.feed.vitrin, isNull);
    expect(requests.length, 3);
  });

  test('counts, says the version at the start only, swallows errors', () async {
    await controller.count(AdaEvent.opened);
    answer = () async => throw Exception('offline');
    await controller.count(AdaEvent.sessionEnd);
    expect(requests, [
      'POST https://adadesk.kktc.co/say/acilis',
      'POST https://adadesk.kktc.co/say/oturum-sonu',
    ]);
    // Nothing but these two. The tests do not run on Windows.
    expect(jsonDecode(bodies[0]), {'v': kAdadeskVersion, 'os': 'x'});
    expect(utf8.encode(bodies[0]).length, lessThan(200));
    expect(headers[0].keys, ['Content-Type']);
    expect(headers[0]['Content-Type'], startsWith('application/json'));
    expect(bodies[1], '');
    expect(headers[1], isEmpty);
  });

  test('code of the operating system', () {
    String windows(String version) =>
        adaOsCode(isWindows: true, version: version);
    expect(windows('"Windows 10 Pro" 10.0 (Build 19045)'), 'w10');
    expect(windows('"Windows 10 Pro" 10.0 (Build 21999)'), 'w10');
    // Windows 11 calls itself 10 as well.
    expect(windows('"Windows 10 Pro" 10.0 (Build 22000)'), 'w11');
    expect(windows('"Windows 11 Home" 10.0 (Build 26100)'), 'w11');
    for (final odd in ['', 'Windows', '(Build )', '(Build ${'9' * 40})']) {
      expect(windows(odd), 'w', reason: odd);
    }
    expect(adaOsCode(isWindows: false, version: '(Build 22000)'), 'x');
  });
}
