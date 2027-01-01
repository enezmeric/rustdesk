import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/links.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/theme.dart';
import 'package:flutter_hbb/adadesk/widgets/about.dart';
import 'package:flutter_hbb/adadesk/vitrin_images.dart';
import 'package:flutter_hbb/adadesk/widgets/buttons.dart';
import 'package:flutter_hbb/adadesk/widgets/connect_card.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/still_image.dart';
import 'package:flutter_hbb/adadesk/widgets/vitrin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;

import 'preview_data.dart';

Widget _app(Widget child, {double width = 500}) => MaterialApp(
      theme: adaThemeData(Brightness.light),
      home: Material(
          child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: width, child: child))),
    );

final _noImages = VitrinImages(
    isEnabled: () => false, newClient: () => throw StateError('no request'));

Widget _panel(VitrinPanel panel, {void Function(String)? onOpen}) =>
    VitrinPanelCard(panel: panel, images: _noImages, onOpen: onOpen ?? (_) {});

Widget _boxes(VitrinPanel panel,
        {String Function(String)? choiceOf,
        void Function(String, String)? onChoice,
        void Function(String)? onOpen}) =>
    VitrinBoxesCard(
        panel: panel,
        brand: const VitrinBrand(name: 'Marka'),
        images: _noImages,
        choiceOf: choiceOf ?? (_) => '',
        onChoice: onChoice ?? (_, __) {},
        onOpen: onOpen ?? (_) {});

