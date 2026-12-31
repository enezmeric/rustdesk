// Draws every Adadesk screen with made-up data and fails on any layout error.
//
// With ADADESK_PREVIEW_DIR set, the pictures are also written there (2x):
//   ADADESK_PREVIEW_DIR=/some/dir flutter test test/adadesk/preview_test.dart

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/home_layout.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/theme.dart';
import 'package:flutter_hbb/adadesk/vitrin_images.dart';
import 'package:flutter_hbb/adadesk/widgets/buttons.dart';
import 'package:flutter_hbb/adadesk/widgets/connect_card.dart';
import 'package:flutter_hbb/adadesk/widgets/connection_request.dart';
import 'package:flutter_hbb/adadesk/widgets/info_card.dart';
import 'package:flutter_hbb/adadesk/widgets/kktc_wordmark.dart';
import 'package:flutter_hbb/adadesk/widgets/peers.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/segmented.dart';
import 'package:flutter_hbb/adadesk/widgets/session_end.dart';
import 'package:flutter_hbb/adadesk/widgets/title_bar.dart';
import 'package:flutter_hbb/adadesk/widgets/vitrin.dart';

import 'preview_data.dart';

final _previewDir = Platform.environment['ADADESK_PREVIEW_DIR'];
final _vitrin = parseAdaFeed(previewFeedJson)!.vitrin!;

/// With the pictures of the made-up brands.
late final VitrinImages _images;

Vitrin _parse(Map<String, Object?> vitrin) =>
    parseAdaFeed(jsonEncode({'s': 2, 'vitrin': vitrin}))!.vitrin!;

void _nothing() {}
void _open(String url) {}

Future<void> _loadFonts() async {
  final manrope = FontLoader('Manrope');
  for (final weight in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    manrope.addFont(rootBundle.load('assets/fonts/Manrope-$weight.ttf'));
  }
  await manrope.load();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
      .load();
}

