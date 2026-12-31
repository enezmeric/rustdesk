import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/theme.dart';
import 'package:flutter_hbb/adadesk/widgets/connect_card.dart';
import 'package:flutter_hbb/adadesk/widgets/kktc_areas.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/still_image.dart';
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
    final feed = parseAdaFeed(previewFeedJson)!;
    final opened = <String>[];
    KktcTab? chosen;
    await tester.pumpWidget(_app(
        KktcPanel(
            feed: feed,
            tab: KktcTab.news,
            onTabChanged: (t) => chosen = t,
            onOpen: opened.add,
            now: previewNow),
        width: 320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Işık festivali bu akşam'));
    await tester.tap(find.text('Sterlin'));
    await tester.tap(find.text('İlanlar'));
    await tester.tap(find.text('Tümünü gör'));
    expect(opened, [feed.news[3].url, feed.daily[1].url, kAdaKktcUrl]);
    expect(chosen, KktcTab.ads);

    await tester.pumpWidget(_app(
        KktcFeedRow(
            item: AdaFeedItem(
                title: 'x',
                url: kAdaKktcUrl,
                thumb:
                    Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4])),
            isAd: true),
        width: 320));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.sell_outlined), findsOneWidget);
  });

  testWidgets('only one kind in the feed: no choice is offered',
      (tester) async {
    const feed = AdaFeed(
        ads: [AdaFeedItem(title: 'Masa', url: kAdaKktcUrl, price: '5 TL')]);
    await tester.pumpWidget(_app(
        SizedBox(
            height: 500,
            child:
                KktcPanel(feed: feed, tab: KktcTab.news, onTabChanged: (_) {})),
        width: 320));
    await tester.pumpAndSettle();
    expect(find.text('Masa'), findsOneWidget);
    expect(find.text('Haberler'), findsNothing);
  });

  testWidgets('feed pictures: first frame only, large ones are refused',
      (tester) async {
    Future<ui.Image> load(img.Image picture) async {
      final done = Completer<ui.Image>();
      AdaStillImage(img.encodePng(picture))
          .resolve(ImageConfiguration.empty)
          .addListener(ImageStreamListener(
              (info, _) => done.complete(info.image),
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
      final shrunk = await load(img.Image(width: 800, height: 400));
      expect((shrunk.width, shrunk.height), (360, 180));
      await expectLater(
          load(img.Image(width: 1025, height: 10)), throwsStateError);
    });
  });
}
