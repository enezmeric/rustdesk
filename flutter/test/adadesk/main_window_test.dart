// Builds the real main window (title bar, home page, settings) on a stand-in
// for the Rust side. With ADADESK_PREVIEW_DIR set it also writes pictures.

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:flutter_hbb/adadesk/app_state.dart';
import 'package:flutter_hbb/adadesk/feed_client.dart';
import 'package:flutter_hbb/adadesk/links.dart';
import 'package:flutter_hbb/adadesk/feed_model.dart';
import 'package:flutter_hbb/adadesk/session_end.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/updater.dart';
import 'package:flutter_hbb/adadesk/version.dart';
import 'package:flutter_hbb/adadesk/widgets/buttons.dart';
import 'package:flutter_hbb/adadesk/widgets/connect_card.dart';
import 'package:flutter_hbb/adadesk/widgets/connection_request.dart';
import 'package:flutter_hbb/adadesk/widgets/info_card.dart';
import 'package:flutter_hbb/adadesk/widgets/peers.dart';
import 'package:flutter_hbb/adadesk/widgets/sea_panel.dart';
import 'package:flutter_hbb/adadesk/widgets/session_end.dart';
import 'package:flutter_hbb/adadesk/widgets/title_bar.dart';
import 'package:flutter_hbb/adadesk/widgets/vitrin.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peer_tab_page.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/pages/install_page.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/desktop/widgets/refresh_wrapper.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';

import 'preview_data.dart';

/// Answers with the texts of tr.rs and with [options].
class _Bind implements RustdeskImpl {
  final options = <String, String>{'approve-mode': 'click'};
  final local = <String, String>{'lang': 'tr'};
  int status = 1;
  bool canElevate = false;
  bool isInstalled = false;
  bool isLowerVersion = false;

  /// Whether a service, or this process in its place, answers.
  bool isSynced = true;
  final builtin = <String, String>{};

  /// What macOS asks for; without it the tests on a Mac show its card.
  bool canRecordScreen = false;

  /// Sessions from other computers, and whether their mouse is moving.
  int sessions = 0;
  bool remoteMouse = false;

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
      'cmLoginRes',
      'cmCloseConnection',
      'cmSwitchPermission',
      'mainStoreFav',
      'mainRemovePeer',
      'setLocalFlutterOption'
    }.contains(name)) {
      calls.add('$name ${args.values.whereType<Object>().join(' ')}');
    }
    switch (name) {
      // As src/adadesk.rs sets them.
      case 'isDisableAccount':
      case 'isDisableAb':
      case 'isDisableGroupPanel':
        return true;
      case 'mainIsInstalledLowerVersion':
        return isLowerVersion;
      case 'mainGetBuildinOption':
        final set = builtin[args['key']];
        if (set != null) return set;
        return const {
          'hide-server-settings',
          'hide-websocket-settings',
          'hide-remote-printer-settings'
        }.contains(args['key'])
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
      case 'cmCheckClientsLength':
        return Future<String?>.value();
      case 'cmGetClickTime':
        return Future.value(0.0);
      case 'cmCanElevate':
        return canElevate;
      case 'mainIsCanScreenRecording':
        return canRecordScreen;
      case 'mainIsInstalled':
        return isInstalled;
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
            jsonEncode({'status_num': status, 'video_conn_count': sessions}));
      case 'mainGetMouseTime':
        return Future.value(remoteMouse
            ? DateTime.now().millisecondsSinceEpoch.toDouble()
            : 0.0);
      case 'mainIsOptionFixed':
        // As src/adadesk.rs does without a STUN server of our own.
        return const {'enable-webrtc', 'enable-ipv6-punch'}
            .contains(args['key']);
      case 'mainGetMyId':
        return Future.value('123456789');
      case 'mainGetTemporaryPassword':
        return Future.value('k7m2qx');
      case 'optionSynced':
        return Future.value(isSynced);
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
String _tr(String key) => _Bind._texts[key]!;
final _previewDir = Platform.environment['ADADESK_PREVIEW_DIR'];

final _windowCalls = <String>[];
final _requests = <String>[];
bool _windowVisible = true;
bool _windowMinimized = false;
String _feedJson = previewFeedJson;

const _installedExe = r'C:\Program Files\Adadesk\adadesk.exe';

AdaVitrinState _installed() => AdaVitrinState(
    newFeed: _newFeed, isWindows: true, executable: _installedExe);

AdaFeedController _newFeed(bool Function() isEnabled) => AdaFeedController(
    isEnabled: isEnabled,
    isInSight: adaMainWindowInSight,
    newClient: () => MockClient((request) async {
          _requests.add('${request.method} ${request.url.path}');
          final picture = previewImages[request.url.path];
          if (picture != null) return http.Response.bytes(picture, 200);
          return http.Response(_feedJson, 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }));

/// What a session window tells the main window.
Future<void> _fromWindow(
    WidgetTester tester, String method, dynamic arguments) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
          'mixin.one/flutter_multi_window_channel',
          const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, {'fromWindowId': 1, 'arguments': arguments})),
          (_) {});
  await _settle(tester);
}

