import 'dart:async';
import 'dart:convert';

import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _good = utf8.encode(jsonEncode({
  's': 2,
  'haber': [
    {'b': 'Işık', 'u': kAdaKktcUrl}
  ]
}));

void main() {
  late List<String> requests;
  late Future<http.StreamedResponse> Function() answer;
  late bool enabled;
  late AdaFeedController controller;

  http.StreamedResponse ok(List<List<int>> chunks, {int status = 200}) =>
      http.StreamedResponse(Stream.fromIterable(chunks), status);

  setUp(() {
    requests = [];
    enabled = true;
    answer = () async => ok([_good]);
    controller = AdaFeedController(
      isEnabled: () => enabled,
      newClient: () => MockClient.streaming((request, _) {
        requests.add('${request.method} ${request.url}');
        expect(request.contentLength ?? 0, 0);
        return answer();
      }),
    );
  });
  tearDown(() => controller.dispose());

  test('reads the feed from its one address', () async {
    expect(controller.loading, isTrue);
    await controller.refresh();
    expect(requests, ['GET https://adadesk.kktc.co/akis.json']);
    expect(controller.loading, isFalse);
    expect(controller.feed.news.single.title, 'Işık');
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
      expect(controller.feed.isEmpty, isTrue);
    }
    answer = () async => ok([_good]);
    await controller.refresh();
    // No complete answer: the old feed stays. A wrong one empties it.
    for (final i in [0, 1, 2, 5]) {
      answer = failures[i];
      await controller.refresh();
      expect(controller.feed.isEmpty, isFalse, reason: 'failure $i');
    }
    for (final i in [3, 4]) {
      answer = () async => ok([_good]);
      await controller.refresh();
      answer = failures[i];
      await controller.refresh();
      expect(controller.feed.isEmpty, isTrue, reason: 'failure $i');
    }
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
    expect(controller.feed.isEmpty, isTrue);
    expect(sent, lessThanOrEqualTo(400 * 1024));
    // Exactly the limit is still fine.
    final padding = List.filled(kAdaFeedMaxBytes - _good.length, 0x20);
    answer = () async => ok([_good, padding]);
    await controller.refresh();
    expect(controller.feed.isEmpty, isFalse);
  });

  testWidgets('gives up after 5 seconds, asks again every hour',
      (tester) async {
    answer = () => Completer<http.StreamedResponse>().future;
    controller.start();
    controller.start();
    await tester.pump(const Duration(seconds: 4));
    expect(controller.loading, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(controller.loading, isFalse);
    expect(requests.length, 1);
    await tester.pump(const Duration(hours: 1));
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
    expect(controller.loading, isFalse);
    expect(controller.feed.isEmpty, isTrue);
    controller.stop();
  });

  test('switching off empties the feed at the next refresh', () async {
    await controller.refresh();
    enabled = false;
    await controller.refresh();
    expect(controller.feed.isEmpty, isTrue);
    expect(requests.length, 1);
  });

  test('the switch acts at once, also while a request is on its way', () async {
    await controller.refresh();
    enabled = false;
    controller.enabledChanged();
    expect(controller.feed.isEmpty, isTrue);
    expect(controller.loading, isFalse);
    await pumpEventQueue();
    expect(requests.length, 1);

    enabled = true;
    controller.enabledChanged();
    expect(controller.loading, isTrue);
    await pumpEventQueue();
    expect(requests.length, 2);
    expect(controller.feed.isEmpty, isFalse);

    final late = Completer<http.StreamedResponse>();
    answer = () => late.future;
    final pending = controller.refresh();
    await pumpEventQueue();
    enabled = false;
    controller.enabledChanged();
    late.complete(ok([_good]));
    await pending;
    expect(controller.feed.isEmpty, isTrue);
    expect(requests.length, 3);
  });

  test('counts without a body and swallows errors', () async {
    await controller.count(AdaEvent.opened);
    answer = () async => throw Exception('offline');
    await controller.count(AdaEvent.sessionEnd);
    expect(requests, [
      'POST https://adadesk.kktc.co/say/acilis',
      'POST https://adadesk.kktc.co/say/oturum-sonu',
    ]);
  });
}
