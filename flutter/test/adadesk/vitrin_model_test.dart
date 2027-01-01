import 'dart:convert';

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'preview_data.dart';

const _url = 'https://adadesk.kktc.co/git/v/ornek';
const _bad = 'https://ornek.test/git/v/ornek';
const _image = '/vitrin/r/0a1b.png';
const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0];

Vitrin _parse(Map<String, Object?> vitrin) =>
    parseAdaFeed(jsonEncode({'s': 2, 'vitrin': vitrin}))!.vitrin!;

Map<String, Object?> _item([Map<String, Object?> more = const {}]) =>
    {'b': 'Başlık', 'u': _url, ...more};

Map<String, Object?> _tab([String name = 'Sekme', int items = 1]) => {
      'ad': name,
      'ogeler': [
        for (var i = 0; i < items; i++) _item({'b': '$name $i'})
      ]
    };

VitrinPanel? _panel(Map<String, Object?> panel) => _parse({
      'panel': {
        'sekmeler': [_tab()],
        ...panel
      }
    }).panel;

VitrinItem? _one(Map<String, Object?> more) => _panel({
      'sekmeler': [
        {
          'ad': 'x',
          'ogeler': [_item(more)]
        }
      ]
    })?.tabs.single.items.single;

VitrinBox? _box(Map<String, Object?> box) => _panel({
      'kutular': [box]
    })!
        .boxes
        .firstOrNull;

Map<String, Object?> _choice([Map<String, Object?> more = const {}]) => {
      'k': 'hava',
      'e': 'Hava',
      'vars': 'a',
      'sec': [
        for (final k in ['a', 'b']) {'k': k, 'ad': 'Ad $k', 'd': '1'}
      ],
      ...more
    };

VitrinButton? _button(Map<String, Object?> more) => _panel({
      'dugme': {'ad': 'Aç', 'u': _url, ...more}
    })!
        .button;

VitrinBanner? _banner(Map<String, Object?> banner) =>
    _parse({'afis': banner}).banner;

VitrinNotice? _notice(Map<String, Object?> more) => _parse({
      'bildirim': {'id': 'x-1', 'b': 'Başlık', ...more}
    }).notice;

