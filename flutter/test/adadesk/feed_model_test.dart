import 'dart:convert';

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/links.dart';
import 'package:flutter_test/flutter_test.dart';

const _url = 'https://adadesk.kktc.co/git/h/ornek?k=uygulama';
const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0];

AdaFeed _parse(Map<String, Object?> body) =>
    parseAdaFeed(jsonEncode({'s': 2, ...body}))!;

void main() {
  test('anything that is not schema 2 is refused', () {
    for (final body in [
      '',
      'null',
      '[]',
      '"2"',
      '{',
      '{}',
      '{"s":1}',
      '{"s":3}',
      '{"s":"2"}',
      '{"s":2.5}',
      '<html></html>',
    ]) {
      expect(parseAdaFeed(body), isNull, reason: body);
    }
  });

  test('version is digits and dots, at most 16', () {
    String version(Object? v) {
      final feed = _parse({'surum': v, 'enAz': v});
      expect(feed.minVersion, feed.version);
      return feed.version;
    }

    expect(version('1.5.5.12'), '1.5.5.12');
    for (final bad in [
      '1.5-beta',
      '1..5',
      '.1',
      '1.',
      '1' * 17,
      ' 1.5',
      '1\n'
    ]) {
      expect(version(bad), '', reason: bad);
    }
  });

  group('links', () {
    test('only under the prefix', () {
      expect(isAdaFeedLink(_url), isTrue);
      expect(isAdaFeedLink(kAdaKktcUrl), isTrue);
      for (final bad in [
        '',
        'http://adadesk.kktc.co/git/k',
        'https://adadesk.kktc.co/',
        'https://adadesk.kktc.co/gitx',
        'https://adadesk.kktc.co.ornek.test/git/k',
        'https://adadesk.kktc.co@ornek.test/git/k',
        'HTTPS://adadesk.kktc.co/git/k',
        ' https://adadesk.kktc.co/git/k',
        'https://adadesk.kktc.co/git/../indir',
        'https://adadesk.kktc.co/git/%2e%2e/indir',
        r'https://adadesk.kktc.co/git/\..\x',
        'https://adadesk.kktc.co/git/k\n',
        'https://adadesk.kktc.co/git/a b',
        'https://adadesk.kktc.co/git/"&calc',
        'https://adadesk.kktc.co/git/${'a' * 600}',
        'javascript:alert(1)',
        'file:///C:/Windows',
      ]) {
        expect(isAdaFeedLink(bad), isFalse, reason: bad);
      }
    });

    test('a picture from the other side is never an address', () {
      const inline = 'data:image/png;base64,AAAA';
      expect(adaPeerAvatar(inline), inline);
      for (final bad in ['http://192.0.2.1/a', ' HTTPS://example.com/a', '']) {
        expect(adaPeerAvatar(bad), '', reason: bad);
      }
    });

    test('opening checks once more', () async {
      final opened = <String>[];
      Future<bool> launcher(Uri uri) async {
        opened.add('$uri');
        return true;
      }

      expect(await openAdaUrl(_url, launcher: launcher), isTrue);
      expect(await openAdaUrl(kAdaHomeUrl, launcher: launcher), isTrue);
      expect(await openAdaUrl('https://kktc.co/', launcher: launcher), isFalse);
      expect(
          await openAdaUrl('https://github.com/rustdesk', launcher: launcher),
          isFalse);
      expect(
          await openAdaUrl('${kAdaHomeUrl}indir', launcher: launcher), isFalse);
      expect(opened, [_url, kAdaHomeUrl]);
      expect(await openAdaUrl(_url, launcher: (_) => throw 'x'), isFalse);
    });
  });

  test('type of a picture by the leading bytes', () {
    expect(adaImageType([0xFF, 0xD8, 0xFF, 0xE0]), AdaImageType.jpeg);
    expect(adaImageType(_png), AdaImageType.png);
    expect(adaImageType(ascii.encode('RIFF1234WEBPVP8 ')), AdaImageType.webp);
    expect(adaImageType(ascii.encode('RIFF1234WAVEfmt ')), isNull);
    expect(adaImageType(ascii.encode('GIF89a')), isNull);
    expect(adaImageType(ascii.encode('<svg')), isNull);
    expect(adaImageType([0xFF, 0xD8]), isNull);
    expect(adaImageType([]), isNull);
  });

  test('versions are compared as numbers', () {
    expect(compareAdaVersions('1.5.5.10', '1.5.5.9'), greaterThan(0));
    expect(compareAdaVersions('1.5.5', '1.5.5.0'), 0);
    expect(compareAdaVersions('1.5.5', '1.5.5.1'), lessThan(0));
    expect(compareAdaVersions('1.10', '1.9.9'), greaterThan(0));
    for (final (newer, older) in [
      ('1.6', '1.5.5.3'),
      ('1.6', '1.5.5.2'),
      ('1.6.1', '1.6'),
      ('1.10', '1.9'),
    ]) {
      expect(compareAdaVersions(newer, older), greaterThan(0));
      expect(compareAdaVersions(older, newer), lessThan(0));
    }
    expect(compareAdaVersions('1.6', '1.6.0'), 0);
  });
}
