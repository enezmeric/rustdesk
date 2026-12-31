import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/theme.dart';
import 'package:flutter_hbb/adadesk/vitrin_images.dart';
import 'package:flutter_hbb/adadesk/widgets/connect_card.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/still_image.dart';
import 'package:flutter_hbb/adadesk/widgets/vitrin.dart';
import 'package:flutter_test/flutter_test.dart';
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

Widget _panel(VitrinPanel panel,
        {String tab = '',
        ValueChanged<String>? onTabChanged,
        String Function(String)? choiceOf,
        void Function(String, String)? onChoice,
        void Function(String)? onOpen}) =>
    VitrinPanelCard(
        panel: panel,
        images: _noImages,
        tab: tab,
        onTabChanged: onTabChanged ?? (_) {},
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
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pumpAndSettle();
    expect(find.text('Kopyalandı'), findsNothing);
    await tester.tap(find.text('Davet metni'));
    await tester.pumpAndSettle();
    expect(find.text('Davet metni kopyalandı'), findsOneWidget);
    expect(copied, ['123456789', AdaStrings.tr.invitation('123 456 789')]);
    await tester.pump(const Duration(seconds: 2));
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

  testWidgets('panel: rows, tabs and an undecodable picture', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 700);
    addTearDown(tester.view.reset);
    final panel = parseAdaFeed(previewFeedJson)!.vitrin!.panel!;
    final opened = <String>[];
    final chosen = <String>[];
    await tester.pumpWidget(_app(
        _panel(panel, onOpen: opened.add, onTabChanged: chosen.add),
        width: 320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Işık festivali bu akşam'));
    await tester.tap(find.text('Sterlin'));
    await tester.tap(find.text('İlanlar'));
    await tester.tap(find.text('Tümünü gör'));
    await tester.tap(find.byTooltip('Tarayıcıda aç'));
    expect(opened, [
      panel.tabs.first.items[3].url,
      (panel.boxes[1] as VitrinValueBox).url,
      kAdaKktcUrl,
      kAdaKktcUrl
    ]);
    expect(chosen, ['İlanlar']);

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

  testWidgets('one tab has no choice above it; the sign for a video',
      (tester) async {
    const panel = VitrinPanel(tabs: [
      VitrinTab(name: 'Videolar', strong: false, items: [
        VitrinItem(title: 'Masa', url: kAdaKktcUrl, info: '5 dk', play: true)
      ])
    ]);
    await tester.pumpWidget(_app(
        SizedBox(height: 500, child: _panel(panel, tab: 'gone')),
        width: 320));
    await tester.pumpAndSettle();
    expect(find.text('Masa'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(find.text('Videolar'), findsNothing);
    expect(find.byType(VitrinMainButton), findsNothing);
    expect(find.byTooltip('Tarayıcıda aç'), findsNothing);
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
            builder: (context, setState) => _panel(panel,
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
        if (adaInkOn(color) == null) {
          expect(ink, Colors.white);
        } else {
          expect(adaContrast(ink, fill), greaterThanOrEqualTo(4.5),
              reason: '$color $states');
        }
      }
    }
    expect(adaVitrinButtonStyle(AdaColors.light).backgroundColor!.resolve({}),
        AdaBrand.turuncu);
    expect(adaInkOn(const Color(0xFFFFFF00)), AdaBrand.gece);
    expect(adaInkOn(const Color(0xFF000080)), Colors.white);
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
