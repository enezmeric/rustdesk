// Builds the real main window (title bar, home page, settings) on a stand-in
// for the Rust side. With ADADESK_PREVIEW_DIR set it also writes pictures.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:flutter_hbb/adadesk/app_state.dart';
import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/version.dart';
import 'package:flutter_hbb/adadesk/widgets/connect_card.dart';
import 'package:flutter_hbb/adadesk/widgets/info_card.dart';
import 'package:flutter_hbb/adadesk/widgets/kktc_areas.dart';
import 'package:flutter_hbb/adadesk/widgets/peers.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/title_bar.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peer_tab_page.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/pages/install_page.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import 'preview_data.dart';

/// Answers with the texts of tr.rs and with [options].
class _Bind implements RustdeskImpl {
  final options = <String, String>{'approve-mode': 'click'};
  final local = <String, String>{'lang': 'tr'};
  int status = 1;

  /// "name argument" of the calls that change or start something.
  final calls = <String>[];

  static final _texts = {
    for (final m in RegExp(r'\("((?:[^"\\]|\\.)*)", "((?:[^"\\]|\\.)*)"\)')
        .allMatches(File('../src/lang/tr.rs').readAsStringSync()))
      m[1]!: m[2]!.replaceAll(r'\n', '\n')
  };

  @override
  dynamic noSuchMethod(Invocation call) {
    final name = call.memberName.toString().split('"')[1];
    final args = {
      for (final e in call.namedArguments.entries)
        e.key.toString().split('"')[1]: e.value
    };
    if (const {
      'mainHandleRelayId',
      'mainStoreFav',
      'mainRemovePeer',
      'setLocalFlutterOption'
    }.contains(name)) {
      calls.add('$name ${args.values.join(' ')}');
    }
    switch (name) {
      // As src/adadesk.rs sets them.
      case 'isDisableAccount':
      case 'isDisableAb':
      case 'isDisableGroupPanel':
        return true;
      case 'mainGetBuildinOption':
        return const {'hide-server-settings', 'hide-remote-printer-settings'}
                .contains(args['key'])
            ? 'Y'
            : '';
      case 'mainIsUsingPublicServer':
        return Future.value(true);
      case 'mainGetVersion':
        return Future.value('1.5.5');
      case 'mainGetBuildDate':
        return Future.value('2026-12-31 10:00');
      case 'mainGetFingerprint':
        return Future.value(
            '0f1e 2d3c 4b5a 6978 8796 a5b4 c3d2 e1f0 0f1e 2d3c 4b5a 6978 8796 a5b4 c3d2 e1f0');
      case 'mainHandleRelayId':
        return Future<String>.value(args['id']);
      case 'mainSupportedHwdecodings':
        return '{"h264":true,"h265":true}';
      case 'mainSupportedPrivacyModeImpls':
        return '[["a","Kip 1"],["b","Kip 2"]]';
      case 'translate':
        final text = _texts[args['name']] ?? '';
        return text.isEmpty ? args['name'] : text;
      case 'mainGetOptionSync':
        return options[args['key']] ?? '';
      case 'mainGetOption':
        return Future.value(options[args['key']] ?? '');
      case 'mainGetLocalOption':
        return local[args['key']] ?? '';
      case 'mainSetLocalOption':
        local[args['key']] = args['value'];
        return Future<void>.value();
      case 'mainGetConnectStatus':
        return Future.value(
            jsonEncode({'status_num': status, 'video_conn_count': 0}));
      case 'mainGetMyId':
        return Future.value('123456789');
      case 'mainGetTemporaryPassword':
        return Future.value('k7m2qx');
      case 'optionSynced':
        return Future.value(true);
      case 'getDoubleClickTime':
        return 500;
      case 'installInstallPath':
        return r'C:\Program Files\Adadesk';
      case 'installInstallOptions':
        return '{}';
      case 'mainMaxEncryptLen':
        return 128;
      case 'mainGetLangs':
        return Future.value('[["en","English"],["tr","Türkçe"]]');
      case 'isCustomClient':
      case 'mainIsCanInputMonitoring':
      case 'mainIsProcessTrusted':
        return true;
    }
    return switch (_types[name]) {
      'bool' => false,
      'int' => 0,
      'String' => '',
      'Future<bool>' => Future.value(false),
      'Future<int>' => Future.value(0),
      'Future<String>' => Future.value(''),
      'Future<List<String>>' => Future.value(<String>[]),
      _ => Future<void>.value(),
    };
  }

  static final _types = {
    for (final m in RegExp(r'^  ([\w<>]+) (\w+)\(', multiLine: true)
        .allMatches(File('lib/generated_bridge.dart').readAsStringSync()))
      m[2]!: m[1]!
  };
}

