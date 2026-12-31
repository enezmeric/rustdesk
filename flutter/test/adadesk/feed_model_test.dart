import 'dart:convert';

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/links.dart';
import 'package:flutter_test/flutter_test.dart';

const _url = 'https://adadesk.kktc.co/git/h/ornek?k=uygulama';
const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0];

AdaFeed _parse(Map<String, Object?> body) =>
    parseAdaFeed(jsonEncode({'s': 2, ...body}))!;

AdaFeedItem? _news(Map<String, Object?> entry) => _parse({
      'haber': [
        {'b': 'Başlık', 'u': _url, ...entry}
      ]
    }).news.firstOrNull;

AdaFeedItem? _ad(Map<String, Object?> entry) => _parse({
      'ilan': [
        {'b': 'Başlık', 'u': _url, ...entry}
      ]
    }).ads.firstOrNull;

void main() {
  test('a complete feed is read', () {
    final feed = _parse({
      'surum': '1.5.5.1',
      'haber': [
        {
          'b': 'İğne ışık',
          'u': _url,
          'z': '2026-12-31T10:20:00+03:00',
          'g': base64Encode(_png)
        }
      ],
      'ilan': [
        {'b': 'Masa', 'f': '45.000 TL', 'u': _url}
      ],
      'duyuru': {'b': 'Duyuru', 'a': 'Alt', 'u': kAdaKktcUrl},
      'gunluk': [
        {'e': 'Dolar', 'd': '43,25 ₺', 'u': _url}
      ],
    });
    expect(feed.version, '1.5.5.1');
    expect(feed.news.single.title, 'İğne ışık');
    expect(feed.news.single.time, DateTime.utc(2026, 12, 31, 7, 20));
    expect(feed.news.single.thumb, _png);
    expect(feed.ads.single.price, '45.000 TL');
    expect(feed.announcement!.text, 'Alt');
    expect(feed.daily.single.value, '43,25 ₺');
    expect(feed.isEmpty, isFalse);
  });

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

  test('wrong types inside never throw', () {
    final feed = _parse({
      'surum': 5,
      'haber': 'x',
      'ilan': [
        null,
        1,
        'x',
        [],
        {},
        {'b': 1, 'u': _url},
        {'b': 'x', 'u': 1}
      ],
      'duyuru': [],
      'gunluk': {'e': 1},
    });
    expect(feed.isEmpty, isTrue);
    expect(feed.version, '');
    expect(feed.announcement, isNull);
    expect(feed.daily, isEmpty);
  });

  test('counts are limited, bad entries do not use up a place', () {
    final entry = {'b': 'x', 'u': _url};
    final feed = _parse({
      'haber': [
        {'b': 'x', 'u': 'https://ornek.test/'},
        for (var i = 0; i < 9; i++) entry
      ],
      'ilan': [for (var i = 0; i < 9; i++) entry],
      'gunluk': [
        for (var i = 0; i < 9; i++) {'e': 'x', 'd': '$i', 'u': _url}
      ],
    });
    expect(feed.news.length, 5);
    expect(feed.ads.length, 5);
    expect(feed.daily.map((d) => d.value), ['0', '1', '2', '3']);
  });

  test('titles: length, control characters, empty', () {
    expect(_news({'b': 'ş' * 90})!.title, 'ş' * 90);
    final long = _news({'b': 'ş' * 91})!.title;
    expect(long.runes.length, 90);
    expect(long.endsWith('…'), isTrue);
    expect(_news({'b': ' a\u0000b\n\tc\u202Ed\u200B  e '})!.title, 'ab cd e');
    expect(_news({'b': ' \n\u0007 '}), isNull);
    expect(_news({'b': '<b>x</b>'})!.title, '<b>x</b>');
  });

  test('a price that is too long is dropped, not cut', () {
    expect(_ad({'f': '1' * 24})!.price, '1' * 24);
    expect(_ad({'f': '1' * 25})!.price, isNull);
    expect(_ad({'f': 5})!.price, isNull);
    expect(_news({'f': '5 TL'})!.price, isNull);
  });

  test('time is optional and a bad one is ignored', () {
    expect(_news({'z': 'dün'})!.time, isNull);
    expect(_news({'z': 12})!.time, isNull);
    expect(_news({})!.time, isNull);
  });

  test('announcement and daily limits', () {
    final a = _parse({
      'duyuru': {'b': 'b' * 61, 'a': 'a' * 111, 'u': kAdaKktcUrl}
    }).announcement!;
    expect(a.title.length, 60);
    expect(a.text.length, 110);
    expect(
        _parse({
          'duyuru': {'b': 'x', 'a': 'y', 'u': 'https://kktc.co/'}
        }).announcement,
        isNull);
    expect(
        _parse({
          'gunluk': [
            {'e': 'x', 'd': '1' * 15, 'u': _url},
            {'e': 'e' * 19, 'd': '1' * 14, 'u': _url},
          ]
        }).daily.single.label.length,
        18);
  });

  test('version is digits and dots, at most 16', () {
    String version(Object? v) => _parse({'surum': v}).version;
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
          await openAdaUrl('${kAdaHomeUrl}indir', launcher: launcher), isFalse);
      expect(opened, [_url, kAdaHomeUrl]);
      expect(await openAdaUrl(_url, launcher: (_) => throw 'x'), isFalse);
    });
  });

  group('pictures', () {
    test('type by the leading bytes', () {
      expect(adaImageType([0xFF, 0xD8, 0xFF, 0xE0]), AdaImageType.jpeg);
      expect(adaImageType(_png), AdaImageType.png);
      expect(adaImageType(ascii.encode('RIFF1234WEBPVP8 ')), AdaImageType.webp);
      expect(adaImageType(ascii.encode('RIFF1234WAVEfmt ')), isNull);
      expect(adaImageType(ascii.encode('GIF89a')), isNull);
      expect(adaImageType(ascii.encode('<svg')), isNull);
      expect(adaImageType([0xFF, 0xD8]), isNull);
      expect(adaImageType([]), isNull);
    });

    test('a bad picture leaves the entry without one', () {
      String png(int size) =>
          base64Encode([..._png, ...List.filled(size - _png.length, 0)]);
      expect(_news({'g': png(16 * 1024)})!.thumb!.length, 16 * 1024);
      final bad = <Object?>[
        png(16 * 1024 + 1),
        png(20 * 1024),
        base64Encode(ascii.encode('GIF89a')),
        '%%%',
        '',
        7,
      ];
      for (final g in bad) {
        final item = _news({'g': g});
        expect(item, isNotNull);
        expect(item!.thumb, isNull);
      }
    });
  });

  test('versions are compared as numbers', () {
    expect(compareAdaVersions('1.5.5.10', '1.5.5.9'), greaterThan(0));
    expect(compareAdaVersions('1.5.5', '1.5.5.0'), 0);
    expect(compareAdaVersions('1.5.5', '1.5.5.1'), lessThan(0));
    expect(compareAdaVersions('1.10', '1.9.9'), greaterThan(0));
    expect(isAdaUpdateAvailable(const AdaFeed(version: '1.5.5.2'), '1.5.5.1'),
        isTrue);
    expect(isAdaUpdateAvailable(const AdaFeed(version: '1.5.5.1'), '1.5.5.1'),
        isFalse);
    expect(isAdaUpdateAvailable(const AdaFeed(version: '1.5.4'), '1.5.5.1'),
        isFalse);
    expect(isAdaUpdateAvailable(AdaFeed.empty, '1.5.5.1'), isFalse);
  });

  test('highlights: two news and an ad, filled up from the other kind', () {
    AdaFeedItem item(String title) => AdaFeedItem(title: title, url: _url);
    List<String> titles(int news, int ads) => AdaFeed(
          news: [for (var i = 0; i < news; i++) item('h$i')],
          ads: [for (var i = 0; i < ads; i++) item('i$i')],
        ).highlights.map((e) => e.title).toList();
    expect(titles(5, 5), ['h0', 'h1', 'i0']);
    expect(titles(5, 0), ['h0', 'h1', 'h2']);
    expect(titles(0, 5), ['i0', 'i1', 'i2']);
    expect(titles(1, 5), ['h0', 'i0', 'i1']);
    expect(titles(0, 0), isEmpty);
  });
}