void main() {
  test('the first content of the site is read whole', () {
    final v = parseAdaFeed(previewFeedJson)!.vitrin!;
    expect(v.brand!.name, 'KKTC.co');
    expect(v.brand!.logoFor(dark: true), kVitrinKktcLogo);
    expect(v.brand!.suffix, "'dan");
    final panel = v.panel!;
    expect(panel.boxes.map((b) => b.label),
        ['Dolar', 'Sterlin', 'Benzin 95', 'Hava']);
    expect(panel.tabs.map((t) => t.name), ['Haberler', 'İlanlar']);
    expect(panel.tabs.map((t) => t.strong), [false, true]);
    expect(panel.tabs.map((t) => t.items.length), [5, 5]);
    expect(panel.tabs.map((t) => t.all), [
      '${kAdaLinkPrefix}t/haberler?k=uygulama',
      '${kAdaLinkPrefix}t/ilanlar?k=uygulama'
    ]);
    expect(panel.button!.url, kAdaKktcUrl);
    expect(v.banner!.button!.label, 'Siteye git');
    expect(v.end!.open, isTrue);
    expect(v.notice, isNull);
    expect(v.images(), isEmpty);
  });

  test('the address of a whole list: only one of the feed', () {
    for (final (all, expected) in const [
      (_url, _url),
      (null, null),
      (5, null),
      ('https://kktc.co/haberler', null),
    ]) {
      final tab = _parse({
        'panel': {
          'sekmeler': [
            {
              'ad': 'x',
              'ogeler': [_item()],
              'tumu': all
            }
          ]
        }
      }).panel!.tabs.single;
      expect(tab.all, expected);
      expect(tab.items, hasLength(1));
    }
  });

  test('no vitrin, also with the old fields', () {
    for (final body in [
      {'s': 2},
      {'s': 2, 'vitrin': null},
      {'s': 2, 'vitrin': []},
      {'s': 2, 'vitrin': 'x'},
      {
        's': 2,
        'haber': [_item()],
        'ilan': [_item()],
        'duyuru': _item(),
        'gunluk': [
          {'e': 'x', 'd': '1', 'u': _url}
        ]
      },
    ]) {
      expect(parseAdaFeed(jsonEncode(body))!.vitrin, isNull);
    }
  });

  test('wrong types anywhere never throw', () {
    Object? root;
    final values = <Object?>[
      null, 0, -1.5, true, '', 'x', [], {}, [null, 1, 'x', [], {}], //
      {
        'ad': 1,
        'b': [],
        'u': {},
        'sekmeler': {},
        'k': 1,
        'sec': 5,
        'id': [],
        'afis': 3,
        'acik': 'x'
      },
    ];
    // Every place of the full examples takes every value once.
    var tried = 0;
    void walk(Object? node, void Function(Object? value) put) {
      for (final value in values) {
        put(value);
        final body = jsonEncode({'s': 2, 'vitrin': root});
        expect(() => parseAdaFeed(body)?.vitrin?.images(), returnsNormally);
        tried++;
      }
      put(node);
      if (node is Map<String, Object?>) {
        for (final key in node.keys.toList()) {
          walk(node[key], (value) => node[key] = value);
        }
      } else if (node is List) {
        for (var i = 0; i < node.length; i++) {
          walk(node[i], (value) => node[i] = value);
        }
      }
    }

    for (final example in [noticeVitrin, otherVitrin, bannerVitrin]) {
      root = jsonDecode(jsonEncode(example));
      walk(root, (value) => root = value);
    }
    expect(tried, greaterThan(1000));
  });

  test('fields of a later version are ignored', () {
    final v = _parse({
      'yeni': {'x': 1},
      'marka': {'ad': 'A', 'yeni': []},
      'panel': {
        'yeni': 1,
        'sekmeler': [
          {..._tab(), 'yeni': 'x'}
        ]
      },
    });
    expect((v.brand!.name, v.panel!.tabs.length), ('A', 1));
  });

  test('brand', () {
    VitrinBrand? brand(Map<String, Object?> m) => _parse({'marka': m}).brand;
    expect(brand({'ad': 'ş' * 24})!.name, 'ş' * 24);
    expect(brand({'ad': 'ş' * 25}), isNull);
    expect(brand({'ad': ' \n'}), isNull);
    expect(brand({'logo': 'kktc'}), isNull);
    expect(brand({'ad': 'A', 'ek': 'e' * 12})!.suffix, 'e' * 12);
    expect(brand({'ad': 'A', 'ek': 'e' * 13})!.suffix, '');
    expect(brand({'ad': 'A', 'ek': ' haber '})!.suffix, ' haber');
    expect(brand({'ad': 'A', 'ek': ' '})!.suffix, '');
    final b = brand({'ad': 'A', 'logo': _image})!;
    expect((b.logo, b.logoFor(dark: true)), (_image, _image));
    expect(
        brand({'ad': 'A', 'logo': _image, 'logoKoyu': 'kktc'})!
            .logoFor(dark: true),
        kVitrinKktcLogo);
    for (final bad in ['KKTC', '/vitrin/r/../x.png', 5, 'a.png']) {
      expect(brand({'ad': 'A', 'logo': bad})!.logo, isNull, reason: '$bad');
    }
  });

  test('counts: what is too much or bad goes, the rest stays', () {
    final panel = _panel({
      'kutular': [
        {'e': 'x', 'd': '1', 'u': _bad},
        for (var i = 0; i < 9; i++) {'e': 'x', 'd': '$i'}
      ],
      'sekmeler': [
        _tab('', 2),
        _tab('boş', 0),
        for (var i = 0; i < 5; i++) _tab('S$i', 9),
      ],
    })!;
    expect(panel.boxes.map((b) => (b as VitrinValueBox).value),
        ['0', '1', '2', '3']);
    expect(panel.tabs.map((t) => t.name), ['S0', 'S1', 'S2']);
    expect(panel.tabs.first.items.length, 6);
    // Two of one name could not be told apart.
    expect(
        _panel({
          'sekmeler': [_tab('A'), _tab('A'), _tab('B')]
        })!
            .tabs
            .length,
        2);
    expect(_panel({'sekmeler': []}), isNull);
    expect(_panel({'sekmeler': null}), isNull);
  });

  test('a panel without a filled tab keeps its boxes and its button', () {
    final empty = [_tab('Haberler', 0), _tab('İlanlar', 0)];
    final boxes = _panel({
      'sekmeler': empty,
      'kutular': [
        {'e': 'x', 'd': '1'}
      ]
    })!;
    expect(boxes.tabs, isEmpty);
    expect(boxes.boxes.length, 1);
    expect(boxes.highlights, isEmpty);
    expect(boxes.few(4), isEmpty);
    expect(boxes.hasSummary, isFalse);
    final button = _panel({
      'sekmeler': empty,
      'dugme': {'ad': 'Aç', 'u': _url}
    })!;
    expect(button.button!.label, 'Aç');
    expect(button.hasSummary, isTrue);
    expect(_panel({'sekmeler': empty}), isNull);
  });

  test('boxes', () {
    final box = _box({'e': 'e' * 18, 'd': 'd' * 14, 'u': _url});
    expect(box, isA<VitrinValueBox>());
    expect((box! as VitrinValueBox).url, _url);
    expect((_box({'e': 'x', 'd': '1'})! as VitrinValueBox).url, isNull);
    for (final bad in <Map<String, Object?>>[
      {'e': 'e' * 19, 'd': '1'},
      {'e': 'x', 'd': '1' * 15},
      {'e': 'x', 'd': '1', 'u': _bad},
      {'e': 'x', 'd': 5},
      {'d': '1'},
    ]) {
      expect(_box(bad), isNull, reason: '$bad');
    }
  });

  test('boxes with a choice', () {
    final box = _box(_choice())! as VitrinChoiceBox;
    expect((box.id, box.initial, box.options.length), ('hava', 'a', 2));
    expect(box.chosen('b').name, 'Ad b');
    expect(box.chosen('gone').id, 'a');
    expect(box.chosen('').id, 'a');

    Map<String, Object?> option(Object? k,
            {String ad = 'Ad', String d = '1'}) =>
        {'k': k, 'ad': ad, 'd': d};
    List<String> ids(List<Object?> options) =>
        (_box(_choice({'sec': options})) as VitrinChoiceBox?)
            ?.options
            .map((o) => o.id)
            .toList() ??
        const [];
    expect(
        ids([
          option('a'),
          option('a'),
          option('B'),
          option('x' * 17),
          option('c', ad: 'a' * 19),
          option('d', d: '1' * 15),
          option('e')
        ]),
        ['a', 'e']);
    expect(ids([option('a')]), isEmpty);
    expect(ids([for (var i = 0; i < 20; i++) option(i == 0 ? 'a' : 'o$i')]),
        hasLength(12));
    for (final more in <Map<String, Object?>>[
      {'k': 'Hava'},
      {'k': 'h' * 17},
      {'k': null},
      {'vars': 'yok'},
      {'vars': null},
      {'sec': 'x'},
    ]) {
      expect(_box(_choice(more)), isNull, reason: '$more');
    }
    expect(
        _panel({
          'kutular': [_choice(), _choice()]
        })!
            .boxes,
        hasLength(1));
  });

  test('entries', () {
    expect(_one({'b': 'ş' * 120})!.title, 'ş' * 120);
    expect(_one({'b': 'ş' * 121}), isNull);
    expect(_one({'u': _bad}), isNull);
    expect(_one({'a': 'a' * 40})!.info, 'a' * 40);
    expect(_one({'a': 'a' * 41})!.info, '');
    expect(_one({'rozet': 'oynat'})!.play, isTrue);
    expect(_one({'rozet': 'canli'})!.play, isFalse);
    expect(_one({'rozet': true})!.play, isFalse);
    // Plain text: nothing is read as markup, no line breaks, no control
    // characters, no halves of a surrogate pair.
    expect(_one({'b': ' a\u0000b\n\tc\u202Ed\u200B  e '})!.title, 'ab cd e');
    expect(_one({'b': '<b>x</b>'})!.title, '<b>x</b>');
    expect(_one({'b': 'a\uD800b\uDC00c😀'})!.title, 'abc😀');
    expect(_one({'b': ' \n\u0007 '}), isNull);
  });

  test('time and label of an entry', () {
    expect(_one({'z': 1798732800})!.time, 1798732800);
    expect(_one({'z': 1798732800.0})!.time, 1798732800);
    for (final bad in [null, 0, -1, '1798732800', true, 1798732800000, 1e300]) {
      expect(_one({'z': bad})!.time, isNull, reason: '$bad');
    }
    expect(_one({'etiket': 'ş' * 12})!.label, 'ş' * 12);
    for (final bad in ['e' * 13, ' ', 5, null, []]) {
      expect(_one({'etiket': bad})!.label, '', reason: '$bad');
      expect(_banner({'b': 'x', 'etiket': bad})!.label, '', reason: '$bad');
    }
    expect(_banner({'b': 'x', 'etiket': 'Reklam'})!.label, 'Reklam');
    // A label alone is no banner.
    expect(_banner({'etiket': 'Reklam', 'u': _url}), isNull);
  });

  test('a tab with a picture', () {
    VitrinTab? tab(Map<String, Object?> more) => _panel({
          'sekmeler': [
            {'ad': 'Resim', 'resim': _image, 'u': _url, ...more}
          ]
        })?.tabs.single;
    final picture = tab({})!;
    expect((picture.image, picture.url), (_image, _url));
    expect(picture.items, isEmpty);
    // Entries win when they come together; without a good one the picture does.
    final both = tab({
      'ogeler': [_item()]
    })!;
    expect((both.image, both.items.length), (null, 1));
    for (final none in [
      [],
      null,
      'x',
      [1]
    ]) {
      expect(tab({'ogeler': none})!.image, _image);
    }
    for (final bad in <Map<String, Object?>>[
      {'ad': ''},
      {'u': null},
      {'u': _bad},
      {'resim': null},
      {'resim': 'https://ornek.test/vitrin/r/a.png'},
    ]) {
      expect(tab(bad), isNull, reason: '$bad');
    }
    final v = _parse({
      'panel': {
        'sekmeler': [
          {'ad': 'Resim', 'resim': _image, 'u': _url},
          _tab('A', 3),
          _tab('B', 3)
        ]
      }
    });
    expect(v.images(), {_image});
    expect(v.images(sessionEndOnly: true), isEmpty);
    // The short forms are made of the lists only.
    expect(v.panel!.highlights.map((h) => h.item.title), ['A 0', 'A 1', 'B 0']);
    expect(v.panel!.few(2).map((h) => h.item.title), ['A 0', 'B 0']);
    expect(v.panel!.hasSummary, isTrue);
    const alone = VitrinPanel(
        tabs: [VitrinTab.picture(name: 'x', image: _image, url: _url)]);
    expect(alone.highlights, isEmpty);
    expect(alone.few(4), isEmpty);
    expect(alone.hasSummary, isFalse);
  });

  test('a bad picture leaves the entry without one', () {
    String png(int size) =>
        base64Encode([..._png, ...List.filled(size - _png.length, 0)]);
    expect(_one({'g': png(16 * 1024)})!.thumb!.length, 16 * 1024);
    for (final g in <Object?>[
      png(16 * 1024 + 1),
      png(20 * 1024),
      base64Encode(ascii.encode('GIF89a')),
      '%%%',
      '',
      7,
    ]) {
      expect(_one({'g': g})!.thumb, isNull);
    }
  });

  test('buttons and colours', () {
    expect(_button({'ad': 'a' * 24})!.label.length, 24);
    expect(_button({'ad': 'a' * 25}), isNull);
    expect(_button({'u': _bad}), isNull);
    expect(_button({'renk': '#EB651f'})!.color, 0xFFEB651F);
    for (final bad in [
      'EB651F', '#EB651', '#EB651FF', '#GGGGGG', 'red', 5, '#EB651F\n' //
    ]) {
      expect(_button({'renk': bad})!.color, isNull, reason: '$bad');
    }
  });

  test('banner', () {
    final banner = _banner({
      'b': 'b' * 40,
      'a': 'a' * 110,
      'zemin': '#000000',
      'dugme': {'ad': 'Aç', 'u': _url}
    })!;
    expect((banner.title.length, banner.text.length), (40, 110));
    expect(banner.background, 0xFF000000);
    expect(_banner({'b': 'b' * 41, 'a': 'x'})!.title, '');
    expect(_banner({'b': 'b' * 41}), isNull);
    expect(_banner({'a': 'a' * 111}), isNull);
    expect(
        _banner({
          'dugme': {'ad': 'Aç', 'u': _url}
        }),
        isNull);
    expect(_banner({'resim': _image})!.hasText, isFalse);
    expect(
        _banner({
          'b': 'x',
          'dugme': {'ad': 'Aç', 'u': _bad}
        })!
            .button,
        isNull);
  });

  test('target of a banner', () {
    const button = {'ad': 'Aç', 'u': '${_url}2'};
    expect(_banner({'b': 'x', 'u': _url, 'dugme': button})!.target, _url);
    expect(_banner({'b': 'x', 'dugme': button})!.target, '${_url}2');
    expect(_banner({'b': 'x', 'u': _bad, 'dugme': button})!.target, '${_url}2');
    expect(_banner({'resim': _image, 'u': _url})!.target, _url);
    expect(_banner({'b': 'x'})!.target, isNull);
  });

  test('end of a session', () {
    expect(_parse({}).end, isNull);
    expect(_parse({'bitis': {}}).end!.open, isFalse);
    expect(
        _parse({
          'bitis': {'acik': 1}
        }).end!.open,
        isFalse);
    final end = _parse({
      'bitis': {
        'acik': true,
        'afis': {'b': 'x'}
      }
    }).end!;
    expect((end.open, end.banner!.title), (true, 'x'));
  });

  test('notice', () {
    final n = _notice({'b': 'b' * 60, 'a': 'a' * 160})!;
    expect((n.title.length, n.text.length, n.closable), (60, 160, true));
    expect(_notice({'kapatilir': false})!.closable, isFalse);
    expect(_notice({'kapatilir': 'x'})!.closable, isTrue);
    expect(_notice({'a': 'a' * 161})!.text, '');
    expect(_notice({'b': 'b' * 61}), isNull);
    for (final id in ['', 'A', 'a,b', 'a' * 33, 5, null, 'ş']) {
      expect(_notice({'id': id}), isNull, reason: '$id');
    }
    expect(
        _notice({
          'dugme': {'ad': 'Aç', 'u': _bad}
        })!
            .button,
        isNull);
  });

  test('pictures only from their own folder', () {
    expect(vitrinImagePath(_image), _image);
    expect(vitrinImagePath('https://adadesk.kktc.co$_image'), _image);
    expect(vitrinImagePath('/vitrin/r/Ab-_9.webp'), '/vitrin/r/Ab-_9.webp');
    for (final bad in [
      null,
      5,
      '',
      'vitrin/r/a.png',
      '/vitrin/r/',
      '/vitrin/r/a.gif',
      '/vitrin/r/a.svg',
      '/vitrin/r/a',
      '/vitrin/r/a.png?x=1',
      '/vitrin/r/a.png\n',
      '/vitrin/r/b/a.png',
      '/vitrin/r/../a.png',
      '/vitrin/r/%2e%2e.png',
      '//ornek.test/vitrin/r/a.png',
      'http://adadesk.kktc.co/vitrin/r/a.png',
      'https://ornek.test/vitrin/r/a.png',
      'https://adadesk.kktc.co@ornek.test/vitrin/r/a.png',
      '/vitrin/r/${'a' * 129}.png',
    ]) {
      expect(vitrinImagePath(bad), isNull, reason: '$bad');
    }
    final v =
        parseAdaFeed(jsonEncode({'s': 2, 'vitrin': otherVitrin}))!.vitrin!;
    expect(v.images(), {previewBannerPath});
    final brand = _parse({
      'marka': {'ad': 'A', 'logo': _image, 'logoKoyu': 'kktc'},
      'afis': {'resim': '/vitrin/r/2.png'},
      'bitis': {
        'acik': true,
        'afis': {'resim': '/vitrin/r/3.png'}
      },
    });
    expect(brand.images(), {_image, '/vitrin/r/2.png', '/vitrin/r/3.png'});
    expect(brand.images(sessionEndOnly: true), {_image, '/vitrin/r/3.png'});
  });

  test('highlights: two of the first tab and one of the second', () {
    List<String> titles(List<int> counts, {int? few}) {
      final panel = VitrinPanel(tabs: [
        for (final (t, count) in counts.indexed)
          VitrinTab(name: 't$t', strong: t == 1, items: [
            for (var i = 0; i < count; i++)
              VitrinItem(title: 't$t-$i', url: _url)
          ])
      ]);
      final list = few != null ? panel.few(few) : panel.highlights;
      expect(
          list.every((h) => h.strong == h.item.title.startsWith('t1')), isTrue);
      return list.map((h) => h.item.title).toList();
    }

    expect(titles([5, 5]), ['t0-0', 't0-1', 't1-0']);
    expect(titles([5, 5, 5]), ['t0-0', 't0-1', 't1-0']);
    expect(titles([5]), ['t0-0', 't0-1', 't0-2']);
    expect(titles([1, 5]), ['t0-0', 't1-0', 't1-1']);
    expect(titles([1]), ['t0-0']);
    expect(titles([5, 5], few: 1), ['t0-0']);
    expect(titles([5, 5], few: 2), ['t0-0', 't1-0']);
    expect(titles([5, 5, 5], few: 4), ['t0-0', 't0-1', 't1-0', 't1-1']);
    expect(titles([1, 5], few: 4), ['t0-0', 't1-0', 't1-1', 't1-2']);
    expect(titles([1, 1], few: 4), ['t0-0', 't1-0']);
    expect(titles([5], few: 2), ['t0-0', 't0-1']);
  });
}
