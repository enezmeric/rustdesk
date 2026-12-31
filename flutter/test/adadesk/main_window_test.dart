// Builds the real main window (title bar, home page, settings) on a stand-in
// for the Rust side. With ADADESK_PREVIEW_DIR set it also writes pictures.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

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
import 'package:flutter_hbb/adadesk/widgets/info_card.dart';
import 'package:flutter_hbb/adadesk/widgets/kktc_areas.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/title_bar.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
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
    switch (name) {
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
  debugDisableShadows = false;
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
  debugDisableShadows = true;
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
  await tester.runAsync(() async {
    final image = await (boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary)
        .toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File('$dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

/// Ends the timers.
Future<void> _close(WidgetTester tester) async {
  AdaKktc.instance.feedController.stop();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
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
