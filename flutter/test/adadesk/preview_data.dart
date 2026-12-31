// Made-up content for the previews, sent through the real feed parser.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:image/image.dart' as img;

enum _Scene { sea, town, hills, sunset, car, room }

/// A small picture, 140 px on the short side like the real ones.
String _picture(_Scene scene) {
  final p = img.Image(width: 187, height: 140);
  void sky(int r1, int g1, int b1, int r2, int g2, int b2) {
    for (final px in p) {
      final t = px.y / p.height;
      px.setRgb(r1 + (r2 - r1) * t, g1 + (g2 - g1) * t, b1 + (b2 - b1) * t);
    }
  }

  void rect(int x, int y, int w, int h, int r, int g, int b) => img.fillRect(p,
      x1: x, y1: y, x2: x + w, y2: y + h, color: img.ColorRgb8(r, g, b));
  void dot(int x, int y, int radius, int r, int g, int b) => img.fillCircle(p,
      x: x,
      y: y,
      radius: radius,
      color: img.ColorRgb8(r, g, b),
      antialias: true);
  void wave(double base, double height, double length, int r, int g, int b) {
    for (var x = 0; x < p.width; x++) {
      final top = (base + math.sin(x / length) * height).round();
      for (var y = top; y < p.height; y++) {
        p.setPixelRgb(x, y, r, g, b);
      }
    }
  }

  switch (scene) {
    case _Scene.sea:
      sky(150, 212, 236, 226, 243, 246);
      dot(140, 32, 15, 255, 226, 140);
      wave(78, 3, 9, 34, 143, 170);
      wave(98, 3, 12, 20, 112, 146);
      wave(122, 4, 30, 233, 213, 172);
    case _Scene.town:
      sky(190, 215, 235, 240, 236, 224);
      for (var i = 0; i < 7; i++) {
        final h = 40 + (i * 37) % 55;
        rect(i * 28, 140 - h, 24, h, 205 - i * 9, 176 - i * 6, 148 - i * 4);
        for (var y = 146 - h; y < 128; y += 14) {
          rect(i * 28 + 5, y, 4, 6, 74, 92, 116);
          rect(i * 28 + 14, y, 4, 6, 74, 92, 116);
        }
      }
    case _Scene.hills:
      sky(172, 210, 236, 236, 242, 238);
      wave(66, 16, 26, 126, 158, 142);
      wave(92, 10, 20, 92, 138, 96);
      wave(118, 5, 16, 150, 170, 84);
    case _Scene.sunset:
      sky(68, 62, 116, 250, 158, 96);
      dot(94, 82, 20, 255, 214, 132);
      wave(94, 2, 10, 60, 62, 104);
    case _Scene.car:
      sky(214, 224, 230, 238, 238, 234);
      rect(0, 104, 187, 36, 112, 118, 124);
      rect(28, 72, 132, 30, 196, 56, 48);
      rect(56, 50, 70, 24, 196, 56, 48);
      rect(63, 55, 26, 17, 190, 218, 230);
      rect(94, 55, 26, 17, 190, 218, 230);
      dot(58, 104, 13, 36, 40, 46);
      dot(130, 104, 13, 36, 40, 46);
    case _Scene.room:
      sky(238, 230, 216, 246, 240, 230);
      rect(0, 108, 187, 32, 178, 140, 104);
      rect(26, 24, 52, 48, 160, 208, 226);
      rect(92, 72, 82, 32, 78, 118, 124);
      rect(92, 58, 82, 16, 96, 140, 146);
  }
  return base64Encode(img.encodeJpg(p, quality: 82));
}

Map<String, Object?> _entry(String kind, int i, String title, String info,
        {_Scene? scene, bool play = false}) =>
    {
      'b': title,
      'a': info,
      'u': '$kAdaLinkPrefix$kind/ornek-$i?k=uygulama',
      if (scene != null) 'g': _picture(scene),
      if (play) 'rozet': 'oynat',
    };

String _feed(Map<String, Object?> vitrin, {String version = '1.5.5.3'}) =>
    jsonEncode({'s': 2, 'surum': version, 'vitrin': vitrin});

/// KKTC.co, as the site starts out.
const kktcBrand = {
  'ad': 'KKTC.co',
  'logo': 'kktc',
  'logoKoyu': 'kktc',
  'ek': "'dan"
};

const _boxes = [
  {'e': 'Dolar', 'd': '51,70 ₺', 'u': '${kAdaLinkPrefix}g/doviz?k=uygulama'},
  {'e': 'Sterlin', 'd': '65,85 ₺', 'u': '${kAdaLinkPrefix}g/doviz?k=uygulama'},
  {
    'e': 'Benzin 95',
    'd': '69,12 ₺',
    'u': '${kAdaLinkPrefix}g/yakit?k=uygulama'
  },
  {
    'k': 'hava',
    'e': 'Hava',
    'vars': 'lefkosa',
    'sec': [
      {'k': 'lefkosa', 'ad': 'Lefkoşa', 'd': '15°C'},
      {'k': 'girne', 'ad': 'Girne', 'd': '17°C'},
      {'k': 'gazimagusa', 'ad': 'Gazimağusa', 'd': '16°C'},
      {'k': 'guzelyurt', 'ad': 'Güzelyurt', 'd': '15°C'},
      {'k': 'iskele', 'ad': 'İskele', 'd': '16°C'},
      {'k': 'lefke', 'ad': 'Lefke', 'd': '14°C'},
    ]
  },
];