/// What the Rust side tells the connection manager.
Future<void> _connection(WidgetTester tester, int id,
    {bool authorized = false,
    bool fromSwitch = false,
    bool file = false,
    String name = 'İpek Şahin',
    String avatar = ''}) async {
  gFFI.serverModel.addConnection({
    'client': jsonEncode({
      'id': id,
      'authorized': authorized,
      'is_file_transfer': file,
      'is_view_camera': false,
      'port_forward': '',
      'name': name,
      'avatar': avatar,
      'peer_id': '148302577',
      'keyboard': true,
      'clipboard': true,
      'audio': true,
      'file': false,
      'restart': false,
      'recording': false,
      'block_input': false,
      'disconnected': false,
      'from_switch': fromSwitch,
      'in_voice_call': false,
      'incoming_voice_call': false,
    })
  });
  await _settle(tester);
}

Future<void> _disconnected(WidgetTester tester, int id,
    {bool close = true}) async {
  _windowCalls.clear();
  gFFI.serverModel.onClientRemove({'id': '$id', 'close': '$close'});
  await _settle(tester);
}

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
        ChangeNotifierProvider.value(value: gFFI.chatModel),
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
  AdaVitrinState.instance.feedController.stop();
  await platformFFI.tryHandle({'name': LoadEvent.recent, 'peers': '[]'});
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

String _ids(Iterable<PreviewPeer> peers) =>
    peers.map((p) => p.number.replaceAll(' ', '')).join(',');

Future<void> _loadPeers(WidgetTester tester,
    {List<PreviewPeer> peers = previewPeers}) async {
  await platformFFI.tryHandle({
    'name': LoadEvent.recent,
    'peers': jsonEncode([
      for (final p in peers)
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
      if (peers == previewPeers) {'id': '500600700'},
    ]),
  });
  await platformFFI.tryHandle({
    'name': 'callback_query_onlines',
    'onlines': _ids(peers.where((p) => p.online)),
    'offlines': _ids(peers.where((p) => !p.online)),
  });
  await _settle(tester);
}