/// Lays [child] out at [size], lets pictures decode, and saves the result.
Future<void> _shoot(
  WidgetTester tester,
  String name,
  Size size,
  Widget child, {
  Brightness brightness = Brightness.light,
}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = size * 2;
  addTearDown(tester.view.reset);
  final boundary = GlobalKey();
  // Tests draw shadows as solid shapes unless told otherwise.
  debugDisableShadows = false;
  await tester.pumpWidget(RepaintBoundary(
    key: boundary,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: adaThemeData(brightness),
      home: Material(
          color: brightness == Brightness.dark
              ? AdaColors.dark.page
              : AdaColors.light.page,
          child: child),
    ),
  ));
  // SVG parsing and picture decoding run outside the fake clock.
  for (var i = 0; i < 4; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull);
  final dir = _previewDir;
  debugDisableShadows = true;
  if (dir == null) return;
  await tester.runAsync(() async {
    final image = await (boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary)
        .toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Stands for the app's own title bar and window buttons.
class _TitleBar extends StatelessWidget {
  const _TitleBar();

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    final s = AdaStrings.current;
    return SizedBox(
      height: kAdaTitleBarHeight,
      child: Row(children: [
        const SizedBox(width: 16),
        const AdaTitleBrand(),
        const SizedBox(width: 20),
        AdaTitleTab(label: s.home, selected: true, onTap: _nothing),
        const SizedBox(width: 4),
        AdaTitleTab(
            label: s.settings,
            selected: false,
            onTap: _nothing,
            onClose: _nothing),
        const Spacer(),
        for (final icon in const [
          Icons.remove_rounded,
          Icons.crop_square_rounded,
          Icons.close_rounded
        ])
          SizedBox(width: 44, child: Icon(icon, size: 16, color: c.text2)),
      ]),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({
    super.key,
    this.vitrin,
    this.withVitrin = true,
    this.tab = '',
    this.showPassword = false,
    this.bare = false,
    this.showInstall = false,
    this.showUpdate = false,
    this.showSecurity = false,
    this.loading = false,
    this.number = '',
  });

  final Vitrin? vitrin;

  /// False for an answer without one, and for the organisation switch.
  final bool withVitrin;
  final String tab;
  final bool showPassword;

  /// First start: no connections, the setup card on show.
  final bool bare;
  final bool showInstall;
  final bool showUpdate;
  final bool showSecurity;
  final bool loading;
  final String number;

  @override
  Widget build(BuildContext context) {
    final s = AdaStrings.current;
    final vitrin = withVitrin ? this.vitrin ?? _vitrin : null;
    final panel = vitrin?.panel;
    final banner = vitrin?.banner;
    final brand = vitrin?.brand;
    final notice = vitrin?.notice;
    return Column(children: [
      const _TitleBar(),
      Expanded(
        child: AdaHomeLayout(
          seaPanel: AdaSeaPanel(
            number: '123 456 789',
            status: bare ? AdaStatus.offline : AdaStatus.ready,
            menu: AdaSeaIconButton(
                icon: Icons.more_vert_rounded,
                tooltip: s.more,
                onTap: _nothing),
            password: showPassword
                ? const AdaPasswordRow(
                    password: 'k7m2qx', onRefresh: _nothing, onEdit: _nothing)
                : null,
          ),
          infoCard: showSecurity
              ? AdaInfoCard.security(version: '1.5.5.3', onDownload: _nothing)
              : notice != null
                  ? AdaInfoCard.notice(notice, onOpen: _open, onClose: _nothing)
                  : bare || showInstall
                      ? AdaInfoCard.install(onInstall: _nothing)
                      : showUpdate
                          ? AdaInfoCard.update(
                              version: '1.5.5.3', onDownload: _nothing)
                          : null,
          center: AdaHomeCenter(
            connect: AdaConnectCard(
              field: _Field(text: number),
              onConnect: number.isEmpty ? null : _nothing,
              onMore: (_) {},
            ),
            peers: AdaPeersSection(
              actions: [
                AdaIconButton(
                    icon: Icons.search_rounded,
                    tooltip: s.search,
                    onTap: _nothing),
                AdaIconButton(
                    icon: Icons.grid_view_rounded,
                    tooltip: s.view,
                    onTap: _nothing),
              ],
              tabs: AdaSegmented<int>(
                expand: false,
                outlined: true,
                segments: [
                  AdaSegment(0, s.recent),
                  AdaSegment(1, s.favorites),
                  AdaSegment(2, s.discovered),
                ],
                selected: 0,
                onChanged: (_) {},
              ),
              child: bare
                  ? const AdaPeersEmpty()
                  : AdaPeerGrid(children: [
                      for (final p in previewPeers) _peer(p),
                    ]),
            ),
          ),
          panel: loading
              ? (_) => const VitrinPanelSkeleton()
              : panel == null
                  ? null
                  : (_) => VitrinPanelCard(
                      panel: panel,
                      brand: brand,
                      images: _images,
                      tab: tab,
                      onTabChanged: (_) {},
                      choiceOf: (_) => '',
                      onChoice: (_, __) {},
                      onOpen: _open),
          banner: isVitrinBannerReady(banner, _images)
              ? (_) => VitrinBannerCard(
                  banner: banner!, brand: brand, images: _images, onOpen: _open)
              : null,
          smallCard: panel == null || !panel.hasSummary
              ? null
              : (_, compact) => VitrinSmallCard(
                  panel: panel,
                  brand: brand,
                  images: _images,
                  onOpen: _open,
                  compact: compact),
        ),
      ),
    ]);
  }
}

Widget _peer(PreviewPeer p,
        {bool hover = false, bool selected = false, bool focused = false}) =>
    AdaPeerCard(
      name: p.name,
      number: p.number,
      platformAsset: 'assets/${p.platform}.svg',
      online: p.online,
      selected: selected,
      focused: focused,
      previewHover: hover,
      trailing: AdaIconButton(
          icon: Icons.more_vert_rounded,
          tooltip: AdaStrings.current.more,
          onTap: _nothing,
          size: 28),
    );

class _Field extends StatefulWidget {
  const _Field({this.text = '', this.focused = false, this.enabled = true});

  final String text;
  final bool focused;
  final bool enabled;

  @override
  State<_Field> createState() => _FieldState();
}

class _FieldState extends State<_Field> {
  late final _controller = TextEditingController(text: widget.text);
  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdaNumberField(
      controller: _controller,
      focusNode: _focus,
      enabled: widget.enabled,
      previewFocused: widget.focused);
}

/// The connection window at its real size, with a stand-in for the app's own
/// permission buttons.
class _ConnectionWindow extends StatelessWidget {
  const _ConnectionWindow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    return Container(
      width: 300,
      height: 490,
      foregroundDecoration: BoxDecoration(border: Border.all(color: c.line)),
      color: c.page,
      child: child,
    );
  }
}

Widget _request(BuildContext context) {
  final c = AdaColors.of(context);
  return Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdaRequestHeader(
            name: 'İpek Şahinoğlu',
            number: '905 117 264',
            status: Text('Bağlanmak istiyor')),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: c.cardDecoration(AdaRadius.card),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('İzinler', style: adaText(14, 800, c.text)),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final icon in const [
                  Icons.keyboard_rounded,
                  Icons.assignment_rounded,
                  Icons.volume_up_rounded,
                  Icons.upload_file_rounded,
                  Icons.restart_alt_rounded,
                  Icons.videocam_rounded,
                ])
                  AdaIconBox(icon: icon, size: 48),
              ]),
            ],
          ),
        ),
        const Spacer(),
        const AdaRequestButtons(onReject: _nothing, onAccept: _nothing),
      ],
    ),
  );
}

