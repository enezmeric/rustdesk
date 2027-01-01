// The "vitrin" of the feed: everything Adadesk shows for others, decided by the
// server. Model and validation. Pure Dart, no Flutter.
//
// Every limit is enforced here, so the widgets can draw what they get without
// checking again. A value that breaks one is dropped; what cannot be without it
// goes too, and the rest stays.

import 'dart:convert';
import 'dart:typed_data';

const String kAdaLinkPrefix = 'https://adadesk.kktc.co/git/';

/// Where the pictures of the vitrin come from; nothing else is ever asked.
const String kVitrinImageOrigin = 'https://adadesk.kktc.co';
const String _imageFolder = '/vitrin/r/';

/// The value of a logo that stands for the lettering built into the app.
const String kVitrinKktcLogo = 'kktc';

const int kVitrinImageMaxBytes = 200 * 1024;
const int kVitrinImageMaxSide = 1600;
const int kAdaThumbMaxBytes = 16 * 1024;
const int kAdaThumbMaxChars = 24000;
const int kAdaThumbMaxSide = 256;

const int _maxBoxes = 4;
const int _maxTabs = 3;
const int _maxItems = 6;
const int _minOptions = 2;
const int _maxOptions = 12;

class Vitrin {
  const Vitrin({this.brand, this.panel, this.banner, this.end, this.notice});

  final VitrinBrand? brand;
  final VitrinPanel? panel;
  final VitrinBanner? banner;
  final VitrinEnd? end;
  final VitrinNotice? notice;

  /// Paths of the pictures to get. The connection manager shows only the
  /// [sessionEndOnly] ones.
  Set<String> images({bool sessionEndOnly = false}) => {
        for (final path in [
          brand?.logo,
          brand?.logoDark,
          if (!sessionEndOnly) ...[
            banner?.image,
            for (final tab in panel?.tabs ?? const <VitrinTab>[]) tab.image,
          ],
          if (end?.open ?? false) end!.banner?.image,
        ])
          if (path != null && path != kVitrinKktcLogo) path
      };
}

class VitrinBrand {
  const VitrinBrand(
      {required this.name, this.logo, this.logoDark, this.suffix = ''});

  /// Drawn as text when there is no logo, or it cannot be had.
  final String name;

  /// [kVitrinKktcLogo] or the path of a picture.
  final String? logo;
  final String? logoDark;

  /// Follows the logo at once: "'dan".
  final String suffix;

  String? logoFor({required bool dark}) => dark ? logoDark ?? logo : logo;
}

class VitrinPanel {
  const VitrinPanel({this.boxes = const [], required this.tabs, this.button});

  final List<VitrinBox> boxes;

  /// Each has either entries or a picture. Empty when the server had nothing for
  /// any of them; then there are [boxes] or a [button].
  final List<VitrinTab> tabs;
  final VitrinButton? button;

  /// For the end of a session: two of the first tab and one
  /// of the second; when one is short the other fills in. Tabs with a picture
  /// have none, so there may be nothing at all.
  List<VitrinHighlight> get highlights {
    final tabs = _listTabs;
    if (tabs.isEmpty) return const [];
    final first = tabs.first.items.take(tabs.length > 1 ? 2 : 3).toList();
    return [
      for (final item in first) (item: item, strong: tabs.first.strong),
      if (tabs.length > 1)
        for (final item in tabs[1].items.take(3 - first.length))
          (item: item, strong: tabs[1].strong),
    ];
  }

  /// Whether there is anything but [boxes] for the card of a narrow window.
  bool get hasSummary => _listTabs.isNotEmpty || button != null;

  List<VitrinTab> get _listTabs => tabs.where((t) => t.image == null).toList();

  /// [count] entries for the card of a narrow window, by turns from the first
  /// two lists: news first. When one is short the other fills in.
  List<VitrinHighlight> few(int count) {
    final tabs = _listTabs.take(2).toList();
    final taken = [for (final _ in tabs) 0];
    for (var i = 0, left = count;
        left > 0 && i < 2 * count * tabs.length;
        i++) {
      final t = i % tabs.length;
      if (taken[t] == tabs[t].items.length) continue;
      taken[t]++;
      left--;
    }
    return [
      for (final (t, tab) in tabs.indexed)
        for (final item in tab.items.take(taken[t]))
          (item: item, strong: tab.strong),
    ];
  }
}