final _bind = _Bind();
final _previewDir = Platform.environment['ADADESK_PREVIEW_DIR'];

Future<GlobalKey> _pump(WidgetTester tester, Size size, Brightness brightness,
    {String? name, Widget home = const DesktopTabPage()}) async {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = size * 2;
  addTearDown(tester.view.reset);
  final boundary = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(
    key: boundary,
    child: MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: gFFI.ffiModel),
        ChangeNotifierProvider.value(value: gFFI.imageModel),
        ChangeNotifierProvider.value(value: gFFI.cursorModel),
        ChangeNotifierProvider.value(value: gFFI.canvasModel),
        ChangeNotifierProvider.value(value: gFFI.peerTabModel),
      ],
      child: MaterialApp(
        navigatorKey: globalKey,
        debugShowCheckedModeBanner: false,
        theme: brightness == Brightness.dark
            ? MyTheme.darkTheme
            : MyTheme.lightTheme,
        home: home,
      ),
    ),
  ));
  await _settle(tester);
  if (name != null) await _save(tester, boundary, name);
  return boundary;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _save(WidgetTester tester, GlobalKey boundary, String name) async {
  final dir = _previewDir;
  if (dir == null) return;
  // Without real shadows, elevated cards get a dark line around them.
  debugDisableShadows = false;
  void repaint(RenderObject o) {
    o.markNeedsPaint();
    o.visitChildren(repaint);
  }

  boundary.currentContext!.findRenderObject()!.visitChildren(repaint);
  await tester.pump();
  await tester.runAsync(() async {
    final image = await (boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary)
        .toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

/// Ends the timers.
Future<void> _close(WidgetTester tester) async {
  AdaKktc.instance.feedController.stop();
  await platformFFI.tryHandle({'name': LoadEvent.recent, 'peers': '[]'});
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

Future<void> _loadPeers(WidgetTester tester) async {
  await platformFFI.tryHandle({
    'name': LoadEvent.recent,
    'peers': jsonEncode([
      for (final p in previewPeers)
        {
          'id': p.number.replaceAll(' ', ''),
          'alias': p.name,
          'username': 'ayşe',
          'hostname': 'DESKTOP-7F3K',
          'platform': switch (p.platform) {
            'mac' => 'Mac OS',
            'linux' => 'Linux',
            _ => 'Windows',
          },
        },
      {'id': '500600700'},
    ]),
  });
  await platformFFI.tryHandle({
    'name': 'callback_query_onlines',
    'onlines': '148302577,612004739',
    'offlines': '330958146',
  });
  await _settle(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    platformFFI.setBindingForTesting(_bind);
    await initGlobalFFI();
    AdaStrings.current = AdaStrings.tr;
    final fonts =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final font in fonts) {
      final loader = FontLoader(font['family']);
      for (final file in font['fonts']) {
        loader.addFont(rootBundle.load(file['asset']));
      }
      await loader.load();
    }
  });

  setUp(() {
    for (final name in [
      'window_manager',
      'uni_links/messages',
      'uni_links/events',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(name),
              (call) async => name == 'window_manager' ? false : null);
    }
    // The windows of the sessions.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('mixin.one/flutter_multi_window_channel'),
            (call) async {
      if (call.method != 'createWindow') return null;
      _bind.calls.add('window ${call.arguments}');
      return 1;
    });
    AdaKktc.instance = AdaKktc(
        newFeed: (isEnabled) => AdaFeedController(
            isEnabled: isEnabled,
            newClient: () => MockClient((_) async => http.Response(
                    previewFeedJson, 200, headers: {
                  'content-type': 'application/json; charset=utf-8'
                }))));
  });

  testWidgets('main window', (tester) async {
    await _pump(tester, const Size(1180, 740), Brightness.light,
        name: 'gercek-acik-1180x740');
    expect(tester.takeException(), isNull);
    expect(find.text('123 456 789'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AdaSeaPanel), matching: find.text('Hazır')),
        findsOneWidget);
    expect(find.byType(AdaTitleTab), findsOneWidget);
    expect(tester.getSize(find.byType(AdaSeaPanel)).width, 300);
    expect(find.byType(AdaPasswordRow), findsNothing);
    expect(find.byType(KktcPanel), findsOneWidget);
    expect(find.byType(AdaInfoCard).hitTestable(), findsOneWidget);
    await _close(tester);
  });

  testWidgets('main window, dark, access by password, no service',
      (tester) async {
    _bind.options['approve-mode'] = 'password';
    addTearDown(() => _bind.options
      ..['approve-mode'] = 'click'
      ..remove('stop-service'));
    await tester.runAsync(() async => gFFI.serverModel.updatePasswordModel());
    await _pump(tester, const Size(960, 640), Brightness.dark,
        name: 'gercek-koyu-960x640');
    expect(tester.takeException(), isNull);
    expect(find.text('k7m2qx'), findsOneWidget);
    expect(find.byType(KktcSmallCard).hitTestable(), findsOneWidget);
    _bind.options['stop-service'] = 'Y';
    await _settle(tester);
    expect(find.text('Servis kapalı'), findsOneWidget);
    expect(find.text('Başlat'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('organisation switch off', (tester) async {
    _bind.options['kktc-kutu'] = 'N';
    addTearDown(() => _bind.options.remove('kktc-kutu'));
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(tester.takeException(), isNull);
    expect(find.byType(KktcPanel), findsNothing);
    expect(find.byType(KktcBanner), findsNothing);
    expect(find.byType(KktcSmallCard), findsNothing);
    await _close(tester);
  });

  testWidgets('settings', (tester) async {
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      AdaKktc.instance.feedController.stop();
      final boundary = await _pump(tester, const Size(1180, 740), brightness);
      await tester.tap(find.byTooltip('Ayarlar').first);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(AdaTitleTab), findsNWidgets(2));
      await _save(tester, boundary, 'gercek-ayarlar-$name');
      setPasswordDialog();
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await _save(tester, boundary, 'gercek-iletisim-$name');
      gFFI.dialogManager.dismissAll();
      await _settle(tester);
      await _close(tester);
    }
  });

  testWidgets('connect card', (tester) async {
    final boundary =
        await _pump(tester, const Size(1180, 740), Brightness.light);
    await _loadPeers(tester);
    final field = find.descendant(
        of: find.byType(AdaNumberField), matching: find.byType(TextField));
    String text() => tester.widget<TextField>(field).controller!.text;
    _bind.calls.clear();
    bool connected(String id) =>
        _bind.calls.any((e) => e.contains('mainHandleRelayId $id'));

    // Disabled while empty, groups of three, Enter.
    await tester.tap(find.text('Bağlan'));
    await tester.pump();
    expect(_bind.calls, isEmpty);
    await tester.showKeyboard(field);
    await tester.enterText(field, '148302577');
    await _settle(tester);
    expect(text(), '148 302 577');
    expect(find.byType(AdaSuggestion), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(connected('148302577'), isTrue);

    // A suggestion by name; an address stays as it is.
    await tester.showKeyboard(field);
    await tester.enterText(field, 'ofis');
    await _settle(tester);
    await _save(tester, boundary, 'gercek-oneri-acik');
    await tester.tap(find.descendant(
        of: find.byType(AdaSuggestion), matching: find.text('Ofis Mac mini')));
    await _settle(tester);
    expect(text(), '330 958 146');
    await tester.showKeyboard(field);
    await tester.enterText(field, 'ev.example.com:21118');
    await _settle(tester);
    expect(text(), 'ev.example.com:21118');
    _bind.calls.clear();
    await tester.tap(find.text('Bağlan'));
    await _settle(tester);
    expect(connected('ev.example.com:21118'), isTrue);

    // The other kinds of connection.
    await tester.tap(find.byTooltip('Diğer bağlantı türleri'));
    await _settle(tester);
    for (final name in [
      'Dosya transferi',
      'Kamerayı görüntüle',
      'TCP tünelleri',
      'Onay iste'
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    await _save(tester, boundary, 'gercek-baglan-menusu');
    _bind.calls.clear();
    await tester.tap(find.text('Dosya transferi'));
    await _settle(tester);
    expect(connected('ev.example.com:21118'), isTrue);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('connections', (tester) async {
    for (final (name, size, brightness) in const [
      ('acik', Size(1180, 740), Brightness.light),
      ('koyu', Size(960, 640), Brightness.dark),
      ('kucuk', Size(800, 560), Brightness.light),
    ]) {
      final boundary = await _pump(tester, size, brightness);
      for (final (tab, label) in const [
        ('fav', 'Sık kullanılanlar'),
        ('lan', 'Keşfedilenler'),
        ('recent', 'Son oturumlar')
      ]) {
        await tester.tap(find.text(label));
        await _settle(tester);
        await _save(tester, boundary, 'gercek-bos-$tab-$name');
      }
      expect(find.byType(AdaPeersEmpty), findsOneWidget);
      expect(find.text('Adres defteri'), findsNothing);
      await _loadPeers(tester);
      for (final type in PeerUiType.values) {
        peerCardUiType.value = type;
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await _save(tester, boundary, 'gercek-kartlar-${type.name}-$name');
      }
      peerCardUiType.value = PeerUiType.grid;
      await _settle(tester);

      final card = find.widgetWithText(AdaPeerCard, 'Muhasebe');
      bool connected() =>
          _bind.calls.any((e) => e.contains('mainHandleRelayId 148302577'));

      // Double click, then the keyboard.
      _bind.calls.clear();
      await tester.tap(card);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(card);
      await _settle(tester);
      expect(connected(), isTrue);
      _bind.calls.clear();
      await tester.tap(card);
      await _settle(tester);
      expect(connected(), isFalse);
      // The ring shows for the keyboard.
      await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
      await _settle(tester);
      expect(tester.widget<AdaPeerCard>(card).focused, isTrue);
      await _save(tester, boundary, 'gercek-odak-$name');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(connected(), isTrue);

      // The menu, from the button, a right click and the keyboard.
      Future<void> menu(Future<void> Function() open) async {
        await open();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        await _settle(tester);
        expect(find.text('Yeniden adlandır'), findsOneWidget);
        expect(find.text('Favorilere ekle'), findsOneWidget);
        expect(find.text('Sil'), findsOneWidget);
        await _save(tester, boundary, 'gercek-kart-menusu-$name');
        await tester.tapAt(const Offset(5, 300));
        await _settle(tester);
        expect(find.text('Sil'), findsNothing);
      }

      _bind.calls.clear();
      await menu(() => tester
          .tap(find.descendant(of: card, matching: find.byTooltip('Diğer'))));
      await menu(() => tester.tap(card, buttons: kSecondaryButton));
      await menu(() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      });
      expect(connected(), isFalse);

      // Search.
      await tester.tap(find.byTooltip('Ara'));
      await _settle(tester);
      await tester.enterText(
          find.descendant(
              of: find.byType(PeerSearchBar), matching: find.byType(TextField)),
          'muha');
      await _settle(tester);
      expect(find.byType(AdaPeerCard), findsOneWidget);
      await _save(tester, boundary, 'gercek-arama-$name');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(find.byType(AdaPeerCard).evaluate().length, greaterThan(1));

      // View menu.
      await tester.tap(find.byTooltip('Görünümü değiştir'));
      await _settle(tester);
      await _save(tester, boundary, 'gercek-gorunum-menusu-$name');
      await tester.tapAt(const Offset(5, 300));
      await _settle(tester);

      // Several at once.
      await tester.tap(find.byTooltip('Seç'));
      await _settle(tester);
      await tester.tap(card);
      await _settle(tester);
      expect(find.textContaining('1 '), findsWidgets);
      await _save(tester, boundary, 'gercek-secim-$name');
      _bind.calls.clear();
      await tester.tap(find.byTooltip('Favorilere ekle'));
      await _settle(tester);
      expect(_bind.calls.single, contains('148302577'));
      expect(gFFI.peerTabModel.multiSelectionMode, isFalse);

      // Tabs change places by dragging.
      final order = gFFI.peerTabModel.orders.toList();
      await tester.timedDrag(find.text('Son oturumlar'), const Offset(180, 0),
          const Duration(milliseconds: 400));
      await _settle(tester);
      expect(gFFI.peerTabModel.orders, isNot(order));
      gFFI.peerTabModel.orders.setAll(0, order);
      expect(tester.takeException(), isNull);
      await _close(tester);
    }
  });

  testWidgets('every page of the settings', (tester) async {
    _bind.options['approve-mode'] = 'password';
    addTearDown(() => _bind.options['approve-mode'] = 'click');
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      // High enough to show a whole page.
      final boundary = await _pump(tester, const Size(800, 2000), brightness);
      await tester.tap(find.byTooltip('Ayarlar').first);
      await _settle(tester);
      expect(find.text('Hesap'), findsNothing);
      for (final page in ['Genel', 'Güvenlik', 'Ağ', 'Görüntüle', 'Hakkında']) {
        await tester.tap(find.text(page).first);
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: page);
        await _save(tester, boundary, 'gercek-ayar-$page-$name');
        if (page == 'Ağ') {
          expect(find.textContaining('Sunucu'), findsNothing);
          expect(find.textContaining('Socks5'), findsOneWidget);
          changeSocks5Proxy();
          await _settle(tester);
          await _save(tester, boundary, 'gercek-vekil-$name');
          gFFI.dialogManager.dismissAll();
          await _settle(tester);
        }
      }
      expect(find.textContaining('AGPL-3.0'), findsOneWidget);
      expect(find.text('Adadesk sürümü: $kAdadeskVersion'), findsOneWidget);
      expect(find.text('Kaynak kod'), findsOneWidget);
      expect(find.text('Gizlilik'), findsOneWidget);
      await _close(tester);
    }
  });

  testWidgets('setup window', (tester) async {
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      await _pump(tester, const Size(800, 600), brightness,
          name: 'gercek-kurulum-$name', home: const InstallPage());
      expect(tester.takeException(), isNull);
      await _close(tester);
    }
  });
}