final _ads = [
  _entry('i', 1, "Lefkoşa Ortaköy'de kiralık 2+1 eşyalı daire", '27.500 TL',
      scene: _Scene.room),
  _entry(
      'i',
      2,
      '2019 model dizel otomatik araç, tek elden, bakımları yeni yapıldı',
      '£9.750',
      scene: _Scene.car),
  _entry('i', 3, 'İkinci el çalışma masası', '3.200 TL'),
  _entry('i', 4, "Gazimağusa'da denize yakın satılık arsa", '£62.000',
      scene: _Scene.hills),
  _entry('i', 5, 'Çocuk bisikleti, 16 jant', '1.850 TL'),
];

Map<String, Object?> _kktc(List<Map<String, Object?>> news) => {
      'marka': kktcBrand,
      'panel': {
        'kutular': _boxes,
        'sekmeler': [
          {'ad': 'Haberler', 'ogeler': news},
          {'ad': 'İlanlar', 'vurgu': true, 'ogeler': _ads},
        ],
        'dugme': {'ad': 'Tümünü gör', 'u': kAdaKktcUrl},
      },
      'afis': {
        'b': 'Evindeki fazlalıkları değerlendir',
        'a': "KKTC.co'da ilan vermek ücretsiz, birkaç dakikada yayında.",
        'dugme': {'ad': 'Siteye git', 'u': kAdaKktcUrl},
      },
      'bitis': {'acik': true},
    };

/// Titles that are right on any day, for the pictures shown to others.
final String promoFeedJson = _feed(
    _kktc([
      _entry('h', 1, 'Hafta sonu hava nasıl olacak?', '24 dk önce',
          scene: _Scene.sea),
      _entry('h', 2, 'Akaryakıtta güncel fiyatlar', '1 saat önce',
          scene: _Scene.car),
      _entry('h', 3, 'Bu haftanın nöbetçi eczaneleri', '2 saat önce',
          scene: _Scene.town),
      _entry('h', 4, "Girne'de hafta sonu etkinlikleri", '4 saat önce',
          scene: _Scene.sunset),
      _entry('h', 5, 'Döviz kurlarında son durum', '6 saat önce',
          scene: _Scene.hills),
    ]),
    version: '');

const List<PreviewPeer> promoPeers = [
  (name: 'Muhasebe', number: '148 302 577', platform: 'win', online: true),
  (
    name: 'Ofis - Lefkoşa',
    number: '330 958 146',
    platform: 'win',
    online: true
  ),
  (
    name: 'Annemin bilgisayarı',
    number: '291 640 083',
    platform: 'win',
    online: false
  ),
];

final Map<String, Object?> kktcVitrin = _kktc([
  _entry('h', 1, "Girne'de yılbaşı akşamı için trafik düzenlemesi açıklandı",
      '24 dk önce',
      scene: _Scene.town),
  _entry('h', 2, 'İskele sahilinde kış temizliği başladı', '2 saat önce',
      scene: _Scene.sea),
  _entry(
      'h',
      3,
      'Güzelyurt’ta narenciye hasadı sürüyor: üreticiler yağışın ardından ürünün kalitesinden umutlu',
      '5 saat önce',
      scene: _Scene.hills),
  _entry('h', 4, 'Işık festivali bu akşam', '9 saat önce'),
  _entry('h', 5,
      'Karpaz’da gün batımı fotoğraf yarışmasına başvurular uzatıldı', 'dün',
      scene: _Scene.sunset),
]);

final String previewFeedJson = _feed(kktcVitrin);

const previewBannerPath = '/vitrin/r/ornek-afis.jpg';
const previewLogoPath = '/vitrin/r/ornek-logo.png';

