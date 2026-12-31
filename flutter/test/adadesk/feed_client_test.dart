import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/user_agent.dart';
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

List<int> _every(Object? seconds) =>
    utf8.encode(jsonEncode({'s': 2, 'yenile': seconds}));

/// Waits are exactly as long as the server says.
class _Middle implements Random {
  @override
  double nextDouble() => 0.5;
  @override
  dynamic noSuchMethod(Invocation call) => super.noSuchMethod(call);
}

const _agent = {'User-Agent': 'Adadesk/$kAdadeskVersion (tr)'};

void main() {
  late List<String> requests;
  late List<String> pictures;
  late List<String> bodies;
  late List<Map<String, String>> headers;
  late Future<http.StreamedResponse> Function() answer;
  late bool enabled;
  late bool inSight;
  late Duration now;
  late AdaFeedController controller;

  /// Lets [time] pass for the timers and for the clock, second by second.
  Future<void> pass(WidgetTester tester, Duration time) async {
    for (var i = 0; i < time.inSeconds; i++) {
      now += const Duration(seconds: 1);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  http.StreamedResponse ok(List<List<int>> chunks, {int status = 200}) =>
      http.StreamedResponse(Stream.fromIterable(chunks), status);

  setUp(() {
    requests = [];
    pictures = [];
    bodies = [];
    headers = [];
    enabled = true;
    inSight = true;
    now = Duration.zero;
    answer = () async => ok([_good]);
    controller = AdaFeedController(
      isEnabled: () => enabled,
      isInSight: () async => inSight,
      clock: () => now,
      random: _Middle(),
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
    expect(headers.single, _agent);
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
    expect(headers.last, _agent);
    await pumpEventQueue();
    answer = () async => ok([], status: 304);
    await controller.refresh();
    expect(headers.last, {..._agent, 'If-None-Match': 'W/"1"'});
    expect(controller.feed.vitrin, isNotNull);
    // The picture could not be drawn, so it is asked for again.
    expect(pictures, hasLength(2));

    // A wrong feed is not remembered.
    answer = () async => tagged(utf8.encode('{}'), 'W/"2"');
    await controller.refresh();
    expect(controller.feed.vitrin, isNull);
    answer = () async => tagged(_good, 'W/"1"');
    await controller.refresh();
    expect(headers.last, _agent);

    // Nor is one that the switch took away.
    enabled = false;
    controller.enabledChanged();
    await pumpEventQueue();
    enabled = true;
    controller.enabledChanged();
    await pumpEventQueue();
    expect(headers.last, _agent);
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

  testWidgets('gives up after 5 seconds, tries again after five minutes',
      (tester) async {
    answer = () => Completer<http.StreamedResponse>().future;
    controller.start();
    controller.start();
    await pass(tester, const Duration(seconds: 4));
    expect(controller.loading, isTrue);
    await pass(tester, const Duration(seconds: 2));
    expect(controller.loading, isFalse);
    expect(requests.length, 1);
    await pass(tester, const Duration(minutes: 5) - const Duration(seconds: 2));
    expect(requests.length, 1);
    await pass(tester, const Duration(seconds: 8));
    expect(requests.length, 2);
    controller.stop();
  });

  testWidgets('asks again as often as the server says', (tester) async {
    for (final (value, seconds) in [(null, 900), (600, 600), (1, 300)]) {
      controller.stop();
      answer = () async => ok([_every(value)]);
      await controller.refresh();
      requests.clear();
      controller.start();
      await pass(tester, Duration(seconds: seconds - 1));
      expect(requests, isEmpty, reason: '$value');
      await pass(tester, const Duration(seconds: 1));
      expect(requests, hasLength(1), reason: '$value');
      await pass(tester, Duration(seconds: seconds - 1));
      expect(requests, hasLength(1), reason: '$value');
    }
    controller.stop();
    await pass(tester, const Duration(hours: 1));
    expect(requests, hasLength(1));
  });

  testWidgets('"nothing new" is an answer like any other', (tester) async {
    answer = () async => http.StreamedResponse(Stream.value(_every(1200)), 200,
        headers: {'etag': '"1"'});
    controller.start();
    await tester.pump();
    answer = () async => ok([], status: 304);
    await pass(tester, const Duration(minutes: 20));
    expect(requests, hasLength(2));
    await pass(tester, const Duration(minutes: 19));
    expect(requests, hasLength(2));
    await pass(tester, const Duration(minutes: 1));
    expect(requests, hasLength(3));
    controller.stop();
  });

  testWidgets('nothing is asked while the window is out of sight',
      (tester) async {
    inSight = false;
    controller.start();
    await pass(tester, const Duration(minutes: 1));
    expect(requests, isEmpty);
    expect(controller.loading, isTrue);
    inSight = true;
    await pass(tester, const Duration(seconds: 1));
    expect(requests, hasLength(1));

    inSight = false;
    await pass(tester, const Duration(hours: 2));
    expect(requests, hasLength(1));
    // Back after the interval: at once, and only one.
    inSight = true;
    await pass(tester, const Duration(seconds: 1));
    expect(requests, hasLength(2));
    // Back within the interval: not before its end, however often.
    for (var i = 0; i < 14; i++) {
      inSight = !inSight;
      await pass(tester, const Duration(minutes: 1));
    }
    expect(requests, hasLength(2));
    inSight = true;
    await pass(tester, const Duration(minutes: 1));
    expect(requests, hasLength(3));

    // The switch takes everything away also from a hidden window; what it
    // brings back waits.
    inSight = false;
    enabled = false;
    controller.enabledChanged();
    expect(controller.feed.vitrin, isNull);
    enabled = true;
    controller.enabledChanged();
    await pass(tester, const Duration(minutes: 1));
    expect(requests, hasLength(3));
    inSight = true;
    await pass(tester, const Duration(seconds: 1));
    expect(requests, hasLength(4));
    controller.stop();
  });

  testWidgets('no failure makes it ask often', (tester) async {
    for (final failure in <Future<http.StreamedResponse> Function()>[
      () async => throw Exception('offline'),
      () async => ok([], status: 500),
      () async => ok([], status: 429),
      () async => ok([utf8.encode('{')]),
      // Without a tag there is nothing it could be the same as.
      () async => ok([], status: 304),
    ]) {
      controller.stop();
      answer = failure;
      controller.enabledChanged();
      await tester.pump();
      controller.start();
      requests.clear();
      final times = <int>[];
      for (var minute = 1; minute <= 60; minute++) {
        inSight = minute.isEven;
        final before = requests.length;
        await pass(tester, const Duration(minutes: 1));
        if (requests.length > before) times.add(minute);
      }
      // After 5, 10 and then every 15 minutes, when the window is there.
      expect(times, [6, 16, 32, 48], reason: '$times');
    }
    controller.stop();
  });

  testWidgets('a slow look at the window asks once', (tester) async {
    final slow = Completer<bool>();
    var looks = 0;
    final c = AdaFeedController(
      isEnabled: () => true,
      isInSight: () {
        looks++;
        return slow.future;
      },
      newClient: () => MockClient((request) async {
        requests.add('${request.url}');
        return http.Response('{"s":2}', 200);
      }),
    )..start();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect((looks, requests.length), (1, 0));
    slow.complete(true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect((looks, requests.length), (1, 1));
    c.dispose();
  });

  test('refreshIfDue keeps the interval', () async {
    await controller.refreshIfDue();
    await controller.refreshIfDue();
    expect(requests, hasLength(1));
    now += const Duration(minutes: 15);
    await controller.refreshIfDue();
    expect(requests, hasLength(2));
  });

  test('length of a wait', () {
    int wait(int seconds, double random, [int failures = 0]) =>
        adaFeedWait(Duration(seconds: seconds),
                random: random, failures: failures)
            .inSeconds;
    expect(wait(900, 0), 810);
    expect(wait(900, 0.5), 900);
    expect(wait(900, 1), 990);
    // The limits hold for what comes out.
    expect(wait(300, 0), 300);
    expect(wait(300, 1), 330);
    expect(wait(43200, 1), 43200);
    expect([
      for (final f in [1, 2, 3, 4]) wait(900, 0.5, f)
    ], [
      300,
      600,
      900,
      900
    ]);
    expect(wait(300, 0.5, 1), 300);
    expect(wait(43200, 0.5, 8), 38400);
    for (final f in [9, 70, 1 << 40]) {
      expect(wait(43200, 0.5, f), 43200);
    }
  });

  test('interval in the feed', () {
    int of(Object? value) =>
        parseAdaFeed(utf8.decode(_every(value)))!.refresh.inSeconds;
    expect(parseAdaFeed('{"s":2}')!.refresh.inSeconds, 900);
    for (final (value, seconds) in [
      (300, 300), (299, 300), (0, 300), (-5, 300), (301, 301), //
      (43200, 43200), (43201, 43200), (1e300, 43200), (600.4, 600),
      (null, 900), ('600', 900), (true, 900), ([600], 900), ({}, 900),
    ]) {
      expect(of(value), seconds, reason: '$value');
    }
    expect(parseAdaFeed('{"s":2,"yenile":1e999}')!.refresh.inSeconds, 43200);
  });

  test('language in the headers', () {
    addTearDown(() => AdaStrings.languageCode = 'tr');
    for (final (code, sent) in [
      ('tr', 'tr'), ('zh-cn', 'zh'), ('pt_BR', 'pt'), ('DE', 'de'), //
      ('', 'en'), ('x', 'en'), ('ı\r\nX: 1', 'en'), ('toolong', 'en'),
    ]) {
      AdaStrings.languageCode = AdaStrings.languageCodeOf(code);
      expect(adaRequestHeaders(),
          {'User-Agent': 'Adadesk/$kAdadeskVersion ($sent)'});
    }
  });

  test('on the wire there is one sender, not Dart', () async {
    // The test framework would answer by itself.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final received = <List<String>?>[];
    server.listen((request) {
      received.add(request.headers['user-agent']);
      request.response.close();
    });
    final client = http.Client();
    await client.get(Uri.parse('http://127.0.0.1:${server.port}/'),
        headers: adaRequestHeaders());
    client.close();
    await server.close();
    expect(received, [
      ['Adadesk/$kAdadeskVersion (tr)']
    ]);
  });

  testWidgets('sends nothing while the organisation switch is off',
      (tester) async {
    enabled = false;
    controller.start();
    await controller.count(AdaEvent.opened);
    await pass(tester, const Duration(hours: 5));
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
    expect(headers[0].keys, unorderedEquals(['User-Agent', 'Content-Type']));
    expect(headers[0]['User-Agent'], _agent['User-Agent']);
    expect(headers[0]['Content-Type'], startsWith('application/json'));
    expect(bodies[1], '');
    expect(headers[1], _agent);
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
