// Made-up content for the previews, sent through the real feed parser.

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:image/image.dart' as img;

final previewNow = DateTime.parse('2026-12-31T14:30:00+03:00');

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

Map<String, Object?> _entry(String kind, int i, String title,
        {String? price, Duration? ago, _Scene? scene, DateTime? now}) =>
    {
      'b': title,
      'u': '$kAdaLinkPrefix$kind/ornek-$i?k=uygulama',
      if (price != null) 'f': price,
      if (ago != null) 'z': (now ?? previewNow).subtract(ago).toIso8601String(),
      if (scene != null) 'g': _picture(scene),
    };

final _previewAds = [
  _entry('i', 1, "Lefkoşa Ortaköy'de kiralık 2+1 eşyalı daire",
      price: '27.500 TL', scene: _Scene.room),
  _entry('i', 2,
      '2019 model dizel otomatik araç, tek elden, bakımları yeni yapıldı',
      price: '£9.750', scene: _Scene.car),
  _entry('i', 3, 'İkinci el çalışma masası', price: '3.200 TL'),
  _entry('i', 4, "Gazimağusa'da denize yakın satılık arsa",
      price: '£62.000', scene: _Scene.hills),
  _entry('i', 5, 'Çocuk bisikleti, 16 jant', price: '1.850 TL'),
];

const _previewAnnouncement = {
  'b': 'Evindeki fazlalıkları değerlendir',
  'a': "KKTC.co'da ilan vermek ücretsiz, birkaç dakikada yayında.",
  'u': kAdaKktcUrl,
};

const _previewDaily = [
  {'e': 'Dolar', 'd': '43,25 ₺', 'u': '${kAdaLinkPrefix}g/doviz?k=uygulama'},
  {'e': 'Sterlin', 'd': '58,10 ₺', 'u': '${kAdaLinkPrefix}g/doviz?k=uygulama'},
  {
    'e': 'Lefkoşa',
    'd': '14° yağmurlu',
    'u': '${kAdaLinkPrefix}g/hava?k=uygulama'
  },
  {
    'e': 'Benzin 95',
    'd': '48,90 ₺',
    'u': '${kAdaLinkPrefix}g/yakit?k=uygulama'
  },
];

/// Titles that are right on any day, for the pictures shown to others.
final String promoFeedJson = jsonEncode({
  's': 2,
  'surum': '',
  'haber': [
    _entry('h', 1, 'Hafta sonu hava nasıl olacak?',
        ago: const Duration(minutes: 24),
        now: DateTime.now(),
        scene: _Scene.sea),
    _entry('h', 2, 'Akaryakıtta güncel fiyatlar',
        ago: const Duration(hours: 1), now: DateTime.now(), scene: _Scene.car),
    _entry('h', 3, 'Bu haftanın nöbetçi eczaneleri',
        ago: const Duration(hours: 2), now: DateTime.now(), scene: _Scene.town),
    _entry('h', 4, "Girne'de hafta sonu etkinlikleri",
        ago: const Duration(hours: 4),
        now: DateTime.now(),
        scene: _Scene.sunset),
    _entry('h', 5, 'Döviz kurlarında son durum',
        ago: const Duration(hours: 6),
        now: DateTime.now(),
        scene: _Scene.hills),
  ],
  'ilan': _previewAds,
  'duyuru': _previewAnnouncement,
  'gunluk': _previewDaily,
});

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

final String previewFeedJson = jsonEncode({
  's': 2,
  'surum': '1.5.5.2',
  'haber': [
    _entry('h', 1, "Girne'de yılbaşı akşamı için trafik düzenlemesi açıklandı",
        ago: const Duration(minutes: 24), scene: _Scene.town),
    _entry('h', 2, 'İskele sahilinde kış temizliği başladı',
        ago: const Duration(hours: 2), scene: _Scene.sea),
    _entry('h', 3,
        'Güzelyurt’ta narenciye hasadı sürüyor: üreticiler yağışın ardından ürünün kalitesinden umutlu',
        ago: const Duration(hours: 5), scene: _Scene.hills),
    _entry('h', 4, 'Işık festivali bu akşam', ago: const Duration(hours: 9)),
    _entry(
        'h', 5, 'Karpaz’da gün batımı fotoğraf yarışmasına başvurular uzatıldı',
        ago: const Duration(hours: 30), scene: _Scene.sunset),
  ],
  'ilan': _previewAds,
  'duyuru': _previewAnnouncement,
  'gunluk': _previewDaily,
});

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