class _Gallery extends StatelessWidget {
  const _Gallery({super.key});

  static const _states = <(String, Set<WidgetState>)>[
    ('Olağan', {}),
    ('Üstünde', {WidgetState.hovered}),
    ('Odakta', {WidgetState.focused}),
    ('Devre dışı', {WidgetState.disabled}),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AdaColors.of(context);
    Widget label(String text) => Text(text, style: adaText(12, 600, c.text2));
    Widget row(String title, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(children: [
            SizedBox(width: 130, child: label(title)),
            ...children,
          ]),
        );
    Widget cell(double width, Widget child) => SizedBox(
        width: width,
        child: Align(alignment: Alignment.centerLeft, child: child));
    Widget buttons(String title, AdaButtonKind kind, String text) => row(
          title,
          [
            for (final (_, states) in _states)
              cell(
                  195,
                  AdaButton(
                      label: text,
                      kind: kind,
                      onTap: _nothing,
                      previewStates: states)),
          ],
        );
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          row('', [
            for (final (name, _) in _states) cell(195, label(name)),
          ]),
          buttons('Ana düğme', AdaButtonKind.primary, 'Kabul et'),
          buttons('İkincil düğme', AdaButtonKind.secondary, 'Kapat'),
          buttons('Reddet', AdaButtonKind.danger, 'Reddet'),
          buttons(
              'Bağlantıyı kes', AdaButtonKind.dangerFilled, 'Bağlantıyı kes'),
          buttons('Vitrin düğmesi', AdaButtonKind.vitrin, 'Tümünü gör'),
          row('Bağlan', [
            for (final (_, states) in _states)
              cell(
                  195,
                  AdaConnectButton(
                      onConnect: _nothing,
                      onMore: (_) {},
                      previewStates: states)),
          ]),
          row('Girdi', const [
            SizedBox(width: 180, child: _Field()),
            SizedBox(width: 15),
            SizedBox(width: 220, child: _Field(text: '123 456 789')),
            SizedBox(width: 15),
            SizedBox(width: 210, child: _Field(text: '123 456', focused: true)),
            SizedBox(width: 15),
            SizedBox(width: 125, child: _Field(enabled: false)),
          ]),
          row('Bölmeli seçici', [
            SizedBox(
              width: 288,
              child: AdaSegmented<int>(
                segments: const [
                  AdaSegment(0, 'Haberler'),
                  AdaSegment(1, 'İlanlar')
                ],
                selected: 0,
                onChanged: (_) {},
              ),
            ),
            const SizedBox(width: 24),
            AdaSegmented<int>(
              expand: false,
              outlined: true,
              segments: const [
                AdaSegment(0, 'Son oturumlar'),
                AdaSegment(1, 'Sık kullanılanlar'),
              ],
              selected: 1,
              previewStates: const {
                1: {WidgetState.focused}
              },
              onChanged: (_) {},
            ),
          ]),
          row('Bilgisayar kartı', [
            for (var i = 1; i < 4; i++) ...[
              SizedBox(
                  width: 245,
                  height: AdaPeerGrid.cardHeight,
                  child: _peer(previewPeers[i],
                      hover: i == 1, selected: i == 2, focused: i == 3)),
              const SizedBox(width: 14),
            ],
          ]),
          row('İpucu', [
            const _OpenTooltip(),
            const SizedBox(width: 90),
            Checkbox(value: true, onChanged: (_) {}),
            Checkbox(value: false, onChanged: (_) {}),
            Switch(value: true, onChanged: (_) {}),
            Switch(value: false, onChanged: (_) {}),
            const SizedBox(width: 24),
            ElevatedButton(onPressed: _nothing, child: const Text('Tamam')),
            const SizedBox(width: 10),
            OutlinedButton(onPressed: _nothing, child: const Text('Vazgeç')),
            const SizedBox(width: 10),
            TextButton(onPressed: _nothing, child: const Text('Yardım')),
          ]),
          const SizedBox(height: 26),
          row('KKTC.co yazısı', const [
            KktcText(after: "'dan", fontSize: 24),
            SizedBox(width: 32),
            KktcText(after: "'ya git", fontSize: 24),
            SizedBox(width: 32),
            KktcText(after: "'nun bir ürünüdür", fontSize: 24),
          ]),
          row('Yazı ağırlıkları', [
            for (final weight in const [500, 600, 700, 800]) ...[
              Text('İğne ışık $weight', style: adaText(18, weight, c.text)),
              const SizedBox(width: 26),
            ],
          ]),
        ],
      ),
    );
  }
}