typedef VitrinHighlight = ({VitrinItem item, bool strong});

sealed class VitrinBox {
  const VitrinBox(this.label);

  final String label;
}

class VitrinValueBox extends VitrinBox {
  const VitrinValueBox(super.label, this.value, {this.url});

  final String value;
  final String? url;
}

/// The user picks one of the [options]; [id] is the name it is remembered by.
class VitrinChoiceBox extends VitrinBox {
  const VitrinChoiceBox(super.label,
      {required this.id, required this.options, required this.initial});

  final String id;
  final List<VitrinOption> options;

  /// Id of one of the [options].
  final String initial;

  /// The option remembered as [saved], or the first choice of the server.
  VitrinOption chosen(String saved) =>
      options.where((o) => o.id == saved).firstOrNull ??
      options.firstWhere((o) => o.id == initial);
}

class VitrinOption {
  const VitrinOption(
      {required this.id, required this.name, required this.value});

  final String id;
  final String name;
  final String value;
}

class VitrinTab {
  const VitrinTab(
      {required this.name, this.strong = false, required this.items, this.all})
      : image = null,
        url = null;

  /// One picture in place of the entries.
  const VitrinTab.picture(
      {required this.name,
      required String this.image,
      required String this.url})
      : strong = false,
        items = const [],
        all = null;

  final String name;

  /// The line under the titles is bold (a price), not pale (a time).
  final bool strong;
  final List<VitrinItem> items;

  /// The whole list on the site.
  final String? all;

  /// Path of a picture, and what it opens.
  final String? image;
  final String? url;
}

class VitrinItem {
  const VitrinItem(
      {required this.title,
      required this.url,
      this.info = '',
      this.time,
      this.label = '',
      this.thumb,
      this.play = false});

  final String title;
  final String url;
  final String info;

  /// Seconds since 1970; [info] stands when there is none, or a wrong one.
  final int? time;

  /// "Reklam", "Yeni".
  final String label;

  /// JPEG, PNG or WebP bytes.
  final Uint8List? thumb;

  /// A play sign on the picture.
  final bool play;
}

class VitrinButton {
  const VitrinButton({required this.label, required this.url, this.color});

  final String label;
  final String url;

  /// 0xFFRRGGBB.
  final int? color;
}

class VitrinBanner {
  const VitrinBanner(
      {this.title = '',
      this.text = '',
      this.button,
      this.background,
      this.image,
      this.url,
      this.label = ''});

  final String title;
  final String text;
  final VitrinButton? button;

  /// 0xFFRRGGBB.
  final int? background;

  /// Path of a picture.
  final String? image;

  /// "Reklam", "Yeni".
  final String label;

  /// Its own target, see [target].
  final String? url;

  /// What a click anywhere on it opens.
  String? get target => url ?? button?.url;

  bool get hasText => title.isNotEmpty || text.isNotEmpty;
}

/// What the card at the end of a session shows under the length.
class VitrinEnd {
  const VitrinEnd({required this.open, this.banner});

  final bool open;

  /// In place of the highlights of the panel.
  final VitrinBanner? banner;
}

class VitrinNotice {
  const VitrinNotice(
      {required this.id,
      required this.title,
      this.text = '',
      this.button,
      this.closable = true});

  final String id;
  final String title;
  final String text;
  final VitrinButton? button;
  final bool closable;
}

/// Null when [value] is not an object at all.
Vitrin? parseVitrin(Object? value) => value is! Map<String, dynamic>
    ? null
    : Vitrin(
        brand: _brand(value['marka']),
        panel: _panel(value['panel']),
        banner: _banner(value['afis']),
        end: _end(value['bitis']),
        notice: _notice(value['bildirim']),
      );

VitrinBrand? _brand(Object? value) {
  if (value is! Map<String, dynamic>) return null;
  final name = _text(value['ad'], 24);
  if (name.isEmpty) return null;
  final suffix = value['ek'];
  // A space in front of it is meant: "KKTC.co haberleri".
  final space = suffix is String && suffix.startsWith(' ') ? ' ' : '';
  final text = _text(suffix, 12 - space.length);
  return VitrinBrand(
    name: name,
    logo: _logo(value['logo']),
    logoDark: _logo(value['logoKoyu']),
    suffix: text.isEmpty ? '' : '$space$text',
  );
}

