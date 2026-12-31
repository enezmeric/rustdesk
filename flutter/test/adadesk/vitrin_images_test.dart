import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_hbb/adadesk/version.dart';
import 'package:flutter_hbb/adadesk/vitrin_images.dart';
import 'package:flutter_hbb/adadesk/vitrin_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

const _path = '/vitrin/r/a.png';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final good = img.encodePng(img.Image(width: 40, height: 20));
  late List<String> requests;
  late Future<http.StreamedResponse> Function() answer;
  late bool enabled;
  late VitrinImages images;
  late int changes;

  http.StreamedResponse ok(List<int> body, {int status = 200}) =>
      http.StreamedResponse(Stream.value(body), status);

  setUp(() {
    requests = [];
    enabled = true;
    changes = 0;
    answer = () async => ok(good);
    images = VitrinImages(
      isEnabled: () => enabled,
      newClient: () => MockClient.streaming((request, body) async {
        requests.add('${request.method} ${request.url}');
        expect(
            request.headers, {'User-Agent': 'Adadesk/$kAdadeskVersion (tr)'});
        expect(request.followRedirects, isFalse);
        return answer();
      }),
    )..addListener(() => changes++);
  });

  test('asked for once and kept while wanted', () async {
    await images.want({_path});
    await images.want({_path});
    expect(requests, ['GET https://adadesk.kktc.co$_path']);
    expect(images[_path], isNotNull);
    expect(images[null], isNull);
    expect(images.sizeOf(_path), const Size(40, 20));
    expect(images.hasFailed(null), isFalse);
    expect(changes, 1);
    await images.want({});
    expect(images[_path], isNull);
    expect(images.sizeOf(_path), isNull);
  });

  test('nothing is asked while the switch is off', () async {
    enabled = false;
    await images.want({_path});
    expect(requests, isEmpty);
    // Turned off while the picture is on its way.
    enabled = true;
    final late = Completer<http.StreamedResponse>();
    answer = () => late.future;
    final pending = images.want({_path});
    enabled = false;
    late.complete(ok(good));
    await pending;
    expect(images[_path], isNull);
    expect(images.hasFailed(_path), isFalse);
    expect(changes, 0);
  });

  test('bad answers leave no picture, the next refresh asks again', () async {
    final large = img.encodePng(img.Image(width: 1601, height: 4));
    for (final failure in <Future<http.StreamedResponse> Function()>[
      () async => throw Exception('offline'),
      () async => ok(good, status: 404),
      () async => ok(good, status: 302),
      () async => ok(Uint8List(0)),
      () async => ok('<svg/>'.codeUnits),
      () async => ok(good.sublist(0, 30)),
      () async => ok([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]),
      () async => ok(large),
      () async => ok([...good, ...Uint8List(kVitrinImageMaxBytes)]),
    ]) {
      answer = failure;
      await images.want({_path});
      expect(images[_path], isNull);
      expect(images.hasFailed(_path), isTrue);
    }
    expect(changes, 1);
    // Both limits themselves are fine.
    answer =
        () async => ok(img.encodePng(img.Image(width: 1600, height: 1600)));
    await images.want({_path});
    expect(images[_path], isNotNull);
    expect(images.hasFailed(_path), isFalse);
    answer = () async =>
        ok([...good, ...Uint8List(kVitrinImageMaxBytes - good.length)]);
    await images.want({'/vitrin/r/b.png'});
    expect(images['/vitrin/r/b.png'], isNotNull);
  });

  test('stops reading past 200 KB', () async {
    var sent = 0;
    Stream<List<int>> endless() async* {
      while (true) {
        sent += 50 * 1024;
        yield good + Uint8List(50 * 1024 - good.length);
      }
    }

    answer = () async => http.StreamedResponse(endless(), 200);
    await images.want({_path});
    expect(images[_path], isNull);
    expect(sent, lessThanOrEqualTo(300 * 1024));
  });
}