class _OpenTooltip extends StatefulWidget {
  const _OpenTooltip();

  @override
  State<_OpenTooltip> createState() => _OpenTooltipState();
}

class _OpenTooltipState extends State<_OpenTooltip> {
  final _key = GlobalKey<TooltipState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _key.currentState!.ensureTooltipVisible());
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        key: _key,
        message: AdaStrings.current.openInBrowser,
        verticalOffset: 16,
        showDuration: const Duration(days: 1),
        child: Icon(Icons.open_in_new_rounded,
            size: 18, color: AdaColors.of(context).text2),
      );
}

void main() {
  const normal = Size(1180, 740);

  setUpAll(() async {
    AdaStrings.current = AdaStrings.tr;
    await _loadFonts();
    _images = VitrinImages(
        isEnabled: () => true,
        newClient: () => MockClient((request) async =>
            http.Response.bytes(previewImages[request.url.path]!, 200)));
    await _images.want(previewImages.keys.toSet());
  });

  testWidgets('main window, light', (tester) async {
    await _shoot(tester, 'ana-acik-1180x740', normal,
        const _Home(number: '148 302 577'));
    await _shoot(tester, 'ana-acik-960x640', const Size(960, 640),
        const _Home(number: '148 302 577'));
    await _shoot(tester, 'ana-acik-800x560', const Size(800, 560),
        const _Home(number: '148 302 577'));
  });

  testWidgets('main window, dark', (tester) async {
    await _shoot(
        tester, 'ana-koyu-1180x740', normal, const _Home(number: '148 302 577'),
        brightness: Brightness.dark);
    await _shoot(tester, 'ana-koyu-960x640', const Size(960, 640),
        const _Home(number: '148 302 577', showUpdate: true),
        brightness: Brightness.dark);
    await _shoot(tester, 'ana-ilanlar-koyu-1180x740', normal,
        const _Home(tab: 'İlanlar'),
        brightness: Brightness.dark);
  });

  testWidgets('main window without feed and connections', (tester) async {
    await _shoot(tester, 'ana-bos-1180x740', normal,
        const _Home(withVitrin: false, bare: true));
    await _shoot(tester, 'ana-bos-koyu-1180x740', normal,
        const _Home(withVitrin: false, bare: true),
        brightness: Brightness.dark);
  });

  testWidgets('left column: a scroll bar only when it does not fit',
      (tester) async {
    double hidden() => tester
        .state<ScrollableState>(find.descendant(
            of: find.byWidgetPredicate(
                (w) => w is Scrollbar && w.thumbVisibility == true),
            matching: find.byType(Scrollable)))
        .position
        .maxScrollExtent;
    const small = Size(800, 560);
    await _shoot(tester, 'ana-kurulum-800x560', small,
        const _Home(number: '148 302 577', showInstall: true));
    expect(hidden(), 0);
    // The smallest window still shows everything, in short.
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      await _shoot(tester, 'ana-kurulum-parola-$name-800x560', small,
          const _Home(showInstall: true, showPassword: true),
          brightness: brightness);
      expect(hidden(), 0);
      final card =
          find.byWidgetPredicate((w) => w is VitrinSmallCard && w.compact);
      expect(tester.getBottomLeft(card).dy, lessThanOrEqualTo(560 - 16));
    }
    // Lower than the window may become.
    await _shoot(tester, 'ek-cok-alcak-800x480', const Size(800, 480),
        const _Home(showInstall: true, showPassword: true));
    expect(hidden(), greaterThan(0));
    // The sizes of the design have room for the password row and a card.
    await _shoot(tester, 'ana-kurulum-1180x740', normal,
        const _Home(showPassword: true, showInstall: true));
    expect(hidden(), 0);
    await _shoot(tester, 'ana-kurulum-960x640', const Size(960, 640),
        const _Home(showInstall: true));
    expect(hidden(), 0);
  });

  testWidgets('main window while the first feed is on its way', (tester) async {
    await _shoot(tester, 'ek-yukleniyor-1180x740', normal,
        const _Home(withVitrin: false, loading: true));
    await _shoot(tester, 'ek-yukleniyor-koyu-1180x740', normal,
        const _Home(withVitrin: false, loading: true),
        brightness: Brightness.dark);
  });

  testWidgets('organisation switch off shows nothing of KKTC.co',
      (tester) async {
    await _shoot(tester, 'ana-kurum-1180x740', normal,
        const _Home(withVitrin: false, number: '148 302 577'));
    await _shoot(tester, 'ana-kurum-koyu-1180x740', normal,
        const _Home(withVitrin: false, number: '148 302 577'),
        brightness: Brightness.dark);
    expect(find.byType(VitrinPanelCard), findsNothing);
    expect(find.byType(VitrinBannerCard), findsNothing);
    expect(find.byType(VitrinSmallCard), findsNothing);
    expect(find.byType(KktcMark), findsNothing);
  });

  testWidgets('ads tab and password row', (tester) async {
    await _shoot(tester, 'ana-ilanlar-1180x740', normal,
        const _Home(tab: 'İlanlar', showPassword: true));
  });

  testWidgets('session end', (tester) async {
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      await _shoot(
          tester,
          'oturum-sonu-$name',
          const Size(900, 600),
          AdaSessionEnd(
              duration: const Duration(minutes: 12, seconds: 20),
              vitrin: _vitrin,
              images: _images,
              onClose: _nothing,
              onOpen: _open),
          brightness: brightness);
    }
  });

  testWidgets('connection window', (tester) async {
    for (final (name, brightness) in const [
      ('baglanti-penceresi', Brightness.light),
      ('baglanti-penceresi-koyu', Brightness.dark)
    ]) {
      await _shoot(
        tester,
        name,
        const Size(664, 530),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            const _ConnectionWindow(child: Builder(builder: _request)),
            const SizedBox(width: 24),
            _ConnectionWindow(
              child: AdaSessionEnd(
                  duration: const Duration(seconds: 40),
                  vitrin: _vitrin,
                  images: _images,
                  onClose: _nothing,
                  onOpen: _open,
                  compact: true),
            ),
          ]),
        ),
        brightness: brightness,
      );
    }
  });

  // section 9 of vitrin.md
  testWidgets('kinds of vitrin', (tester) async {
    expect(_images[previewBannerPath], isNotNull);
    expect(_images[previewLogoPath], isNotNull);
    expect(_images[previewTabPath], isNotNull);
    expect(_images[previewPosterPath], isNotNull);
    final other = _parse(otherVitrin);
    final banner = _parse(bannerVitrin);
    final notice = _parse(noticeVitrin);
    for (final (name, home) in [
      ('kktc', const _Home()),
      ('baska-marka', _Home(vitrin: other)),
      ('yalniz-afis', _Home(vitrin: banner)),
      ('bildirim', _Home(vitrin: notice)),
      ('bos', const _Home(withVitrin: false)),
      ('guvenlik', const _Home(showSecurity: true)),
    ]) {
      await _shoot(tester, 'vitrin-$name', normal, home);
      if (name == 'kktc' || name == 'baska-marka') {
        await _shoot(tester, 'vitrin-$name-koyu', normal, home,
            brightness: Brightness.dark);
      }
    }
    await _shoot(tester, 'vitrin-baska-marka-960x640', const Size(960, 640),
        _Home(vitrin: other));
    await _shoot(tester, 'vitrin-bildirim-800x560', const Size(800, 560),
        _Home(vitrin: notice, showPassword: true));
    for (final (name, vitrin) in [
      ('afisli', other),
      ('bos', null),
    ]) {
      await _shoot(
        tester,
        'vitrin-oturum-sonu-$name',
        const Size(900, 640),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Expanded(
              child: AdaSessionEnd(
                  duration: const Duration(minutes: 12, seconds: 20),
                  vitrin: vitrin,
                  images: _images,
                  onClose: _nothing,
                  onOpen: _open),
            ),
            const SizedBox(width: 20),
            _ConnectionWindow(
              child: AdaSessionEnd(
                  duration: const Duration(seconds: 40),
                  vitrin: vitrin,
                  images: _images,
                  onClose: _nothing,
                  onOpen: _open,
                  compact: true),
            ),
          ]),
        ),
      );
    }
  });

  testWidgets('pictures and labels', (tester) async {
    vitrinNow = () => previewNow;
    addTearDown(() => vitrinNow = DateTime.now);
    final tab = _parse(pictureTabVitrin);
    final poster = _parse(posterVitrin);
    final label = _parse(labelVitrin);
    for (final (name, v) in [
      ('resim-sekmesi', tab),
      ('resimli-afis-metinsiz', poster),
      ('etiket', label),
    ]) {
      final home = _Home(vitrin: v);
      await _shoot(tester, 'vitrin-$name', normal, home);
      await _shoot(tester, 'ek-vitrin-$name-koyu', normal, home,
          brightness: Brightness.dark);
      await _shoot(
          tester, 'ek-vitrin-$name-960x640', const Size(960, 640), home);
      await _shoot(
          tester, 'ek-vitrin-$name-1120x560', const Size(1120, 560), home);
      await _shoot(
        tester,
        'ek-vitrin-$name-sonu',
        const Size(900, 640),
        Row(children: [
          Expanded(
            child: AdaSessionEnd(
                duration: const Duration(minutes: 12),
                vitrin: v,
                images: _images,
                onClose: _nothing,
                onOpen: _open),
          ),
          _ConnectionWindow(
            child: AdaSessionEnd(
                duration: const Duration(seconds: 40),
                vitrin: v,
                images: _images,
                onClose: _nothing,
                onOpen: _open,
                compact: true),
          ),
        ]),
      );
    }
    await _shoot(tester, 'ek-vitrin-etiket-ilanlar', normal,
        _Home(vitrin: label, tab: 'İlanlar'));
    // Only pictures: nothing for the small card but the button.
    final alone = _parse({
      'panel': {
        'sekmeler': [
          {'ad': 'x', 'resim': previewTabPath, 'u': kAdaKktcUrl}
        ],
      },
      'bitis': {'acik': true}
    });
    await _shoot(tester, 'ek-vitrin-yalniz-resim-800', const Size(800, 560),
        _Home(vitrin: alone));
    expect(find.byType(VitrinSmallCard), findsNothing);
    await _shoot(
        tester,
        'ek-vitrin-yalniz-resim-sonu',
        const Size(600, 400),
        AdaSessionEnd(
            duration: const Duration(minutes: 12),
            vitrin: alone,
            images: _images,
            onClose: _nothing,
            onOpen: _open));
    expect(find.byType(VitrinBrandLine), findsNothing);
  });

  // The lowest wide window has room for a banner with a picture and text.
  testWidgets('a banner with a picture in a low window', (tester) async {
    await _shoot(tester, 'ek-vitrin-baska-marka-1120x560',
        const Size(1120, 560), _Home(vitrin: _parse(otherVitrin)));
    final scroll = tester.state<ScrollableState>(find.descendant(
        of: find.byWidgetPredicate(
            (w) => w is Scrollbar && w.thumbVisibility == true),
        matching: find.byType(Scrollable)));
    expect(scroll.position.maxScrollExtent, 0);
  });

  // Every text as long as the server may make it.
  testWidgets('longest texts at every width', (tester) async {
    String t(int n) => List.filled(n, 'Wğ şı').join().substring(0, n - 1) + 'n';
    const url = kAdaKktcUrl;
    final button = {'ad': t(24), 'u': url, 'renk': '#FFFF00'};
    final banner = {
      'b': t(40),
      'a': t(110),
      'dugme': button,
      'etiket': 'W' * 12
    };
    final full = {...banner, 'resim': previewBannerPath};
    final longest = _parse({
      'marka': {'ad': t(24), 'ek': t(12)},
      'panel': {
        'kutular': [
          {'e': t(18), 'd': t(14)},
          {
            'k': 'x',
            'e': t(18),
            'vars': 'a',
            'sec': [
              for (final k in ['a', 'b']) {'k': k, 'ad': t(18), 'd': t(14)}
            ]
          },
        ],
        'sekmeler': [
          for (var i = 0; i < 3; i++)
            {
              'ad': '$i${t(15)}',
              'vurgu': i == 1,
              'ogeler': [
                for (var j = 0; j < 6; j++)
                  {'b': t(120), 'a': t(40), 'u': url, 'etiket': 'W' * 12}
              ]
            }
        ],
        'dugme': button,
      },
      'afis': banner,
      'bitis': {'acik': true},
      'bildirim': {'id': 'x', 'b': t(60), 'a': t(160), 'dugme': button},
    });
    Vitrin withBanner(Map<String, Object?> banner) => _parse({
          'marka': {'ad': t(24)},
          'afis': banner,
          'bitis': {'acik': true, 'afis': banner}
        });
    for (final width in const [800.0, 960.0, 1180.0]) {
      await _shoot(tester, 'ek-vitrin-uzun-${width.round()}',
          Size(width, width < 900 ? 560 : 640), _Home(vitrin: longest));
    }
    await _shoot(tester, 'ek-vitrin-uzun-resimli', normal,
        _Home(vitrin: withBanner(full)));
    for (final (name, v) in [
      ('', longest),
      ('-afis', withBanner(banner)),
      ('-resimli', withBanner(full))
    ]) {
      await _shoot(
          tester,
          'ek-vitrin-uzun-sonu$name',
          const Size(300, 490),
          AdaSessionEnd(
              duration: const Duration(seconds: 40),
              vitrin: v,
              images: _images,
              onClose: _nothing,
              onOpen: _open,
              compact: true));
    }
  });

  testWidgets('components', (tester) async {
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      await _shoot(tester, 'bilesenler-$name', const Size(980, 860),
          _Gallery(key: ValueKey(name)),
          brightness: brightness);
    }
  });

  testWidgets('no overflow in English and at odd widths', (tester) async {
    AdaStrings.current = AdaStrings.en;
    addTearDown(() => AdaStrings.current = AdaStrings.tr);
    for (final width in const [800.0, 899.0, 900.0, 1119.0, 1120.0, 1600.0]) {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 560);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: adaThemeData(Brightness.light),
        home: Material(
            child: _Home(
                key: ValueKey(width),
                showPassword: true,
                number: '1 234 567 890')),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'width $width');
      final wide = width >= 1120;
      expect(
          find.byType(VitrinPanelCard), wide ? findsOneWidget : findsNothing);
      expect(
          find.byType(VitrinBannerCard), wide ? findsOneWidget : findsNothing);
      // Both sizes are laid out, one is shown.
      expect(
          find.byType(VitrinSmallCard), wide ? findsNothing : findsNWidgets(2));
      expect(find.byType(VitrinSmallCard).hitTestable(),
          wide ? findsNothing : findsOneWidget);
      expect(tester.getSize(find.byType(AdaSeaPanel)).width,
          width < 900 ? 260 : 300);
    }
  });
}
