import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/site_client.dart';
import 'package:flutter_hbb/adadesk/user_agent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

const _refused = HandshakeException(
    'Handshake error in client',
    OSError(
        'CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate'));
const _refusal = 'Handshake error in client (CERTIFICATE_VERIFY_FAILED: '
    'unable to get local issuer certificate)';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final uri = Uri.parse('https://adadesk.kktc.co/akis.json');
  late List<String> direct;
  late List<Map<String, dynamic>> windows;
  late List<String> log;
  late Object? error;
  late FutureOr<String> Function(Map<String, dynamic> request) answer;
  late bool enabled;

  http.Client newClient() => MockClient((request) async {
        direct.add('${request.method} ${request.url.path}');
        if (error != null) throw error!;
        return http.Response('direct', 200);
      });
  Future<String> askWindows(String request) async {
    windows.add(jsonDecode(request));
    return answer(windows.last);
  }

  AdaSiteClient client({bool hasWindows = true}) => AdaSiteClient(
      isEnabled: () => enabled,
      newClient: newClient,
      askWindows: hasWindows ? askWindows : null,
      log: log.add);
  Future<AdaSiteAnswer?> get(AdaSiteClient client) => client.send('GET', uri,
      headers: adaRequestHeaders(),
      maxBytes: 10,
      timeout: const Duration(seconds: 5));

  setUp(() {
    direct = [];
    windows = [];
    log = [];
    enabled = true;
    error = _refused;
    answer = (_) => jsonEncode({
          'status': 200,
          'tag': '"1"',
          'body': base64Encode(utf8.encode('windows'))
        });
  });

  test('Windows is not asked while Dart gets an answer', () async {
    error = null;
    final c = client();
    expect(utf8.decode((await get(c))!.body!), 'direct');
    expect([...windows, ...log], isEmpty);
  });

  test('Windows asks when Dart refuses the certificate, from then on alone',
      () async {
    final c = client();
    final got = (await get(c))!;
    expect(
        (got.status, got.tag, utf8.decode(got.body!)), (200, '"1"', 'windows'));
    expect(windows.single, {
      'method': 'GET',
      'url': '$uri',
      'headers': adaRequestHeaders(),
      'body': '',
      'max': 10,
    });
    expect(log, ['/akis.json: $_refusal; asking Windows']);
    await get(c);
    expect((direct.length, windows.length, log.length), (1, 2, 1));
  });

  test('only a refused certificate is a reason to ask Windows', () async {
    final c = client();
    for (final (e, line) in <(Object, String)>[
      (
        const SocketException('Failed host lookup',
            osError: OSError('No such host is known', 11001)),
        'Failed host lookup (No such host is known)'
      ),
      (TimeoutException('x'), 'no answer in time'),
      (http.ClientException('cut off', uri), 'cut off'),
      (StateError('a secret'), 'StateError'),
    ]) {
      error = e;
      expect(await get(c), isNull);
      expect(log.last, '/akis.json: $line');
      // The same again is not news.
      await get(c);
    }
    expect((windows.length, log.length), (0, 4));
  });

  test('a certificate that Windows refuses as well stays refused', () async {
    answer = (_) => jsonEncode({'error': 'not trusted'});
    final c = client();
    expect(await get(c), isNull);
    expect(log.last, '/akis.json: Windows: not trusted');
    // Dart is asked again: next time it may be another network.
    error = null;
    expect(await get(c), isNotNull);
    expect((direct.length, windows.length), (2, 1));

    error = _refused;
    for (final broken in ['', '[]', '{}', '{"status":200,"body":"%"}']) {
      answer = (_) => broken;
      expect(await get(c), isNull, reason: broken);
    }
    expect(await get(client(hasWindows: false)), isNull);
    expect(log.last, '/akis.json: $_refusal');
  });

  test('a long body is none; other answers are noted', () async {
    final c = client();
    answer = (_) => '{"status":200,"tag":null,"body":null}';
    expect((await get(c))!.body, isNull);
    answer = (_) => '{"status":503,"tag":null,"body":""}';
    expect((await get(c))!.status, 503);
    expect(log.last, '/akis.json: answered 503');
    log.clear();
    answer = (_) => '{"status":304,"tag":null,"body":""}';
    expect((await get(c))!.status, 304);
    expect(log, isEmpty);
  });

  test('one at a time, and none once the switch is off', () async {
    final first = Completer<String>();
    answer = (_) => first.future;
    final c = client();
    final both = [get(c), get(c)];
    await pumpEventQueue();
    expect(windows, hasLength(1));
    enabled = false;
    first.complete('{"status":200,"tag":null,"body":""}');
    expect([for (final a in await Future.wait(both)) a == null], [false, true]);
    expect(windows, hasLength(1));
  });

  test('feed, pictures and counting work on a fresh Windows', () async {
    final picture = img.encodePng(img.Image(width: 40, height: 20));
    final feed = jsonEncode({
      's': 2,
      'vitrin': {
        'afis': {'b': 'x', 'resim': '/vitrin/r/a.png'}
      }
    });
    answer = (request) => jsonEncode({
          'status': 200,
          'tag': '"1"',
          'body': base64Encode(request['url'].endsWith('.png')
              ? picture
              : request['method'] == 'POST'
                  ? const []
                  : utf8.encode(feed))
        });
    final c = AdaFeedController(
        isEnabled: () => enabled,
        newClient: newClient,
        askWindows: askWindows,
        log: log.add);
    addTearDown(c.dispose);
    await Future.wait([c.count(AdaEvent.opened), c.refresh()]);
    while (c.images['/vitrin/r/a.png'] == null) {
      expect(c.images.hasFailed('/vitrin/r/a.png'), isFalse);
      await Future.delayed(const Duration(milliseconds: 10));
    }
    expect(c.feed.vitrin, isNotNull);
    expect([
      for (final r in windows) '${r['method']} ${r['url']}'
    ], [
      'POST https://adadesk.kktc.co/say/acilis',
      'GET https://adadesk.kktc.co/akis.json',
      'GET https://adadesk.kktc.co/vitrin/r/a.png',
    ]);
    expect(windows[0]['headers']['Content-Type'], 'application/json');
    expect(jsonDecode(windows[0]['body']), contains('v'));
    await c.refresh();
    expect(windows.last['headers'], containsPair('If-None-Match', '"1"'));

    answer = (_) => jsonEncode(
        {'status': 200, 'tag': null, 'body': base64Encode(utf8.encode('{}'))});
    await c.refresh();
    expect(log.last, '/akis.json: the answer is not a feed');
  });
}