String? _logo(Object? value) =>
    value == kVitrinKktcLogo ? kVitrinKktcLogo : vitrinImagePath(value);

VitrinPanel? _panel(Object? value) {
  if (value is! Map<String, dynamic>) return null;
  // Both are chosen and remembered by their names.
  final names = <String>{}, ids = <String>{};
  final tabs = _list(value['sekmeler'], _maxTabs, (m) {
    final tab = _tab(m);
    return tab != null && names.add(tab.name) ? tab : null;
  });
  final boxes = _list(value['kutular'], _maxBoxes, (m) {
    final box = _box(m);
    return box is VitrinChoiceBox && !ids.add(box.id) ? null : box;
  });
  final button = _button(value['dugme']);
  return tabs.isEmpty && boxes.isEmpty && button == null
      ? null
      : VitrinPanel(boxes: boxes, tabs: tabs, button: button);
}

VitrinBox? _box(Map<String, dynamic> m) {
  final label = _text(m['e'], 18);
  if (label.isEmpty) return null;
  if (m['sec'] != null) {
    final id = _id(m['k'], 16);
    final ids = <String>{};
    final options = _list(m['sec'], _maxOptions, (m) {
      final option = _option(m);
      return option != null && ids.add(option.id) ? option : null;
    });
    final initial = m['vars'];
    if (id == null || options.length < _minOptions || !ids.contains(initial)) {
      return null;
    }
    return VitrinChoiceBox(label,
        id: id, options: options, initial: initial as String);
  }
  final text = _text(m['d'], 14);
  final url = _link(m['u']);
  if (text.isEmpty || (m['u'] != null && url == null)) return null;
  return VitrinValueBox(label, text, url: url);
}

VitrinOption? _option(Map<String, dynamic> m) {
  final id = _id(m['k'], 16);
  // As long as the label they stand next to.
  final name = _text(m['ad'], 18);
  final value = _text(m['d'], 14);
  if (id == null || name.isEmpty || value.isEmpty) return null;
  return VitrinOption(id: id, name: name, value: value);
}

VitrinTab? _tab(Map<String, dynamic> m) {
  final name = _text(m['ad'], 16);
  final items = _list(m['ogeler'], _maxItems, _item);
  if (name.isEmpty) return null;
  if (items.isNotEmpty) {
    return VitrinTab(
        name: name,
        strong: m['vurgu'] == true,
        items: items,
        all: _link(m['tumu']));
  }
  final image = vitrinImagePath(m['resim']);
  final url = _link(m['u']);
  return image == null || url == null
      ? null
      : VitrinTab.picture(name: name, image: image, url: url);
}

VitrinItem? _item(Map<String, dynamic> m) {
  final title = _text(m['b'], 120);
  final url = _link(m['u']);
  if (title.isEmpty || url == null) return null;
  return VitrinItem(
    title: title,
    url: url,
    info: _text(m['a'], 40),
    time: _time(m['z']),
    label: _label(m['etiket']),
    thumb: _thumb(m['g']),
    play: m['rozet'] == 'oynat',
  );
}

VitrinButton? _button(Object? value) {
  if (value is! Map<String, dynamic>) return null;
  final label = _text(value['ad'], 24);
  final url = _link(value['u']);
  if (label.isEmpty || url == null) return null;
  return VitrinButton(label: label, url: url, color: _color(value['renk']));
}

VitrinBanner? _banner(Object? value) {
  if (value is! Map<String, dynamic>) return null;
  final banner = VitrinBanner(
    title: _text(value['b'], 40),
    text: _text(value['a'], 110),
    button: _button(value['dugme']),
    background: _color(value['zemin']),
    image: vitrinImagePath(value['resim']),
    url: _link(value['u']),
    label: _label(value['etiket']),
  );
  return banner.hasText || banner.image != null ? banner : null;
}

VitrinEnd? _end(Object? value) => value is! Map<String, dynamic>
    ? null
    : VitrinEnd(open: value['acik'] == true, banner: _banner(value['afis']));

VitrinNotice? _notice(Object? value) {
  if (value is! Map<String, dynamic>) return null;
  final id = _id(value['id'], 32);
  final title = _text(value['b'], 60);
  if (id == null || title.isEmpty) return null;
  return VitrinNotice(
    id: id,
    title: title,
    text: _text(value['a'], 160),
    button: _button(value['dugme']),
    closable: value['kapatilir'] != false,
  );
}