void main() {
  setUp(() => AdaStrings.current = AdaStrings.tr);

  testWidgets('copying the number and the invitation', (tester) async {
    final copied = <String>[];
    await tester.pumpWidget(_app(
        AdaSeaPanel(
            number: '123 456 789',
            status: AdaStatus.ready,
            onCopy: (text) async => copied.add(text)),
        width: 300));
    await tester.tap(find.text('123 456 789'));
    await tester.pumpAndSettle();
    expect(find.text('Kopyalandı'), findsOneWidget);
    expect(find.text('Kopyala'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Kopyalandı'), findsNothing);
    expect(find.text('Kopyala'), findsOneWidget);
    await tester.tap(find.text('Davet metni'));
    await tester.pumpAndSettle();
    expect(find.text('Kopyalandı'), findsOneWidget);
    expect(find.text('Davet metni'), findsNothing);
    expect(find.text('Kopyala'), findsOneWidget);
    expect(copied, ['123456789', AdaStrings.tr.invitation('123 456 789')]);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('the status beside an installed copy', (tester) async {
    for (final (strings, text) in const [
      (AdaStrings.tr, 'Kurulu sürüm çalışıyor'),
      (AdaStrings.en, 'Installed copy is running'),
    ]) {
      AdaStrings.current = strings;
      await tester.pumpWidget(_app(
          AdaSeaPanel(
              key: ValueKey(text),
              number: '123 456 789',
              status: AdaStatus.installedRuns),
          width: 260));
      expect(tester.takeException(), isNull);
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('about: a fixed year, the legal pages in the language shown',
      (tester) async {
    for (final (strings, terms, privacy) in const [
      (
        AdaStrings.tr,
        'https://adadesk.kktc.co/kullanim-sartlari',
        'https://adadesk.kktc.co/gizlilik'
      ),
      (
        AdaStrings.en,
        'https://adadesk.kktc.co/terms',
        'https://adadesk.kktc.co/privacy'
      ),
    ]) {
      AdaStrings.current = strings;
      expect(isAdaUrlAllowed(terms), isTrue);
      expect(isAdaUrlAllowed(privacy), isTrue);
      final opened = <String>[];
      await tester
          .pumpWidget(_app(AdaAbout(key: ValueKey(terms), onOpen: opened.add)));
      await tester.tap(find.text(strings.terms));
      await tester.tap(find.text(strings.privacy));
      expect(opened, [terms, privacy]);
      expect(find.textContaining('Copyright © 2026 Purslane'), findsOneWidget);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('type, Enter, clear; the button works from the keyboard',
      (tester) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    final events = <String>[];
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => AdaConnectCard(
        field: AdaNumberField(
          controller: controller,
          focusNode: focus,
          onChanged: (v) => setState(() {}),
          onSubmitted: (v) => events.add('enter $v'),
        ),
        onConnect: controller.text.isEmpty ? null : () => events.add('connect'),
        onMore: (_) => events.add('more'),
      ),
    )));
    await tester.tap(find.text('Bağlan'));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    expect(events, isEmpty);

    await tester.enterText(find.byType(TextField), '123');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bağlan'));
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded));
    expect(events, ['enter 123', 'connect', 'more']);

    // Tab from the field: clear, then "Bağlan".
    events.clear();
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(events, ['connect']);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('panel: both lists, their links, and an undecodable picture',
      (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 900);
    addTearDown(tester.view.reset);
    final panel = parseAdaFeed(previewFeedJson)!.vitrin!.panel!;
    final opened = <String>[];
    await tester
        .pumpWidget(_app(_panel(panel, onOpen: opened.add), width: 320));
    await tester.pumpAndSettle();
    expect(find.text('Haberler'), findsOneWidget);
    expect(find.text('İlanlar'), findsOneWidget);
    expect(find.byType(VitrinRow), findsNWidgets(10));
    final links = find.widgetWithText(AdaTextLink, 'Tümünü gör');
    expect(links, findsNWidgets(2));
    await tester.tap(find.text('Işık festivali bu akşam'));
    await tester.tap(links.first);
    await tester.tap(links.last);
    await tester.tap(find.byType(VitrinMainButton));
    expect(opened, [
      panel.tabs.first.items[3].url,
      '${kAdaLinkPrefix}t/haberler?k=uygulama',
      '${kAdaLinkPrefix}t/ilanlar?k=uygulama',
      kAdaKktcUrl,
    ]);

    // Without an address of its own a list falls back on the button; no more
    // than five are drawn.
    opened.clear();
    const item = VitrinItem(title: 'x', url: '${kAdaLinkPrefix}v/x');
    await tester.pumpWidget(_app(
        _panel(
            VitrinPanel(
                tabs: [VitrinTab(name: 'Liste', items: List.filled(6, item))],
                button: const VitrinButton(
                    label: "KKTC.co'ya git", url: kAdaKktcUrl)),
            onOpen: opened.add),
        width: 320));
    await tester.pumpAndSettle();
    expect(find.byType(VitrinRow), findsNWidgets(5));
    expect(find.text("KKTC.co'ya git"), findsOneWidget);
    await tester.tap(find.text('Tümünü gör'));
    expect(opened, [kAdaKktcUrl]);

    await tester.pumpWidget(_app(
        VitrinRow(
            item: VitrinItem(
                title: 'x',
                url: kAdaKktcUrl,
                thumb:
                    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4])),
            strong: true),
        width: 320));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
  });

  test('panel: whole rows only, two to five of each list', () {
    for (var height = 200.0; height < 1200; height += 7) {
      for (final lists in const [
        [true],
        [true, true],
        [true, true, true],
        [false],
        [false, true],
        [true, false, true],
      ]) {
        final fit = vitrinPanelFit(height: height, rowHeight: 64, lists: lists);
        final shown = lists.take(fit.sections);
        final listCount = shown.where((isList) => isList).length;
        final used = fit.sections * 30 +
            (fit.sections - 1) * 10 +
            listCount * fit.rows * fit.rowHeight +
            (fit.sections - listCount) * fit.pictureHeight;
        expect(used, lessThanOrEqualTo(height + 0.01),
            reason: '$height $lists');
        if (listCount > 0) expect(fit.rows, inInclusiveRange(2, 5));
        expect(fit.rowHeight, inInclusiveRange(64, 64 * 1.3));
      }
    }
  });

  testWidgets('one list, no address for all of it; the sign for a video',
      (tester) async {
    const panel = VitrinPanel(tabs: [
      VitrinTab(name: 'Videolar', strong: false, items: [
        VitrinItem(title: 'Masa', url: kAdaKktcUrl, info: '5 dk', play: true)
      ])
    ]);
    await tester.pumpWidget(
        _app(SizedBox(height: 500, child: _panel(panel)), width: 320));
    await tester.pumpAndSettle();
    expect(find.text('Masa'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(find.text('Videolar'), findsOneWidget);
    expect(find.text('Tümünü gör'), findsNothing);
    expect(find.byType(VitrinMainButton), findsNothing);
  });

  testWidgets('a box with a choice, by mouse and by keyboard', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    final panel = parseAdaFeed(previewFeedJson)!.vitrin!.panel!;
    final opened = <String>[];
    var chosen = 'gone';
    await tester.pumpWidget(_app(
        StatefulBuilder(
            builder: (context, setState) => _boxes(panel,
                onOpen: opened.add,
                choiceOf: (box) => box == 'hava' ? chosen : '',
                onChoice: (box, option) {
                  expect(box, 'hava');
                  setState(() => chosen = option);
                })),
        width: 320));
    await tester.pumpAndSettle();
    expect(find.text('Hava, Lefkoşa'), findsOneWidget);
    expect(find.text('15°C'), findsOneWidget);
    await tester.tap(find.text('Hava, Lefkoşa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gazimağusa'));
    await tester.pumpAndSettle();
    expect(chosen, 'gazimagusa');
    expect(find.text('Hava, Gazimağusa'), findsOneWidget);
    expect(find.text('16°C'), findsOneWidget);

    // Site, three boxes, the box.
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Girne'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen, 'girne');
    // The focus is back; Escape chooses nothing.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('Lefke'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Lefke'), findsNothing);
    expect(chosen, 'girne');
    expect(opened, isEmpty);
  });

  test('text on the colours of the server can be read', () {
    for (var i = 0; i < 0x1000; i += 37) {
      final color = Color(0xFF000000 |
          ((i >> 8) * 0x11 << 16) |
          (((i >> 4) & 15) * 0x11 << 8) |
          ((i & 15) * 0x11));
      final style = adaVitrinButtonStyle(AdaColors.light, color: color);
      for (final states in [
        <WidgetState>{},
        {WidgetState.hovered}
      ]) {
        final fill = style.backgroundColor!.resolve(states)!;
        final ink = style.foregroundColor!.resolve(states)!;
        expect(adaContrast(ink, fill), greaterThanOrEqualTo(3),
            reason: '$color $states');
        expect(ink == Colors.white, adaContrast(Colors.white, color) >= 3,
            reason: '$color $states');
        if (states.isEmpty) expect(fill, color);
      }
    }
    expect(adaVitrinButtonStyle(AdaColors.light).backgroundColor!.resolve({}),
        AdaBrand.turuncu);
    // The same orange when the server asks for it.
    expect(adaButtonInkOn(AdaBrand.turuncu), Colors.white);
    // Just on both sides of 3.
    expect(adaButtonInkOn(const Color(0xFF949494)), Colors.white);
    expect(adaButtonInkOn(const Color(0xFF959595)), AdaBrand.gece);
    // The ground of a banner keeps 4,5.
    expect(adaInkOn(AdaBrand.turuncu), AdaBrand.gece);
    expect(adaInkOn(const Color(0xFFFFFF00)), AdaBrand.gece);
    expect(adaInkOn(const Color(0xFF000080)), Colors.white);
  });

  test('how long ago', () {
    final now = DateTime(2026, 12, 31, 14, 30);
    String ago(Duration passed, {DateTime? at, AdaStrings s = AdaStrings.tr}) =>
        s.timeAgo((at ?? now).subtract(passed).millisecondsSinceEpoch ~/ 1000,
            at ?? now);
    for (final (passed, tr, en) in const [
      (Duration(minutes: -6), '', ''),
      (Duration(minutes: -5), 'az önce', 'just now'),
      (Duration.zero, 'az önce', 'just now'),
      (Duration(seconds: 59), 'az önce', 'just now'),
      (Duration(seconds: 60), '1 dk önce', '1 min ago'),
      (Duration(minutes: 59, seconds: 59), '59 dk önce', '59 min ago'),
      (Duration(hours: 1), '1 saat önce', '1 hour ago'),
      (Duration(hours: 14, minutes: 30), '14 saat önce', '14 hours ago'),
      (Duration(hours: 14, minutes: 31), 'dün', 'yesterday'),
      (Duration(hours: 38, minutes: 30), 'dün', 'yesterday'),
      (Duration(hours: 38, minutes: 31), '29 Aralık', '29 December'),
      (Duration(days: 300), '6 Mart', '6 March'),
      (Duration(days: 3653), '30 Aralık', '30 December'),
      (Duration(days: 3654), '', ''),
    ]) {
      expect(ago(passed), tr, reason: '$passed');
      expect(ago(passed, s: AdaStrings.en), en, reason: '$passed');
    }
    // Minutes go on over midnight, hours do not.
    final early = DateTime(2027, 1, 1, 0, 20);
    expect(ago(const Duration(minutes: 40), at: early), '40 dk önce');
    expect(ago(const Duration(minutes: 90), at: early), 'dün');
  });

  testWidgets('the time under a title goes on by itself', (tester) async {
    var now = DateTime(2026, 12, 31, 14, 30);
    vitrinNow = () => now;
    addTearDown(() => vitrinNow = DateTime.now);
    final z = now.millisecondsSinceEpoch ~/ 1000;
    VitrinItem item({int? time}) =>
        VitrinItem(title: 'x', url: kAdaKktcUrl, info: 'yazı', time: time);
    Future<void> show(int? time) => tester.pumpWidget(_app(Column(children: [
          VitrinRow(item: item(time: time), strong: false),
          VitrinTitleList(highlights: [(item: item(time: time), strong: true)]),
        ])));
    Future<void> pass(Duration time) async {
      now = now.add(time);
      await tester.pump(time);
    }

    await show(z);
    expect(find.text('az önce'), findsOneWidget);
    expect(find.text(' · az önce'), findsOneWidget);
    expect(find.text('yazı'), findsNothing);
    await pass(const Duration(minutes: 1));
    expect(find.text('1 dk önce'), findsOneWidget);
    expect(find.text(' · 1 dk önce'), findsOneWidget);
    await pass(const Duration(minutes: 1));
    expect(find.text('2 dk önce'), findsOneWidget);
    // Another entry in the same place; one from the future; none.
    await show(z - 3600);
    expect(find.text('1 saat önce'), findsOneWidget);
    await show(z + 3600);
    expect(find.text('yazı'), findsOneWidget);
    await show(null);
    expect(find.text('yazı'), findsOneWidget);
    await show(z);
    // The test fails if a timer outlives this.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('labels', (tester) async {
    for (final brightness in Brightness.values) {
      final c =
          brightness == Brightness.dark ? AdaColors.dark : AdaColors.light;
      expect(adaContrast(c.text2, c.label), greaterThanOrEqualTo(4.5));
    }
    const item = VitrinItem(
        title: 'Başlık', url: kAdaKktcUrl, info: 'bilgi', label: 'Reklam');
    await tester.pumpWidget(
        _app(const VitrinRow(item: item, strong: false), width: 300));
    expect(tester.getTopRight(find.byType(VitrinLabel)).dx,
        lessThan(tester.getTopLeft(find.text('bilgi')).dx));
    expect(tester.getTopLeft(find.byType(VitrinLabel)).dx,
        tester.getTopLeft(find.text('Başlık')).dx);
    // Also without anything beside it.
    await tester.pumpWidget(_app(
        const VitrinRow(
            item: VitrinItem(title: 'x', url: kAdaKktcUrl, label: 'Yeni'),
            strong: false),
        width: 300));
    expect(find.text('Yeni'), findsOneWidget);

    for (final background in [null, 0xFFFFD166, 0xFF000000, 0xFFFFFFFF]) {
      await tester.pumpWidget(_app(
          VitrinBannerCard(
              banner: VitrinBanner(
                  title: 'x', label: 'Reklam', background: background),
              images: _noImages),
          width: 300));
      final card = tester.getRect(find.byType(VitrinBannerCard));
      final label = tester.getRect(find.byType(VitrinLabel));
      expect((card.right - label.right, label.top - card.top), (16, 16));
      final pill = tester.widget<VitrinLabel>(find.byType(VitrinLabel));
      expect(adaContrast(pill.ink!, pill.fill!), greaterThanOrEqualTo(4.5));
    }
  });

  group('pictures of the server', () {
    const path = '/vitrin/r/a.png';
    const url = '${kAdaLinkPrefix}v/resim';
    const picture = VitrinTab.picture(name: 'Resim', image: path, url: url);
    const list = VitrinTab(name: 'Liste', items: [
      VitrinItem(title: 'Öğe', url: kAdaKktcUrl),
    ]);
    const button = VitrinButton(label: 'Tümü', url: kAdaKktcUrl);

    /// [size] null for one that cannot be had.
    Future<VitrinImages> images(WidgetTester tester, Size? size) async {
      final images = VitrinImages(
          isEnabled: () => true,
          newClient: () => MockClient((_) async => size == null
              ? http.Response('', 404)
              : http.Response.bytes(
                  img.encodePng(img.Image(
                      width: size.width.round(), height: size.height.round())),
                  200)));
      addTearDown(images.dispose);
      await tester.runAsync(() => images.want({path}));
      return images;
    }

    Widget panel(List<VitrinTab> tabs, VitrinImages images,
            {void Function(String)? onOpen}) =>
        _app(
            SizedBox(
                height: 500,
                child: ListenableBuilder(
                  listenable: images,
                  builder: (_, __) => VitrinPanelCard(
                      panel: VitrinPanel(tabs: tabs, button: button),
                      images: images,
                      onOpen: onOpen ?? (_) {}),
                )),
            width: 320);

    testWidgets('no tab at all: no panel, the boxes stay', (tester) async {
      const panel = VitrinPanel(
          boxes: [VitrinValueBox('Kutu', '1')], tabs: [], button: button);
      expect(isVitrinPanelReady(panel, _noImages), isFalse);
      final opened = <String>[];
      await tester
          .pumpWidget(_app(_boxes(panel, onOpen: opened.add), width: 260));
      await tester.pumpAndSettle();
      expect(find.text('Marka'), findsOneWidget);
      expect(find.text('Kutu'), findsOneWidget);
      await tester.tap(find.byTooltip('Tarayıcıda aç'));
      expect(opened, [button.url]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tab with a picture: size, click, keyboard', (tester) async {
      final opened = <String>[];
      final face = find.byType(Image);
      for (final (size, wide) in const [
        (Size(560, 280), true), // as wide as the list
        (Size(100, 50), true), // also a small one
        (Size(560, 1600), false), // too high: smaller, not cut
      ]) {
        await tester.pumpWidget(panel(
            const [picture], await images(tester, size),
            onOpen: opened.add));
        await tester.pumpAndSettle();
        final list = tester.getRect(find.byType(ListView));
        // Under its name.
        final place =
            Rect.fromLTRB(list.left, list.top + 30, list.right, list.bottom);
        final drawn = tester.getRect(face);
        expect(drawn.size.aspectRatio, closeTo(size.aspectRatio, 0.01));
        expect(drawn.top, place.top);
        expect(drawn.center.dx, closeTo(place.center.dx, 0.01));
        if (wide) {
          expect(drawn.width, place.width - 16);
        } else {
          expect(drawn.height, closeTo(place.height, 0.01));
        }
        expect(
            tester
                .widget<ClipRRect>(find
                    .ancestor(of: face, matching: find.byType(ClipRRect))
                    .first)
                .borderRadius,
            BorderRadius.circular(12));
        expect(tester.takeException(), isNull);
      }
      await tester.tap(face);
      expect(opened, [url]);
      expect(
          tester
              .widget<FocusableActionDetector>(find
                  .ancestor(
                      of: face, matching: find.byType(FocusableActionDetector))
                  .first)
              .mouseCursor,
          SystemMouseCursors.click);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, [url, url]);
    });

    testWidgets('a place until it is there; without it the tab goes',
        (tester) async {
      final wait = Completer<http.Response>();
      final late = VitrinImages(
          isEnabled: () => true,
          newClient: () => MockClient((_) => wait.future));
      addTearDown(late.dispose);
      await tester.pumpWidget(panel(const [picture, list], late));
      unawaited(late.want({path}));
      await tester.pumpAndSettle();
      expect(find.text('Resim'), findsOneWidget);
      expect(find.byType(AspectRatio), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      wait.complete(http.Response('', 404));
      await tester.pumpAndSettle();
      expect(find.text('Resim'), findsNothing);
      expect(find.text('Öğe'), findsOneWidget);

      // None is left, so there is no panel either.
      const alone = VitrinPanel(tabs: [picture], button: button);
      expect(isVitrinPanelReady(alone, await images(tester, null)), isFalse);
      expect(
          isVitrinPanelReady(alone, await images(tester, const Size(560, 720))),
          isTrue);
    });

    testWidgets('banner: target, and the open half of its picture',
        (tester) async {
      final loaded = await images(tester, const Size(600, 320));
      final opened = <String>[];
      Future<void> show(VitrinBanner banner) async {
        await tester.pumpWidget(_app(
            VitrinBannerCard(
                banner: banner, images: loaded, onOpen: opened.add),
            width: 300));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      Finder shade() => find.descendant(
          of: find.byType(VitrinBannerCard),
          matching: find.byWidgetPredicate((w) =>
              w is CustomPaint &&
              '${w.painter.runtimeType}' == '_ShadePainter'));

      await show(const VitrinBanner(image: path, url: url));
      expect(
          tester.getSize(find.byType(VitrinBannerCard)), const Size(300, 160));
      expect(shade(), findsNothing);
      await tester.tap(find.byType(VitrinBannerCard));
      expect(opened, [url]);

      // The target of the banner comes before that of the button.
      opened.clear();
      await show(const VitrinBanner(
          title: 'x', image: path, url: url, button: button));
      await tester.tap(find.text('Tümü'));
      await show(const VitrinBanner(title: 'x', image: path, button: button));
      await tester.tap(find.text('x'));
      expect(opened, [url, kAdaKktcUrl]);
      await show(const VitrinBanner(title: 'x', image: path));
      expect(find.byType(FocusableActionDetector), findsNothing);

      // However long the text, the upper half of the picture stays clear and
      // the picture whole.
      for (final (title, text, b) in [
        ('x', '', null),
        ('Kısa başlık', 'Bir satır yazı.', button),
        ('Uzun başlık ' * 3, 'Uzunca bir yazı ' * 6, button),
      ]) {
        await show(VitrinBanner(
            title: title.trim(), text: text.trim(), image: path, button: b));
        final card = tester.getRect(find.byType(VitrinBannerCard));
        expect(tester.getSize(find.byType(Image)), const Size(300, 160));
        expect(
            tester.getRect(shade()).top, greaterThanOrEqualTo(card.top + 80));
        expect(tester.getRect(shade()).bottom, card.bottom);
      }
    });
  });

  testWidgets('feed pictures: first frame only, large ones are refused',
      (tester) async {
    Future<ui.Image> load(img.Image picture,
        {AdaStillImage Function(Uint8List) of = AdaStillImage.new}) async {
      final done = Completer<ui.Image>();
      of(img.encodePng(picture)).resolve(ImageConfiguration.empty).addListener(
          ImageStreamListener((info, _) => done.complete(info.image),
              onError: (e, _) => done.completeError(e)));
      return done.future;
    }

    await tester.runAsync(() async {
      final moving = img.Image(width: 20, height: 10)
        ..clear(img.ColorRgb8(255, 0, 0))
        ..addFrame(
            img.Image(width: 20, height: 10)..clear(img.ColorRgb8(0, 0, 255)));
      final still = await load(moving);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await still.toByteData())!.getUint32(0), 0xFF0000FF);

      final small = await load(img.Image(width: 187, height: 140));
      expect((small.width, small.height), (187, 140));
      final shrunk = await load(img.Image(width: 256, height: 240));
      expect((shrunk.width, shrunk.height), (192, 180));
      await expectLater(
          load(img.Image(width: 257, height: 10)), throwsStateError);
      final banner = await load(img.Image(width: 1600, height: 800),
          of: AdaStillImage.large);
      expect((banner.width, banner.height), (1280, 640));
      await expectLater(
          load(img.Image(width: 10, height: 1601), of: AdaStillImage.large),
          throwsStateError);
    });
  });
}