/// Another brand: its name in letters, a banner with a picture, one tab with
/// play signs, its own colours.
final Map<String, Object?> otherVitrin = {
  'marka': {'ad': 'Ada Mutfağı', 'ek': ' videoları'},
  'panel': {
    'kutular': [
      {'e': 'Bu hafta', 'd': '3 yeni tarif'},
      {
        'k': 'porsiyon',
        'e': 'Ölçü',
        'vars': 'dort',
        'sec': [
          {'k': 'iki', 'ad': '2 kişi', 'd': '250 g un'},
          {'k': 'dort', 'ad': '4 kişi', 'd': '500 g un'},
        ]
      },
    ],
    'sekmeler': [
      {
        'ad': 'Videolar',
        'ogeler': [
          _entry('v', 1, 'Fırında hellimli pide', '8 dakika',
              scene: _Scene.sunset, play: true),
          _entry(
              'v',
              2,
              'Köy ekmeği için maya nasıl hazırlanır, hamur ne kadar dinlenir?',
              '14 dakika',
              scene: _Scene.hills,
              play: true),
          _entry('v', 3, 'Limonlu kurabiye', '6 dakika', play: true),
          _entry('v', 4, 'Pazar kahvaltısı', '11 dakika',
              scene: _Scene.room, play: true),
        ]
      },
    ],
    'dugme': {
      'ad': 'Kanala git',
      'u': '${kAdaLinkPrefix}v/kanal',
      'renk': '#8E1B4F'
    },
  },
  'afis': {
    'b': 'Yeni bölüm yayında',
    'a': 'Bu hafta sahil kasabasındaki küçük bir fırındayız.',
    'resim': previewBannerPath,
    'dugme': {
      'ad': 'Şimdi izle',
      'u': '${kAdaLinkPrefix}v/bolum',
      'renk': '#FFD166'
    },
  },
  'bitis': {
    'acik': true,
    'afis': {
      'b': 'Yeni bölüm yayında',
      'a': 'Bu hafta sahil kasabasındaki küçük bir fırındayız.',
      'resim': previewBannerPath,
      'dugme': {
        'ad': 'Şimdi izle',
        'u': '${kAdaLinkPrefix}v/bolum',
        'renk': '#FFD166'
      },
    },
  },
};

/// No panel; a banner in a light colour with a logo from the server.
final Map<String, Object?> bannerVitrin = {
  'marka': {'ad': 'Ada Mutfağı', 'logo': previewLogoPath},
  'afis': {
    'b': 'Yaz tarifleri kitabı çıktı',
    'a': 'Altmış kolay tarif, tek kitapta. İlk baskı kitapçılarda.',
    'zemin': '#FFD166',
    'dugme': {
      'ad': 'Kitaba bak',
      'u': '${kAdaLinkPrefix}v/kitap',
      'renk': '#0F2233'
    },
  },
};

final Map<String, Object?> noticeVitrin = {
  ...kktcVitrin,
  'bildirim': {
    'id': 'bakim-1',
    'b': 'Bu gece kısa bir bakım var',
    'a': '03.00 ile 03.30 arasında yeni bağlantı kurulamayabilir. Süren '
        'bağlantılar etkilenmez.',
    'dugme': {'ad': 'Ayrıntılar', 'u': '${kAdaLinkPrefix}v/bakim'},
  },
};

/// The pictures of the server by their paths.
final Map<String, Uint8List> previewImages = {
  previewBannerPath: _bannerPicture(),
  previewLogoPath: _logoPicture(),
};

Uint8List _bannerPicture() {
  final p = img.Image(width: 600, height: 320);
  for (final px in p) {
    final t = px.y / p.height;
    px.setRgb(255 - 20 * t, 226 - 90 * t, 176 - 90 * t);
  }
  img.fillCircle(p,
      x: 440,
      y: 110,
      radius: 62,
      color: img.ColorRgb8(255, 246, 222),
      antialias: true);
  for (var x = 0; x < p.width; x++) {
    final top = (210 + math.sin(x / 60) * 26).round();
    for (var y = top; y < p.height; y++) {
      p.setPixelRgb(x, y, 176, 92, 62);
    }
  }
  return img.encodeJpg(p, quality: 85);
}

/// A sun and a bar, 300 by 60, on nothing.
Uint8List _logoPicture() {
  final p = img.Image(width: 300, height: 60, numChannels: 4);
  final ink = img.ColorRgba8(142, 27, 79, 255);
  img.fillCircle(p, x: 30, y: 30, radius: 28, color: ink, antialias: true);
  img.fillRect(p, x1: 74, y1: 8, x2: 298, y2: 26, color: ink);
  img.fillRect(p, x1: 74, y1: 36, x2: 220, y2: 52, color: ink);
  return img.encodePng(p);
}

typedef PreviewPeer = ({
  String name,
  String number,
  String platform,
  bool online
});

const List<PreviewPeer> previewPeers = [
  (name: 'Muhasebe', number: '148 302 577', platform: 'win', online: true),
  (
    name: 'Annemin bilgisayarı',
    number: '291 640 083',
    platform: 'win',
    online: true
  ),
  (name: 'IŞIK-DİZÜSTÜ', number: '905 117 264', platform: 'win', online: false),
  (
    name: 'Mağaza kasası (Girne)',
    number: '77 415 902',
    platform: 'win',
    online: true
  ),
  (
    name: 'Ofis Mac mini',
    number: '330 958 146',
    platform: 'mac',
    online: false
  ),
  (
    name: 'Depo sunucusu',
    number: '612 004 739',
    platform: 'linux',
    online: true
  ),
  (name: 'Resepsiyon', number: '456 281 390', platform: 'win', online: false),
  (
    name: 'Test telefonu',
    number: '823 570 611',
    platform: 'android',
    online: false
  ),
];