/// The first [max] entries that [convert] accepts.
List<T> _list<T>(
    Object? value, int max, T? Function(Map<String, dynamic>) convert) {
  if (value is! List) return const [];
  final result = <T>[];
  for (final entry in value) {
    if (result.length == max) break;
    if (entry is! Map<String, dynamic>) continue;
    final converted = convert(entry);
    if (converted != null) result.add(converted);
  }
  return List.unmodifiable(result);
}

// ---- Addresses and pictures

/// True only for addresses under [kAdaLinkPrefix].
bool isAdaFeedLink(String url) {
  if (url.length > 512 || !url.startsWith(kAdaLinkPrefix)) return false;
  // Printable ASCII without quotes, angle brackets or a backslash.
  if (!RegExp(r'^[!#-;=?-\[\]_a-z~]+$').hasMatch(url)) return false;
  final uri = Uri.tryParse(url);
  // Parsing resolves "/../", so the prefix is checked on the result as well.
  return uri != null && uri.toString().startsWith(kAdaLinkPrefix);
}

final _imageName = RegExp(r'^[A-Za-z0-9_-]{1,128}\.(png|jpe?g|webp)$');

/// "/vitrin/r/name.png", also when written as a whole address; null when it is
/// anything else.
String? vitrinImagePath(Object? value) {
  if (value is! String) return null;
  final path = value.startsWith('$kVitrinImageOrigin/')
      ? value.substring(kVitrinImageOrigin.length)
      : value;
  return path.startsWith(_imageFolder) &&
          _imageName.hasMatch(path.substring(_imageFolder.length))
      ? path
      : null;
}

enum AdaImageType { jpeg, png, webp }

/// Type by the leading bytes, null when it is none of the three.
AdaImageType? adaImageType(List<int> bytes) {
  bool at(int offset, List<int> expected) {
    if (bytes.length < offset + expected.length) return false;
    for (var i = 0; i < expected.length; i++) {
      if (bytes[offset + i] != expected[i]) return false;
    }
    return true;
  }

  if (at(0, const [0xFF, 0xD8, 0xFF])) return AdaImageType.jpeg;
  if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return AdaImageType.png;
  }
  if (at(0, const [0x52, 0x49, 0x46, 0x46]) &&
      at(8, const [0x57, 0x45, 0x42, 0x50])) {
    return AdaImageType.webp;
  }
  return null;
}

String? _link(Object? value) =>
    value is String && isAdaFeedLink(value) ? value : null;

Uint8List? _thumb(Object? value) {
  if (value is! String || value.isEmpty || value.length > kAdaThumbMaxChars) {
    return null;
  }
  try {
    final bytes = base64Decode(value);
    if (bytes.length > kAdaThumbMaxBytes) return null;
    return adaImageType(bytes) == null ? null : bytes;
  } on FormatException {
    return null;
  }
}

// ---- Values

final _idForm = RegExp(r'^[a-z0-9-]+$');
final _colorForm = RegExp(r'^#[0-9A-Fa-f]{6}$');

String? _id(Object? value, int max) =>
    value is String && value.length <= max && _idForm.hasMatch(value)
        ? value
        : null;

int? _color(Object? value) => value is String && _colorForm.hasMatch(value)
    ? 0xFF000000 | int.parse(value.substring(1), radix: 16)
    : null;

/// Whether it is a sensible one is seen when it is drawn: that changes with the
/// clock. The limit, in the year 5138, keeps out milliseconds.
int? _time(Object? value) =>
    value is num && value > 0 && value < 1e11 ? value.toInt() : null;

String _label(Object? value) => _text(value, 12);

// Control characters, zero width and text direction marks, and halves of
// surrogate pairs, which cannot be drawn.
final _unwanted = RegExp(
    '[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u2028-\u202E\u2060-\u206F'
    '\uFEFF]'
    r'|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]');
final _spaces = RegExp(r'\s+');

/// Plain text in one line; empty when it is longer than [max].
String _text(Object? value, int max) {
  if (value is! String) return '';
  // Line breaks and tabs separate words, the rest simply goes.
  final text = value
      .replaceAll(_spaces, ' ')
      .replaceAll(_unwanted, '')
      .replaceAll(_spaces, ' ')
      .trim();
  return text.runes.length > max ? '' : text;
}