AdaButtonKind _kind(WidgetTester tester, String label) =>
    tester.widget<AdaButton>(find.widgetWithText(AdaButton, label)).kind;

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
          .setMockMethodCallHandler(MethodChannel(name), (call) async {
        if (name != 'window_manager') return null;
        _windowCalls.add(call.method);
        return switch (call.method) {
          'isVisible' => _windowVisible,
          'isMinimized' => _windowMinimized,
          _ => false,
        };
      });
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
    _windowCalls.clear();
    _requests.clear();
    _windowVisible = true;
    _windowMinimized = false;
    _feedJson = previewFeedJson;
    AdaVitrinState.instance = AdaVitrinState(newFeed: _newFeed);
    AdaCmSessionEnd.instance = AdaCmSessionEnd(
        newFeed: _newFeed, pollInterval: const Duration(milliseconds: 10));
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
    expect(find.byType(VitrinPanelCard), findsOneWidget);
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
    expect(find.byType(VitrinSmallCard).hitTestable(), findsOneWidget);
    _bind.options['stop-service'] = 'Y';
    await _settle(tester);
    expect(find.text('Servis kapalı'), findsOneWidget);
    expect(find.text('Başlat'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('what the user chose and closed is remembered', (tester) async {
    addTearDown(
        () => _bind.local.removeWhere((key, _) => key.startsWith('vitrin-')));
    _feedJson = jsonEncode({'s': 2, 'vitrin': noticeVitrin});
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(
        find.text('Bu gece kısa bir bakım var').hitTestable(), findsOneWidget);
    expect(find.text('Duyuru').hitTestable(), findsOneWidget);
    await tester.tap(find.text('İlanlar'));
    await _settle(tester);
    await tester.tap(find.text('Hava, Lefkoşa'));
    await _settle(tester);
    await tester.tap(find.text('İskele'));
    await _settle(tester);
    await tester.tap(find
        .descendant(
            of: find.byType(AdaInfoCard), matching: find.byTooltip('Kapat'))
        .hitTestable());
    await _settle(tester);
    expect(find.text('Bu gece kısa bir bakım var').hitTestable(), findsNothing);
    expect(_bind.local['vitrin-sekme'], 'İlanlar');
    expect(_bind.local['vitrin-sec-hava'], 'iskele');
    expect(_bind.local['vitrin-kapali'], 'bakim-1');
    await _close(tester);

    // The next start.
    AdaVitrinState.instance = AdaVitrinState(newFeed: _newFeed);
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(find.text('Bu gece kısa bir bakım var').hitTestable(), findsNothing);
    expect(find.text('Hava, İskele'), findsOneWidget);
    expect(find.text('İkinci el çalışma masası'), findsOneWidget);
    await _close(tester);

    // Another notice, and one that cannot be closed.
    AdaVitrinState.instance = AdaVitrinState(newFeed: _newFeed);
    _feedJson = jsonEncode({
      's': 2,
      'vitrin': {
        'bildirim': {'id': 'bakim-2', 'b': 'Yeni bildirim', 'kapatilir': false}
      }
    });
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(find.text('Yeni bildirim').hitTestable(), findsOneWidget);
    expect(
        find
            .descendant(
                of: find.byType(AdaInfoCard), matching: find.byTooltip('Kapat'))
            .hitTestable(),
        findsNothing);
    await _close(tester);
  });

  testWidgets('without a vitrin its places are left out', (tester) async {
    for (final body in [
      {'s': 2},
      // As an earlier server answers.
      {
        's': 2,
        'haber': [
          {'b': 'Eski haber', 'u': kAdaKktcUrl}
        ],
        'duyuru': {'b': 'Eski duyuru', 'u': kAdaKktcUrl},
      },
    ]) {
      _feedJson = jsonEncode(body);
      for (final size in const [Size(1180, 740), Size(800, 560)]) {
        AdaVitrinState.instance = AdaVitrinState(newFeed: _newFeed);
        await _pump(tester, size, Brightness.light);
        expect(tester.takeException(), isNull);
        expect(find.byType(VitrinPanelCard), findsNothing);
        expect(find.byType(VitrinPanelSkeleton), findsNothing);
        expect(find.byType(VitrinBannerCard), findsNothing);
        expect(find.byType(VitrinSmallCard), findsNothing);
        expect(find.textContaining('Eski'), findsNothing);
        expect(find.textContaining('KKTC'), findsNothing);
        await _close(tester);
      }
    }
  });

  testWidgets('the feed waits for a window in sight', (tester) async {
    _windowMinimized = true;
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(_requests, ['POST /say/acilis']);
    _windowMinimized = false;
    _windowVisible = false;
    await _settle(tester);
    expect(_requests, hasLength(1));
    _windowVisible = true;
    await _settle(tester);
    expect(_requests, ['POST /say/acilis', 'GET /akis.json']);
    expect(find.byType(VitrinPanelCard), findsOneWidget);
    await _close(tester);
  });

  testWidgets('pictures of the server', (tester) async {
    _feedJson = jsonEncode({'s': 2, 'vitrin': otherVitrin});
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(_requests, contains('GET $previewBannerPath'));
    expect(AdaVitrinState.instance.feedController.images[previewBannerPath],
        isNotNull);
    expect(find.byType(VitrinBannerCard), findsOneWidget);
    expect(find.textContaining('KKTC'), findsNothing);
    await _close(tester);
  });

  // The pictures of the web site.
  testWidgets('promotional pictures', (tester) async {
    _feedJson = promoFeedJson;
    _bind.local.remove('vitrin-sekme');
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      final boundary = await _pump(tester, const Size(1180, 740), brightness);
      await _loadPeers(tester, peers: promoPeers);
      expect(tester.takeException(), isNull);
      expect(find.text('Hazır'), findsOneWidget);
      expect(find.text('123 456 789'), findsOneWidget);
      expect(find.byType(AdaPeerCard), findsNWidgets(3));
      expect(find.text('Girne\'de hafta sonu etkinlikleri'), findsOneWidget);
      expect(find.text(AdaStrings.current.updateTitle), findsNothing);
      await _save(tester, boundary, 'tanitim-$name-1180x740');
      await _close(tester);
    }
  });

  testWidgets('no new version without a signature', (tester) async {
    _feedJson = jsonEncode({
      ...jsonDecode(previewFeedJson) as Map,
      'surum': '9.9.9.9',
      'imza': '**',
      'enAz': '9.9.9.9',
      'enAzImza': '**'
    });
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(tester.takeException(), isNull);
    expect(AdaVitrinState.instance.feedController.feed.version, '9.9.9.9');
    expect(find.text(AdaStrings.current.updateTitle), findsNothing);
    expect(find.text(AdaStrings.current.securityTitle), findsNothing);
    await _close(tester);
  });

  testWidgets('no connection is said after ten seconds', (tester) async {
    addTearDown(() => _bind.status = 1);
    var now = Duration.zero;
    final watcher = AdaStatusWatcher(clock: () => now)..start();
    Future<AdaStatus> after(int seconds, int status) async {
      now += Duration(seconds: seconds);
      _bind.status = status;
      await tester.pump(const Duration(seconds: 1));
      return watcher.status(serviceStopped: false);
    }

    expect(await after(0, -1), AdaStatus.connecting);
    expect(await after(9, -1), AdaStatus.connecting);
    expect(await after(1, -1), AdaStatus.offline);
    expect(await after(1, 0), AdaStatus.connecting);
    expect(await after(1, -1), AdaStatus.connecting);
    expect(await after(5, 1), AdaStatus.ready);
    expect(await after(20, -1), AdaStatus.connecting);
    expect(await after(10, -1), AdaStatus.offline);
    watcher.stop();
  });

  testWidgets('the page is dimmed only while a session lasts', (tester) async {
    addTearDown(() => _bind
      ..sessions = 0
      ..remoteMouse = false);
    _bind
      ..sessions = 1
      ..remoteMouse = true;
    await _pump(tester, const Size(1180, 740), Brightness.light);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(600, 10));
    await mouse.moveTo(const Offset(600, 400));
    await _settle(tester);
    final mask = find.byWidgetPredicate(
        (w) => w is Container && w.color == Colors.black.withOpacity(0.5));
    expect(mask.hitTestable(), findsOneWidget);
    // The session ends, the mouse stays where it is.
    _bind
      ..sessions = 0
      ..remoteMouse = false;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(mask, findsNothing);
    await _close(tester);
  });

  test('titles of the windows', () {
    String title(WindowType type) => getWindowName(overrideType: type);
    expect(title(WindowType.RemoteDesktop), startsWith('Uzak masaüstü - '));
    for (final (type, key) in const [
      (WindowType.FileTransfer, 'Transfer file'),
      (WindowType.ViewCamera, 'View camera'),
      (WindowType.PortForward, 'TCP tunneling'),
      (WindowType.Terminal, 'Terminal'),
    ]) {
      expect(title(type), startsWith('${_tr(key)} - '));
    }
  });

  testWidgets('an update asks first while a session is open', (tester) async {
    var requests = 0;
    AdaUpdater.instance = AdaUpdater(
        isSupported: true,
        read: () async => '',
        request: () async => requests++);
    addTearDown(() => AdaUpdater.instance = AdaUpdater());
    await _pump(tester, const Size(1180, 740), Brightness.light);
    adaUpdateNow(hasSessions: false);
    await _settle(tester);
    expect(requests, 1);
    for (final (button, expected) in const [('Vazgeç', 1), ('Güncelle', 2)]) {
      adaUpdateNow(hasSessions: true);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Açık bağlantıların kapanacak.'), findsOneWidget);
      await tester.tap(find.text(button));
      await _settle(tester);
      expect(find.text('Açık bağlantıların kapanacak.'), findsNothing);
      expect(requests, expected);
    }
    await _close(tester);
  });

  testWidgets('organisation switch off', (tester) async {
    _bind.options['kktc-kutu'] = 'N';
    addTearDown(() => _bind.options.remove('kktc-kutu'));
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(tester.takeException(), isNull);
    expect(find.byType(VitrinPanelCard), findsNothing);
    expect(find.byType(VitrinBannerCard), findsNothing);
    expect(find.byType(VitrinSmallCard), findsNothing);
    await _close(tester);
  });

  testWidgets('taskbar tip on an installed Windows', (tester) async {
    _bind.isInstalled = true;
    addTearDown(() {
      _bind.isInstalled = false;
      _bind.local.remove(kAdaPinTipClosedOption);
      _bind.options.remove('kktc-kutu');
      _bind.canRecordScreen = false;
    });
    _bind.canRecordScreen = true;
    final title = find.text('Görev çubuğuna sabitle').hitTestable();

    // The organisation switch has no say in it.
    _bind.options['kktc-kutu'] = 'N';
    AdaVitrinState.instance = _installed();
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(find.byType(VitrinPanelCard), findsNothing);
    expect(title, findsOneWidget);
    await _close(tester);

    _bind.options.remove('kktc-kutu');
    AdaVitrinState.instance = _installed();
    await _pump(tester, const Size(1180, 740), Brightness.light,
        name: 'ipucu-karti');
    expect(tester.takeException(), isNull);
    expect(title, findsOneWidget);
    expect(
        find
            .text(
                'Alttaki AdaDesk simgesine sağ tıkla, "Görev çubuğuna sabitle"yi seç.')
            .hitTestable(),
        findsOneWidget);
    await tester.tap(find.widgetWithText(AdaButton, 'Tamam').hitTestable());
    await _settle(tester);
    expect(title, findsNothing);
    expect(_bind.local[kAdaPinTipClosedOption], 'Y');
    await _close(tester);

    // The next start.
    AdaVitrinState.instance = _installed();
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(title, findsNothing);
    await _close(tester);
  });

  testWidgets('taskbar tip under the card of an older installation',
      (tester) async {
    _bind.isInstalled = true;
    addTearDown(() => _bind.isInstalled = false);
    final title = find.text('Görev çubuğuna sabitle').hitTestable();
    for (final size in const [Size(1180, 900), Size(960, 640)]) {
      AdaVitrinState.instance = _installed();
      _feedJson = jsonEncode({'s': 2, 'vitrin': noticeVitrin});
      await _pump(tester, size, Brightness.light);
      expect(tester.takeException(), isNull);
      expect(title, findsOneWidget);
      final cards = find.byType(AdaInfoCard).hitTestable();
      expect(cards, findsNWidgets(2));
      expect(tester.getTopLeft(title).dy,
          greaterThan(tester.getTopLeft(cards.first).dy));
      await _close(tester);
    }
  });

  testWidgets('no taskbar tip outside the installed copy', (tester) async {
    addTearDown(() {
      _bind.isInstalled = false;
      _bind.isLowerVersion = false;
      _bind.builtin.remove('hide-help-cards');
    });
    // What the packer unpacks a downloaded file to.
    const unpacked = r'C:\Users\a\AppData\Local\adadesk\adadesk.exe';
    for (final (why, windows, installed, older, hidden, exe) in const [
      ('not installed', true, false, false, false, _installedExe),
      ('not Windows', false, true, false, false, _installedExe),
      ('run without installing', true, true, false, false, unpacked),
      ('older installation', true, true, true, false, _installedExe),
      ('help cards hidden', true, true, false, true, _installedExe),
    ]) {
      _bind.isInstalled = installed;
      _bind.isLowerVersion = older;
      _bind.builtin['hide-help-cards'] = hidden ? 'Y' : '';
      AdaVitrinState.instance = AdaVitrinState(
          newFeed: _newFeed, isWindows: windows, executable: exe);
      await _pump(tester, const Size(1180, 740), Brightness.light);
      expect(find.text('Görev çubuğuna sabitle'), findsNothing, reason: why);
      await _close(tester);
    }
  });

  test('run without installing beside an installed copy', () async {
    addTearDown(() => _bind
      ..isInstalled = false
      ..isSynced = true);
    const unpacked = r'C:\Users\a\AppData\Local\adadesk\adadesk.exe';
    for (final (why, windows, installed, synced, exe, expected) in const [
      ('beside it', true, true, false, unpacked, true),
      ('the installed copy itself', true, true, false, _installedExe, false),
      ('not installed', true, false, false, unpacked, false),
      ('not Windows', false, true, false, unpacked, false),
      // The installed service is off, so this window holds the connection.
      ('answered', true, true, true, unpacked, false),
    ]) {
      _bind
        ..isInstalled = installed
        ..isSynced = synced;
      final state = AdaVitrinState(
          newFeed: _newFeed, isWindows: windows, executable: exe);
      await state.poll();
      expect(state.isBesideInstalledCopy, expected, reason: why);
      state.feedController.stop();
    }
  });

  testWidgets('settings', (tester) async {
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      AdaVitrinState.instance.feedController.stop();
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
      _tr('Transfer file'),
      _tr('View camera'),
      _tr('TCP tunneling'),
      'Onay iste'
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    await _save(tester, boundary, 'gercek-baglan-menusu');
    _bind.calls.clear();
    await tester.tap(find.text(_tr('Transfer file')));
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
        expect(find.text(_tr('Rename')), findsOneWidget);
        expect(find.text(_tr('Add to Favorites')), findsOneWidget);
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
      await tester.tap(find.byTooltip(_tr('Add to Favorites')));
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
      for (final key in [
        'General',
        'Security',
        'Network',
        'Display',
        'About'
      ]) {
        final page = _tr(key);
        await tester.tap(find.text(page).first);
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: page);
        await _save(tester, boundary, 'gercek-ayar-$page-$name');
        expect(find.textContaining('WebRTC'), findsNothing);
        expect(find.textContaining('IPv6'), findsNothing);
        if (key == 'General') {
          expect(find.text(_tr('Enable TCP hole punching')), findsOneWidget);
          expect(find.text(_tr('Enable UDP hole punching')), findsNothing);
        }
        if (key == 'Network') {
          expect(find.textContaining('Sunucu'), findsNothing);
          expect(find.textContaining('Socks5'), findsOneWidget);
          expect(find.textContaining('WebSocket'), findsNothing);
          changeSocks5Proxy();
          await _settle(tester);
          await _save(tester, boundary, 'gercek-vekil-$name');
          gFFI.dialogManager.dismissAll();
          await _settle(tester);
        }
      }
      expect(find.textContaining('AGPL-3.0'), findsOneWidget);
      expect(find.textContaining('Purslane Tech Pte. Ltd.'), findsOneWidget);
      expect(find.text('Lisans'), findsOneWidget);
      expect(find.textContaining('ustDesk'), findsNothing);
      expect(find.text('AdaDesk sürümü: $kAdadeskVersion'), findsOneWidget);
      expect(find.textContaining('Kaynak'), findsNothing);
      expect(find.text('Kullanım Şartları'), findsOneWidget);
      expect(find.text('Gizlilik'), findsOneWidget);
      await _close(tester);
    }
  });

  testWidgets('the end of a session without a vitrin', (tester) async {
    await rustDeskWinManager.registerActiveWindow(kMainWindowId);
    _feedJson = '{"s":2}';
    await _pump(tester, const Size(1180, 740), Brightness.light);
    Future<void> session(String id) async {
      await _fromWindow(tester, 'adadesk_session_started', id);
      await _fromWindow(tester, 'adadesk_session_ended', id);
    }

    await session('a');
    expect(tester.takeException(), isNull);
    expect(find.text('Bağlantı sona erdi'), findsOneWidget);
    expect(find.byType(VitrinRow), findsNothing);
    expect(find.byType(VitrinMainButton), findsNothing);
    await tester.tap(find.text('Kapat'));
    await _settle(tester);
    expect(find.byType(AdaSessionEnd), findsNothing);
    // With the switch off there is no card at all.
    _bind.options['kktc-kutu'] = 'N';
    addTearDown(() => _bind.options.remove('kktc-kutu'));
    await _settle(tester);
    await session('b');
    expect(find.byType(AdaSessionEnd), findsNothing);
    await _close(tester);
  });

  testWidgets('language: Turkish until the user chooses', (tester) async {
    // What LocalConfig answers after src/adadesk.rs, whatever Windows speaks.
    addTearDown(() {
      _bind.local['lang'] = 'tr';
      updateAdaLanguage();
    });
    AdaStrings.current = AdaStrings.en;
    late MaterialLocalizations labels;
    final home = RefreshWrapper(
        builder: (_) => MaterialApp(
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: supportedLocales,
              locale: const Locale('de'),
              home: AdaLocale(child: Builder(builder: (context) {
                labels = MaterialLocalizations.of(context);
                return Text(AdaStrings.current.settings);
              })),
            ));
    await tester.pumpWidget(home);
    await tester.pumpAndSettle();
    expect(find.text('Ayarlar'), findsOneWidget);
    expect(labels.copyButtonLabel, 'Kopyala');
    _bind.local['lang'] = 'en';
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(home);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(labels.copyButtonLabel, 'Kopieren');
  });

  testWidgets('card at the end of a session, main window', (tester) async {
    // Without an active window the app quits.
    await rustDeskWinManager.registerActiveWindow(kMainWindowId);
    for (final (name, size, brightness) in const [
      ('acik', Size(1180, 740), Brightness.light),
      ('koyu', Size(800, 560), Brightness.dark)
    ]) {
      final boundary = await _pump(tester, size, brightness);
      final field = find.descendant(
          of: find.byType(AdaNumberField), matching: find.byType(TextField));
      await tester.enterText(field, '148302577');
      _requests.clear();

      // One that never got through.
      await _fromWindow(tester, 'adadesk_session_ended', 'x');
      await _fromWindow(tester, kWindowEventHide, {'id': 1});
      expect(find.byType(AdaSessionEnd), findsNothing);

      // The window may go before the session is reported.
      for (final hideFirst in [true, false]) {
        await _fromWindow(tester, kWindowEventShow, {'id': 1});
        await _fromWindow(tester, 'adadesk_session_started', 'a');
        if (hideFirst) await _fromWindow(tester, kWindowEventHide, {'id': 1});
        expect(find.byType(AdaSessionEnd), findsNothing);
        await _fromWindow(tester, 'adadesk_session_ended', 'a');
        if (!hideFirst) {
          expect(find.byType(AdaSessionEnd), findsNothing);
          await _fromWindow(tester, kWindowEventHide, {'id': 1});
        }
        expect(tester.takeException(), isNull);
        expect(find.byType(AdaSessionEnd), findsOneWidget);
        expect(_requests, ['POST /say/oturum-sonu']);
        _requests.clear();
        if (hideFirst) {
          await _save(tester, boundary, 'gercek-oturum-sonu-$name');
        }
        await tester.tap(find.text('Kapat'));
        await _settle(tester);
        expect(find.byType(AdaSessionEnd), findsNothing);
        expect(tester.widget<TextField>(field).controller!.text, '148 302 577');
      }

      // A new session takes its place; changed sides and a hidden main window
      // bring no card.
      await _fromWindow(tester, 'adadesk_session_started', 'b');
      await _fromWindow(tester, 'adadesk_session_ended', 'b');
      expect(find.byType(AdaSessionEnd), findsOneWidget);
      await _fromWindow(tester, 'adadesk_session_started', 'c');
      expect(find.byType(AdaSessionEnd), findsNothing);
      await _fromWindow(tester, 'adadesk_session_switched', 'c');
      await _fromWindow(tester, 'adadesk_session_ended', 'c');
      expect(find.byType(AdaSessionEnd), findsNothing);
      _windowVisible = false;
      await _fromWindow(tester, 'adadesk_session_started', 'd');
      await _fromWindow(tester, 'adadesk_session_ended', 'd');
      expect(find.byType(AdaSessionEnd), findsNothing);
      _windowVisible = true;
      await _close(tester);
    }
  });

  testWidgets('connection window', (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    const size = Size(300, 490);
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      AdaCmSessionEnd.instance = AdaCmSessionEnd(
          newFeed: _newFeed, pollInterval: const Duration(milliseconds: 10));
      _requests.clear();
      final boundary = await _pump(tester, size, brightness,
          home: const DesktopServerPage());

      // The request: refused, nothing of KKTC.co.
      await _connection(tester, 1);
      expect(tester.takeException(), isNull);
      expect(find.text('148 302 577'), findsOneWidget);
      expect(find.text('İ'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(AdaRequestHeader),
              matching: find.byTooltip('İpek Şahin')),
          findsOneWidget);
      expect(find.text(_tr('Request access to your device')), findsOneWidget);
      expect(_kind(tester, 'Kabul et'), AdaButtonKind.primary);
      expect(_kind(tester, 'Reddet'), AdaButtonKind.danger);
      await _save(tester, boundary, 'gercek-istek-$name');
      _bind.calls.clear();
      await tester.tap(find.text('Reddet'));
      await _settle(tester);
      expect(_bind.calls, ['cmCloseConnection 1']);
      await _disconnected(tester, 1);
      expect(_windowCalls, contains('close'));
      expect(find.byType(AdaSessionEnd), findsNothing);
      expect(_requests, isEmpty);

      // Accepted.
      gFFI.serverModel.setShowElevation(true);
      await _connection(tester, 2);
      _bind.calls.clear();
      _windowCalls.clear();
      await tester.tap(find.text('Kabul et'));
      await _settle(tester);
      expect(_bind.calls, ['cmLoginRes 2 true']);
      expect(_windowCalls, contains('minimize'));
      expect(_requests, ['GET /akis.json']);
      expect(find.byType(AdaSessionEnd), findsNothing);
      await tester.tap(find.byIcon(Icons.keyboard));
      await _settle(tester);
      expect(_bind.calls.last, 'cmSwitchPermission 2 keyboard false');
      await _save(tester, boundary, 'gercek-bagli-$name');

      // A second one; the first ends without a card.
      await _connection(tester, 3, authorized: true, file: true, name: 'Ofis');
      expect(tester.takeException(), isNull);
      await _save(tester, boundary, 'gercek-bagli-dosya-$name');
      await _disconnected(tester, 2);
      expect(find.byType(AdaSessionEnd), findsNothing);
      expect(_windowCalls, isNot(contains('close')));

      // The last one: the card instead of closing.
      await _disconnected(tester, 3);
      expect(tester.takeException(), isNull);
      expect(find.byType(AdaSessionEnd), findsOneWidget);
      expect(_windowCalls, isNot(contains('close')));
      expect(_requests, ['GET /akis.json', 'POST /say/oturum-sonu']);
      await _save(tester, boundary, 'gercek-istek-sonu-$name');

      // A new request takes its place and its minute does not close the window.
      await _connection(tester, 4);
      expect(find.byType(AdaSessionEnd), findsNothing);
      _windowCalls.clear();
      await tester.pump(const Duration(seconds: 61));
      expect(_windowCalls, isNot(contains('close')));

      // One minute at most.
      gFFI.serverModel.sendLoginResponse(gFFI.serverModel.clients.first, true);
      await _settle(tester);
      await _disconnected(tester, 4);
      expect(find.byType(AdaSessionEnd), findsOneWidget);
      await tester.pump(const Duration(seconds: 50));
      expect(_windowCalls, isNot(contains('close')));
      await tester.pump(const Duration(seconds: 11));
      expect(_windowCalls, contains('close'));

      // Changed sides; a session whose file list stays; the switch off.
      await _connection(tester, 5, authorized: true, fromSwitch: true);
      await _disconnected(tester, 5);
      expect(find.byType(AdaSessionEnd), findsNothing);
      expect(_windowCalls, contains('close'));
      await _connection(tester, 6, authorized: true, file: true);
      await _disconnected(tester, 6, close: false);
      expect(find.text('Kapat'), findsOneWidget);
      expect(find.byType(AdaSessionEnd), findsNothing);
      await _disconnected(tester, 6);
      _bind.options['kktc-kutu'] = 'N';
      await _connection(tester, 7, authorized: true);
      await _disconnected(tester, 7);
      _bind.options.remove('kktc-kutu');
      expect(find.byType(AdaSessionEnd), findsNothing);
      expect(_windowCalls, contains('close'));
      expect(tester.takeException(), isNull);
      await _close(tester);
    }
  });

  testWidgets('connection window with every button', (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    final boundary = await _pump(tester, const Size(300, 490), Brightness.light,
        home: const DesktopServerPage());
    gFFI.serverModel.setShowElevation(true);
    _bind.canElevate = true;
    addTearDown(() => _bind.canElevate = false);
    await _connection(tester, 9);
    await _settle(tester);
    expect(find.text('Kabul et'), findsOneWidget);
    expect(_kind(tester, _tr('Accept and Elevate')), AdaButtonKind.secondary);
    await _save(tester, boundary, 'gercek-istek-yetki');
    // Its tooltip stays clear of the buttons below it.
    final hint = find.text(_tr('accept_and_elevate_btn_tooltip'));
    expect(_tr('accept_and_elevate_btn_tooltip'), isNot(contains('UAC')));
    final asks = find.widgetWithText(AdaButton, _tr('Accept and Elevate'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(asks));
    await _settle(tester);
    expect(tester.getRect(hint).bottom, lessThan(tester.getRect(asks).top));
    expect(tester.getRect(hint).left, greaterThanOrEqualTo(0));
    await _save(tester, boundary, 'gercek-istek-ipucu');
    expect(find.text('Kabul et').hitTestable(), findsOneWidget);
    _bind.calls.clear();
    await tester.tap(find.text('Kabul et'));
    final client = gFFI.serverModel.clients.first
      ..fromSwitch = true
      ..inVoiceCall = true;
    await _settle(tester);
    expect(_bind.calls, ['cmLoginRes 9 true']);
    expect(tester.takeException(), isNull);
    // One main action, below the others and as wide as the window.
    final end = find.widgetWithText(AdaButton, _tr('Disconnect'));
    final elevate = find.widgetWithText(AdaButton, _tr('Elevate'));
    expect(_kind(tester, _tr('Disconnect')), AdaButtonKind.dangerFilled);
    expect(_kind(tester, _tr('Elevate')), AdaButtonKind.secondary);
    expect(tester.getTopLeft(end).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(elevate).dy));
    expect(tester.getSize(end).width, greaterThan(270));
    expect(
        tester
            .widgetList<AdaButton>(find.byType(AdaButton).hitTestable())
            .where((b) =>
                b.kind == AdaButtonKind.dangerFilled ||
                b.kind == AdaButtonKind.primary),
        hasLength(1));
    await _save(tester, boundary, 'gercek-bagli-dolu');
    client.disconnected = true;
    await _disconnected(tester, 9);
    await _close(tester);
  });

  testWidgets('connection window, picture of the other side', (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    AdaCmSessionEnd.instance = AdaCmSessionEnd(
        newFeed: _newFeed, pollInterval: const Duration(milliseconds: 10));
    await _pump(tester, const Size(300, 490), Brightness.light,
        home: const DesktopServerPage());
    // An address is not fetched, a broken picture is not left empty.
    for (final (id, avatar) in const [
      (21, 'http://192.0.2.1/a.png'),
      (22, 'data:image/png;base64,AAAA')
    ]) {
      await _connection(tester, id, avatar: avatar);
      expect(
          find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage),
          findsNothing);
      expect(find.text('İ').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _disconnected(tester, id);
    }
    await _close(tester);
  });

  testWidgets('setup window', (tester) async {
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      await _pump(tester, const Size(800, 480), brightness,
          name: 'gercek-kurulum-$name', home: const InstallPage());
      expect(tester.takeException(), isNull);
      // On a Mac the system draws the title bar.
      expect(
          find.text('AdaDesk kurulumu', skipOffstage: false), findsOneWidget);
      expect(find.byTooltip(kAdaLicenseUrl), findsOneWidget);
      expect(find.byTooltip(kAdaTermsUrl), findsOneWidget);
      expect(find.byTooltip(kAdaPrivacyUrl), findsOneWidget);
      expect(find.text(AdaStrings.tr.setupAgreement), findsOneWidget);
      expect(find.text(_tr('Accept and Install')), findsOneWidget);
      await _close(tester);
    }
  });

  testWidgets('setup window over an installation', (tester) async {
    _bind.isInstalled = true;
    addTearDown(() => _bind.isInstalled = false);
    await _pump(tester, const Size(800, 480), Brightness.light,
        name: 'gercek-guncelleme', home: const InstallPage());
    expect(tester.takeException(), isNull);
    expect(
        find.text('AdaDesk güncellemesi', skipOffstage: false), findsOneWidget);
    expect(find.text('Güncelleme'), findsOneWidget);
    expect(find.text('Kabul et ve güncelle'), findsOneWidget);
    expect(find.text(_tr('Accept and Install')), findsNothing);
    await _close(tester);
  });
}
