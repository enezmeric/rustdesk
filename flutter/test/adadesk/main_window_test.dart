// Builds the real main window (title bar, home page, settings) on a stand-in
// for the Rust side. With ADADESK_PREVIEW_DIR set it also writes pictures.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

import 'package:flutter_hbb/adadesk/advanced_settings.dart';
import 'package:flutter_hbb/adadesk/app_state.dart';
import 'package:flutter_hbb/adadesk/cm_window.dart';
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
import 'package:flutter_hbb/common/widgets/dialog.dart';
import 'package:flutter_hbb/common/widgets/peer_card.dart';
import 'package:flutter_hbb/common/widgets/peer_tab_page.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/desktop/pages/file_manager_page.dart';
import 'package:flutter_hbb/desktop/pages/install_page.dart';
import 'package:flutter_hbb/desktop/pages/server_page.dart';
import 'package:flutter_hbb/desktop/widgets/refresh_wrapper.dart';
import 'package:flutter_hbb/desktop/widgets/remote_toolbar.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/common/shared_state.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/file_model.dart';
import 'package:flutter_hbb/models/model.dart';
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
  bool has2fa = false;
  bool sharesRdp = false;

  /// Whether a service, or this process in its place, answers.
  bool isSynced = true;
  final builtin = <String, String>{};

  final flutterOptions = <String, String>{};

  /// What is switched on for a session.
  final toggles = <String>{};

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
      'cmRemoveDisconnectedConnection',
      'cmSwitchPermission',
      'cmElevatePortable',
      'mainStoreFav',
      'mainRemovePeer',
      'setLocalFlutterOption',
      'sessionToggleOption',
      'sessionReconnect'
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
          'hide-remote-printer-settings',
          'hide-view-camera-menu',
          'hide-terminal-menu',
          'hide-tcp-tunneling-menu'
        }.contains(args['key'])
            ? 'Y'
            : '';
      case 'getLocalFlutterOption':
        return flutterOptions[args['k']] ?? '';
      case 'sessionIsKeyboardModeSupported':
        return true;
      case 'mainSupportedInputSource':
        return '[["a","Kaynak 1"],["b","Kaynak 2"]]';
      case 'sessionGetToggleOption':
        return Future<bool?>.value(toggles.contains(args['arg']));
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
      case 'mainHasValid2FaSync':
        return has2fa;
      case 'mainIsShareRdp':
        return sharesRdp;
      case 'cmCanElevate':
        return canElevate;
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
      case 'mainSetOption':
        options[args['key'] as String] = args['value'] as String;
        return Future<void>.value();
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
      'String?' || 'bool?' || 'int?' => null,
      'Future<bool?>' => Future<bool?>.value(),
      'Future<int?>' => Future<int?>.value(),
      'Future<String?>' => Future<String?>.value(),
      'Future<Int32List?>' => Future<Int32List?>.value(),
      _ => Future<void>.value(),
    };
  }

  static final _types = {
    for (final m in RegExp(r'^  ([\w<>?]+) (\w+)\(', multiLine: true)
        .allMatches(File('lib/generated_bridge.dart').readAsStringSync()))
      m[2]!: m[1]!
  };
}

final _bind = _Bind();
String _tr(String key) => _Bind._texts[key]!;
final _previewDir = Platform.environment['ADADESK_PREVIEW_DIR'];

final _windowCalls = <String>[];

/// What the window was last resized to.
Size? _windowSize;
final _requests = <String>[];
bool _windowVisible = true;
bool _windowMinimized = false;
String _feedJson = previewFeedJson;

const _installedExe = r'C:\Program Files\Adadesk\adadesk.exe';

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
    bool keyboard = true,
    bool clipboard = true,
    bool audio = true,
    bool filePaste = false,
    bool terminal = false,
    String portForward = '',
    String name = 'İpek Şahin',
    String avatar = ''}) async {
  gFFI.serverModel.addConnection({
    'client': jsonEncode({
      'id': id,
      'authorized': authorized,
      'is_file_transfer': file,
      'is_view_camera': false,
      'is_terminal': terminal,
      'port_forward': portForward,
      'name': name,
      'avatar': avatar,
      'peer_id': '148302577',
      'keyboard': keyboard,
      'clipboard': clipboard,
      'audio': audio,
      'file': filePaste,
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

/// Gives the connection window the size that it has asked for, and then it must
/// not ask for another one.
Future<void> _fit(WidgetTester tester) async {
  final size = _windowSize!;
  tester.view.physicalSize =
      Size(tester.view.physicalSize.width, size.height * 2);
  await _settle(tester);
  expect(_windowSize, size);
  expect(tester.takeException(), isNull);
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
        if (call.method == 'setBounds' && call.arguments['width'] != null) {
          _windowSize = Size(call.arguments['width'], call.arguments['height']);
        }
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
    AdaCmWindow.instance.start(kConnectionManagerWindowSizeClosedChat);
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
    expect(
        find.descendant(
            of: find.byType(AdaSettingsButton), matching: find.text('Ayarlar')),
        findsOneWidget);
    expect(tester.getSize(find.byType(AdaSeaPanel)).width, 300);
    expect(find.byType(AdaPasswordRow), findsNothing);
    expect(find.byType(VitrinPanelCard), findsOneWidget);
    expect(find.byType(AdaInfoCard).hitTestable(), findsOneWidget);
    await _close(tester);
  });

  group('hidden session windows', () {
    const windows = MethodChannel('mixin.one/flutter_multi_window');
    const messages = MethodChannel('mixin.one/flutter_multi_window_channel');
    const life = RustDeskMultiWindowManager.kHiddenWindowLife;
    const sweep = RustDeskMultiWindowManager.kSweepInterval;
    const moment = Duration(seconds: 1);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final manager = rustDeskWinManager;
    var created = 100;
    // Those of the system, and what was asked of them.
    final there = <int>{}, shown = <int>{}, closed = <int>[], sent = <String>[];
    // How long one takes to go, and how many requests to close get lost.
    var goes = Duration.zero, lost = 0;
    late Duration delay;

    setUp(() async {
      for (final list in [there, shown]) {
        list.clear();
      }
      closed.clear();
      sent.clear();
      goes = delay = Duration.zero;
      lost = 0;
      manager.endsHiddenWindows = true;
      messenger.setMockMethodCallHandler(windows, (call) async {
        if (delay > Duration.zero) await Future.delayed(delay);
        final arguments = call.arguments;
        switch (call.method) {
          case 'createWindow':
            there.add(++created);
            shown.add(created);
            return created;
          case 'getAllSubWindowIds':
            return there.isEmpty ? [0] : there.toList();
          case 'isHidden':
            return there.contains(arguments) && !shown.contains(arguments);
          case 'getFrame':
            return {'x': 0.0, 'y': 0.0, 'width': 1280.0, 'height': 720.0};
          case 'isMaximized' ||
                'isFullScreen' ||
                'isFullscreen' ||
                'isMinimized':
            return false;
          case 'close':
            closed.add(arguments);
            if (lost-- > 0) return null;
            Timer(goes, () => there.remove(arguments));
        }
        return null;
      });
      messenger.setMockMethodCallHandler(messages, (call) async {
        final id = call.arguments['targetWindowId'];
        sent.add('${call.method} $id');
        if (id != 0 && !there.contains(id)) {
          throw PlatformException(code: '-1', message: '${call.method} $id');
        }
        return call.method == kWindowEventActiveSession ? false : null;
      });
      // Otherwise the program ends with its last session.
      await manager.registerActiveWindow(kMainWindowId);
    });

    Future<int> connect([String id = '111']) async =>
        (await manager.newRemoteDesktop(id)).windowId;

    Future<void> show(int id) async {
      shown.add(id);
      await manager.registerActiveWindow(id);
    }

    Future<void> hide(int id) async {
      shown.remove(id);
      await manager.unregisterActiveWindow(id);
    }

    /// Nobody is left behind: what is not shown goes, and no timer stays.
    Future<void> end(WidgetTester tester) async {
      for (final id in shown.toList()) {
        await hide(id);
      }
      await tester.pump(life + moment);
      await tester.pump(const Duration(seconds: 6));
      expect(there, isEmpty);
      await manager.closeAllSubWindows();
      await tester.pump(const Duration(seconds: 6));
      manager.endsHiddenWindows = false;
      messenger.setMockMethodCallHandler(windows, null);
    }

    testWidgets('end unless they are used again', (tester) async {
      final first = await connect();
      // While it is shown it stays.
      await tester.pump(life * 2);
      await hide(first);
      await tester.pump(life - moment);
      expect(closed, isEmpty);
      // Connecting again in time takes the same window, and then it stays.
      sent.clear();
      expect(await connect('222'), first);
      expect(sent, contains('$kWindowEventNewRemoteDesktop $first'));
      await show(first);
      await tester.pump(life * 2);
      expect(closed, isEmpty);

      await hide(first);
      await tester.pump(life + moment);
      expect(closed, [first]);
      // A late word of it changes nothing, and nothing is sent to it.
      await manager.unregisterActiveWindow(first);
      sent.clear();
      final second = await connect('333');
      expect(second, isNot(first));
      expect(sent, isEmpty);
      await tester.pump(life * 2);
      expect(closed, [first]);

      // One that is shown although nobody has said so.
      await manager.unregisterActiveWindow(second);
      await tester.pump(life * 2);
      expect(closed, [first]);
      await end(tester);
    });

    testWidgets('of files: a session opens a tab', (tester) async {
      final files = (await manager.newFileTransfer('444')).windowId;
      await hide(files);
      await tester.pump(life - moment);
      expect((await manager.newFileTransfer('555')).windowId, files);
      // It shows itself a little later.
      await tester.pump(moment * 2);
      expect(closed, isEmpty);
      await show(files);
      await end(tester);
    });

    testWidgets('a connection waits until the one that is ending is gone',
        (tester) async {
      goes = const Duration(milliseconds: 400);
      final first = await connect();
      await hide(first);
      await tester.pump(life);
      await tester.pump(const Duration(milliseconds: 10));
      expect(closed, [first]);
      int? second;
      unawaited(connect().then((id) => second = id));
      await tester.pump(const Duration(milliseconds: 300));
      expect(there, {first});
      expect(second, isNull);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(second, isNotNull);
      expect(there, {second});
      await end(tester);
    });

    testWidgets('connecting at any moment around the end leaves nobody behind',
        (tester) async {
      goes = const Duration(milliseconds: 30);
      var id = await connect();
      for (var ms = -40; ms <= 200; ms += 7) {
        delay = Duration.zero;
        await hide(id);
        // Each answer of the system takes its time.
        delay = const Duration(milliseconds: 9);
        await tester.pump(life + Duration(milliseconds: ms));
        int? next;
        unawaited(connect().then((id) => next = id));
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(next, isNotNull, reason: '$ms');
        expect(there, {next}, reason: '$ms');
        id = next!;
        await show(id);
      }
      delay = Duration.zero;
      await end(tester);
    });

    testWidgets('closing and connecting quickly stays in one window',
        (tester) async {
      final id = await connect();
      for (var i = 0; i < 10; i++) {
        await hide(id);
        await tester.pump(const Duration(milliseconds: 20));
        expect(await connect(), id);
        await show(id);
      }
      await tester.pump(life * 2);
      expect(closed, isEmpty);
      await end(tester);
    });

    testWidgets('a request that Windows ignores is made again', (tester) async {
      lost = 2;
      final id = await connect();
      await hide(id);
      await tester.pump(life);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(closed, [id, id, id]);
      expect(there, isEmpty);
      await end(tester);
    });

    testWidgets('one that was forgotten is found', (tester) async {
      // As many requests get lost as are made before it is given up.
      lost = 25;
      final id = await connect();
      await hide(id);
      await tester.pump(life);
      for (var i = 0; i < 130; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(closed, hasLength(25));
      expect(there, {id});
      await tester.pump(sweep * 2);
      await tester.pump(moment);
      expect(there, isEmpty);
      await end(tester);
    });

    testWidgets('all go at once at the end of the program', (tester) async {
      final first = await connect();
      final second = (await manager.newFileTransfer('444')).windowId;
      await hide(first);
      goes = moment;
      await manager.closeAllSubWindows();
      expect(closed, unorderedEquals([first, second]));
      await tester.pump(const Duration(seconds: 6));
      expect(there, isEmpty);
      shown.clear();
      await end(tester);
    });
  });

  testWidgets('the link of the tray icon opens the settings', (tester) async {
    await _pump(tester, const Size(1180, 740), Brightness.light);
    final tabs = Get.find<DesktopTabController>();
    expect(tabs.state.value.selectedTabInfo.key, kTabLabelHomePage);
    // Twice: the second time they are open, but the home page is in front.
    for (var i = 0; i < 2; i++) {
      _windowCalls.clear();
      // Not handled: at a start the main window is then shown.
      expect(handleUriLink(uri: Uri.parse('adadesk://settings')), isFalse);
      await _settle(tester);
      expect(tabs.state.value.selectedTabInfo.key, kTabLabelSettingPage);
      expect(tabs.state.value.tabs, hasLength(2));
      expect(find.byType(DesktopSettingPage).hitTestable(), findsOneWidget);
      expect(_windowCalls, contains('show'));
      expect(_windowCalls, contains('focus'));
      tabs.jumpToByKey(kTabLabelHomePage);
      await _settle(tester);
    }
    expect(urlLinkToCmdArgs(Uri.parse('adadesk://123456789')),
        ['--connect', '123456789']);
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
    expect(find.byType(VitrinBoxesCard).hitTestable(), findsOneWidget);
    _bind.options['stop-service'] = 'Y';
    await _settle(tester);
    expect(find.text('Bağlantıya kapalı'), findsOneWidget);
    // The one-time password, which cannot be renewed now.
    await tester.runAsync(() async => gFFI.serverModel.updatePasswordModel());
    await _settle(tester);
    expect(find.text('Kapalı'), findsOneWidget);
    expect(find.byTooltip('Parolayı yenile'), findsNothing);
    expect(find.text('Şu an kimse bu bilgisayara bağlanamaz.'), findsOneWidget);
    expect(find.text(AdaStrings.tr.tellThisNumber), findsNothing);
    await tester.tap(find.text('Aç'));
    await _settle(tester);
    expect(_bind.options['stop-service'], isNot('Y'));
    expect(find.text(AdaStrings.tr.tellThisNumber), findsOneWidget);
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
    await tester.tap(find.text('Hava, Lefkoşa').hitTestable());
    await _settle(tester);
    await tester.tap(find.text('İskele'));
    await _settle(tester);
    await tester.tap(find
        .descendant(
            of: find.byType(AdaInfoCard), matching: find.byTooltip('Kapat'))
        .hitTestable());
    await _settle(tester);
    expect(find.text('Bu gece kısa bir bakım var').hitTestable(), findsNothing);
    expect(_bind.local['vitrin-sec-hava'], 'iskele');
    expect(_bind.local['vitrin-kapali'], 'bakim-1');
    await _close(tester);

    // The next start.
    AdaVitrinState.instance = AdaVitrinState(newFeed: _newFeed);
    await _pump(tester, const Size(1180, 740), Brightness.light);
    expect(find.text('Bu gece kısa bir bakım var').hitTestable(), findsNothing);
    expect(find.text('Hava, İskele').hitTestable(), findsOneWidget);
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
        expect(find.byType(VitrinBoxesCard), findsNothing);
        expect(find.textContaining('Eski'), findsNothing);
        expect(find.textContaining('KKTC'), findsNothing);
        await _close(tester);
      }
    }
  });

  testWidgets('main window: boxes at the left, both lists at the right',
      (tester) async {
    _feedJson = previewFeedJson;
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      for (final (size, count) in const [
        (Size(1920, 1080), 5),
        (Size(1180, 870), 5),
        (Size(1280, 720), 3),
        (Size(1165, 730), 4),
        (Size(1180, 619), 3),
        (Size(1180, 560), 2),
      ]) {
        final boundary = await _pump(tester, size, brightness);
        await _loadPeers(tester);
        expect(tester.takeException(), isNull);
        final panel = find.byType(VitrinPanelCard);
        final boxes = find.byType(VitrinBoxesCard).hitTestable();
        expect(tester.getRect(boxes).right, lessThan(size.width / 2));
        expect(tester.getRect(boxes).bottom, lessThanOrEqualTo(size.height));
        expect(find.text('Ücretsiz ilan ver'), findsNothing);
        final list = tester
            .state<ScrollableState>(
                find.descendant(of: panel, matching: find.byType(Scrollable)))
            .position;
        // The same number of whole rows in both, and nothing to scroll to.
        expect(list.maxScrollExtent, 0, reason: '$size');
        final rows =
            find.descendant(of: panel, matching: find.byType(VitrinRow));
        expect(rows, findsNWidgets(2 * count), reason: '$size');
        final second = tester.getRect(find.text('İlanlar'));
        expect(tester.getRect(rows.at(count - 1)).bottom,
            lessThanOrEqualTo(second.top));
        expect(tester.getRect(rows.at(count)).top,
            greaterThanOrEqualTo(second.bottom));
        expect(
            tester.getRect(rows.last).bottom,
            lessThanOrEqualTo(
                tester.getRect(find.byType(VitrinMainButton)).top));
        await _save(tester, boundary,
            'ana-$name-${size.width.round()}x${size.height.round()}');
        await _close(tester);
      }
    }
  });

  testWidgets('a narrow window has one card with everything in it',
      (tester) async {
    for (final (size, rows) in const [
      (Size(1024, 768), 4),
      (Size(960, 640), 2),
      (Size(800, 560), 0),
    ]) {
      final boundary = await _pump(tester, size, Brightness.light);
      await _loadPeers(tester);
      expect(tester.takeException(), isNull);
      final card = find.byType(VitrinBoxesCard).hitTestable();
      expect(card, findsOneWidget);
      expect(tester.widget<VitrinBoxesCard>(card).rows, rows, reason: '$size');
      expect(find.byType(VitrinBrandLine).hitTestable(), findsOneWidget);
      for (final box in ['Dolar', 'Sterlin', 'Benzin 95', 'Hava, Lefkoşa']) {
        expect(find.text(box).hitTestable(), findsOneWidget);
      }
      expect(find.text('Tümünü gör').hitTestable(),
          rows > 0 ? findsOneWidget : findsNothing);
      expect(tester.getRect(card).bottom, lessThanOrEqualTo(size.height - 16));
      await _save(tester, boundary,
          'ana-dar-${size.width.round()}x${size.height.round()}');
      await _close(tester);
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
    expect(find.byType(VitrinBannerCard), findsNothing);
    expect(find.textContaining('KKTC'), findsNothing);
    await _close(tester);
  });

  // The pictures of the web site.
  testWidgets('promotional pictures', (tester) async {
    _feedJson = promoFeedJson;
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
    expect(await after(1, 0), AdaStatus.offline);
    expect(await after(5, 1), AdaStatus.ready);
    // Without a network the core waits and says no more than that.
    expect(await after(1, 0), AdaStatus.connecting);
    expect(await after(10, 0), AdaStatus.offline);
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
    expect(find.byType(VitrinBoxesCard), findsNothing);
    await _close(tester);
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
    for (final name in [_tr('Transfer file'), 'Onay iste']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    for (final name in [_tr('View camera'), _tr('TCP tunneling')]) {
      expect(find.text(name), findsNothing, reason: name);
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

  testWidgets('advanced settings are out of sight until asked for',
      (tester) async {
    const s = AdaStrings.tr;
    addTearDown(() => _bind
      ..isInstalled = false
      ..options['approve-mode'] = 'click'
      ..local.remove(kAdaAdvancedSettingsOption));
    final advancedGeneral = [
      _tr('Recording'),
      _tr('Other'),
      _tr('Keyboard shortcuts'),
      _tr('Enable TCP hole punching'),
      _tr('Adaptive bitrate'),
      _tr('Reuse one connection for port forwarding'),
      _tr('Use texture rendering'),
    ];
    final advancedSafety = [
      _tr('Enable direct IP access'),
      _tr('Use IP Whitelisting'),
      _tr('Use ID whitelisting'),
      '2FA',
    ];
    void expectAll(List<String> texts, Matcher matcher) {
      for (final text in texts) {
        expect(find.text(text), matcher, reason: text);
      }
    }

    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      _bind.options['approve-mode'] = 'click';
      _bind.local.remove(kAdaAdvancedSettingsOption);
      final boundary = await _pump(tester, const Size(800, 1900), brightness);
      await tester.tap(find.byTooltip('Ayarlar').first);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(_tr('Theme')), findsOneWidget);
      expect(find.text(_tr('Language')), findsOneWidget);
      expectAll(advancedGeneral, findsNothing);
      expect(find.text(_tr('Network')), findsNothing);
      tester.view.physicalSize = const Size(800, 640) * 2;
      await _settle(tester);
      await _save(tester, boundary, 'gercek-ayar-sade-genel-$name');
      tester.view.physicalSize = const Size(800, 1900) * 2;
      await _settle(tester);

      await tester.tap(find.text(_tr('Security')).first);
      await _settle(tester);
      expectAll(advancedSafety, findsNothing);
      expect(find.text(_tr('Deny LAN discovery')), findsOneWidget);
      // A second step belongs to the password.
      _bind.options['approve-mode'] = 'password';
      await gFFI.serverModel.updatePasswordModel();
      await _settle(tester);
      expect(find.text('2FA'), findsOneWidget);
      _bind.options['approve-mode'] = 'click';
      await gFFI.serverModel.updatePasswordModel();
      await _settle(tester);
      expect(find.text('2FA'), findsNothing);
      await _save(tester, boundary, 'gercek-ayar-sade-guvenlik-$name');

      // On: everything is where it was, and no other setting is written.
      await tester.tap(find.text(_tr('General')).first);
      await _settle(tester);
      final options = {..._bind.options}, local = {..._bind.local};
      await tester.tap(find.text(s.showAdvancedSettings));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(_bind.options, options);
      expect(_bind.local, {...local, kAdaAdvancedSettingsOption: 'Y'});
      expectAll(advancedGeneral, findsOneWidget);
      await tester.tap(find.text(_tr('Security')).first);
      await _settle(tester);
      expectAll(advancedSafety, findsOneWidget);
      await tester.tap(find.text(_tr('Network')).first);
      await _settle(tester);
      expect(find.textContaining('Socks5'), findsOneWidget);
      // And off again.
      await tester.tap(find.text(_tr('General')).first);
      await _settle(tester);
      await tester.tap(find.text(s.showAdvancedSettings));
      await _settle(tester);
      expectAll(advancedGeneral, findsNothing);
      expect(find.text(_tr('Network')), findsNothing);
      await _close(tester);
    }
  });

  testWidgets('an advanced security setting in use is never hidden',
      (tester) async {
    final rdp =
        find.text(_tr('Enable RDP session sharing'), skipOffstage: false);
    final direct = find.text(_tr('Enable direct IP access'));
    final all = [
      rdp,
      direct,
      find.text(_tr('Use IP Whitelisting')),
      find.text(_tr('Use ID whitelisting')),
      find.text('2FA'),
    ];
    void reset() {
      _bind
        ..has2fa = false
        ..sharesRdp = false;
      for (final key in [
        kOptionDirectServer,
        kOptionWhitelist,
        kOptionIdWhitelist
      ]) {
        _bind.options.remove(key);
      }
    }

    addTearDown(reset);
    for (final (i, turnOn) in [
      () => _bind.sharesRdp = true,
      () => _bind.options[kOptionDirectServer] = 'Y',
      () => _bind.options[kOptionWhitelist] = '10.0.0.1',
      () => _bind.options[kOptionIdWhitelist] = '148302577',
      () => _bind.has2fa = true,
    ].indexed) {
      reset();
      turnOn();
      await _pump(tester, const Size(800, 1900), Brightness.light);
      await tester.tap(find.byTooltip('Ayarlar').first);
      await _settle(tester);
      await tester.tap(find.text(_tr('Security')).first);
      await _settle(tester);
      for (final (j, setting) in all.indexed) {
        expect(setting, i == j ? findsOneWidget : findsNothing,
            reason: '$i $j');
      }
      if (i == 1) {
        // It can be turned on again where it was turned off.
        await tester.tap(direct);
        await _settle(tester);
        expect(_bind.options[kOptionDirectServer], isNot('Y'));
        expect(direct, findsOneWidget);
      }
      await _close(tester);
    }
  });

  testWidgets('the switch for being reachable asks before it is turned off',
      (tester) async {
    const s = AdaStrings.tr;
    addTearDown(() => _bind.options.remove('stop-service'));
    final boundary =
        await _pump(tester, const Size(800, 640), Brightness.light);
    await tester.tap(find.byTooltip('Ayarlar').first);
    await _settle(tester);
    expect(find.text(s.reachableText), findsOneWidget);
    await tester.tap(find.text(s.reachable));
    await _settle(tester);
    expect(find.text(s.unreachableTitle), findsOneWidget);
    await _save(tester, boundary, 'gercek-ayar-kapatma-sorusu');
    await tester.tap(find.text('Vazgeç'));
    await _settle(tester);
    expect(find.text(s.unreachableTitle), findsNothing);
    expect(_bind.options['stop-service'] ?? '', isNot('Y'));
    await tester.tap(find.text(s.reachable));
    await _settle(tester);
    await tester.tap(find.text('Kapat'));
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(_bind.options['stop-service'], 'Y');
    // Turned on again without a question.
    await tester.tap(find.text(s.reachable));
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect(find.text(s.unreachableTitle), findsNothing);
    expect(_bind.options['stop-service'], isNot('Y'));
    await _close(tester);
  });

  testWidgets('every page of the settings', (tester) async {
    _bind.options['approve-mode'] = 'password';
    _bind.local[kAdaAdvancedSettingsOption] = 'Y';
    addTearDown(() => _bind
      ..options['approve-mode'] = 'click'
      ..local.remove(kAdaAdvancedSettingsOption));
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
    // It goes by itself too.
    await session('c');
    expect(find.byType(AdaSessionEnd), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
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
      expect(
          find.text('İpek Şahin (148\u00a0302\u00a0577) '
              'bu bilgisayara bağlanmak istiyor'),
          findsOneWidget);
      expect(find.text(AdaStrings.tr.requestScreen), findsOneWidget);
      expect(find.text('İ'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(AdaRequestHeader),
              matching: find.byTooltip('İpek Şahin')),
          findsOneWidget);
      expect(_kind(tester, 'Kabul et'), AdaButtonKind.primary);
      expect(_kind(tester, 'Reddet'), AdaButtonKind.danger);
      await _fit(tester);
      await _save(tester, boundary, 'gercek-istek-$name');
      // The permissions are there, with their names, once asked for.
      expect(find.byType(AdaSwitchRow), findsNothing);
      final low = _windowSize!.height;
      final accept = tester.getRect(find.text('Kabul et'));
      await tester.tap(find.text('İzinleri değiştir'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(_windowSize!.height, greaterThan(low + 200));
      expect(tester.getRect(find.text('Kabul et')), accept);
      await _fit(tester);
      await _save(tester, boundary, 'gercek-istek-izinler-$name');
      // The sentence follows the switch.
      _bind.calls.clear();
      await tester.tap(find.text(_tr('Enable keyboard/mouse')));
      await _settle(tester);
      expect(_bind.calls, ['cmSwitchPermission 1 keyboard false']);
      expect(find.text(AdaStrings.tr.requestScreen), findsNothing);
      expect(find.text(AdaStrings.tr.requestScreenNoInput), findsOneWidget);
      expect(find.text('Açık izinler: Pano, Ses'), findsOneWidget);
      // So does the line under it, down to the last one.
      for (final label in ['Enable clipboard', 'Enable audio']) {
        await tester.tap(find.text(_tr(label)));
        await _settle(tester);
      }
      expect(find.textContaining('Açık izinler'), findsNothing);
      expect(find.text(AdaStrings.tr.requestScreenOnly), findsOneWidget);
      await tester.tap(find.text('İzinleri değiştir'));
      await _settle(tester);
      expect(_windowSize!.height, closeTo(low, 40));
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
      // It stays in sight, smaller.
      expect(_windowCalls, isNot(contains('minimize')));
      expect(_windowSize!.width, 300);
      expect(_windowSize!.height, lessThan(230));
      expect(_requests, ['GET /akis.json']);
      expect(find.byType(AdaSessionEnd), findsNothing);
      expect(find.text('İpek Şahin bağlı'), findsOneWidget);
      expect(find.text('Sohbet'), findsOneWidget);
      expect(_kind(tester, _tr('Disconnect')), AdaButtonKind.dangerFilled);
      await _fit(tester);
      await _save(tester, boundary, 'gercek-bagli-$name');
      await tester.tap(find.text('İzinler'));
      await _settle(tester);
      await _fit(tester);
      for (final (key, permission) in const [
        ('Enable keyboard/mouse', 'keyboard'),
        ('Enable clipboard', 'clipboard'),
        ('Enable audio', 'audio'),
      ]) {
        await tester.tap(find.text(_tr(key)));
        await _settle(tester);
        expect(_bind.calls.last, 'cmSwitchPermission 2 $permission false');
      }
      await tester.tap(find.text(_tr('Enable file transfer')));
      await _settle(tester);
      expect(_bind.calls.last, 'cmSwitchPermission 2 file true');
      await _fit(tester);
      await _save(tester, boundary, 'gercek-bagli-izinler-$name');
      // No time for the taskbar either.
      await tester.pump(const Duration(seconds: 4));
      expect(_windowCalls, isNot(contains('minimize')));

      // A second one; the first ends without a card.
      await _connection(tester, 3, authorized: true, file: true, name: 'Ofis');
      expect(tester.takeException(), isNull);
      // Told from a tab of the screen.
      expect(find.text('Dosya · Ofis'), findsOneWidget);
      await _fit(tester);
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

      // A new request takes its place and its end does not close the window.
      await _connection(tester, 4);
      expect(find.byType(AdaSessionEnd), findsNothing);
      _windowCalls.clear();
      await tester.pump(const Duration(seconds: 61));
      expect(_windowCalls, isNot(contains('close')));

      // It goes by itself.
      gFFI.serverModel.sendLoginResponse(gFFI.serverModel.clients.first, true);
      await _settle(tester);
      await _disconnected(tester, 4);
      expect(find.byType(AdaSessionEnd), findsOneWidget);
      expect(_windowCalls, isNot(contains('close')));
      await tester.pump(const Duration(seconds: 2));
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
      expect(_windowCalls, isNot(contains('close')));
      _bind.calls.clear();
      await tester.pump(const Duration(seconds: 2));
      expect(_bind.calls, ['cmRemoveDisconnectedConnection 6']);
      expect(gFFI.serverModel.clients, isEmpty);
      expect(_windowCalls, contains('close'));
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

  testWidgets('permissions that do not fit can be scrolled to', (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    final boundary = await _pump(tester, const Size(300, 490), Brightness.light,
        home: const DesktopServerPage());
    final bar = find
        .byWidgetPredicate((w) => w is Scrollbar && w.thumbVisibility == true);
    await _connection(tester, 61);
    await _fit(tester);
    await tester.tap(find.text('İzinleri değiştir'));
    await _settle(tester);
    // The window stays as low as it was: a small screen.
    expect(bar, findsOneWidget);
    await _save(tester, boundary, 'gercek-istek-izinler-alcak');
    final last = find.byType(AdaSwitchRow).last;
    expect(last.hitTestable(), findsNothing);
    await tester.drag(find.text(AdaStrings.tr.requestScreen).hitTestable(),
        const Offset(0, -600));
    await _settle(tester);
    expect(last.hitTestable(), findsOneWidget);
    await _disconnected(tester, 61);
    await _close(tester);
  });

  testWidgets('files of a session stay behind, and end with it',
      (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    await _pump(tester, const Size(300, 490), Brightness.light,
        home: const DesktopServerPage());
    final tabs = gFFI.serverModel.tabController.state.value;
    await _connection(tester, 51, authorized: true, name: 'Enez1');
    await _connection(tester, 52, authorized: true, file: true, name: 'Enez1');
    expect(tabs.tabs, hasLength(2));
    expect(tabs.selectedTabInfo.key, '51');
    expect(find.text('Enez1 bağlı'), findsOneWidget);
    expect(find.text(_tr('Chat')), findsOneWidget);
    // What happens in the tab that nobody has seen yet is listed all the same.
    gFFI.cmFileModel.onFileTransferLog({
      'create_dir':
          jsonEncode({'id': 1, 'connId': 52, 'path': 'C:/yeni', 'dir': true})
    });
    expect(gFFI.serverModel.clients.last.unreadChatMessageCount.value, 1);
    for (final (id, end) in [
      (2, {'error': 'skipped'}),
      (3, {'cancel': true})
    ]) {
      gFFI.cmFileModel.onFileTransferLog({
        'transfer': jsonEncode({
          'connId': 52,
          'id': id,
          'dataSource': 'a',
          'totalSize': 9,
          'finishedSize': 3,
          ...end
        })
      });
    }
    // Both names whole, beside each other.
    for (final label in ['Enez1', 'Dosya · Enez1']) {
      final tab = find.text(label).hitTestable().first;
      expect(tester.renderObject<RenderParagraph>(tab).didExceedMaxLines,
          isFalse,
          reason: label);
    }
    gFFI.serverModel.clients.last.unreadChatMessageCount.value = 0;
    // Connected before its page is first seen.
    gFFI.serverModel.clients.last.since =
        DateTime.now().subtract(const Duration(minutes: 5));

    Future<void> disconnect() async {
      _bind.calls.clear();
      await tester.tap(find.text(_tr('Disconnect')).hitTestable());
      await _settle(tester);
    }

    gFFI.serverModel.jumpTo(52);
    await _settle(tester);
    expect(find.textContaining('00:05:0').hitTestable(), findsOneWidget);
    expect([for (final log in gFFI.cmFileModel.currentJobTable) log.display()],
        [_tr('Finished'), _tr('Skipped'), 'İptal edildi']);
    await disconnect();
    expect(_bind.calls, ['cmCloseConnection 51', 'cmCloseConnection 52']);

    // One that has to be accepted comes to the front; refusing it ends nothing
    // else.
    await _connection(tester, 53, file: true);
    expect(tabs.selectedTabInfo.key, '53');
    _bind.calls.clear();
    await tester.tap(find.text('Reddet').hitTestable());
    await _settle(tester);
    expect(_bind.calls, ['cmCloseConnection 53']);
    await _disconnected(tester, 53);

    // Files without the screen: only themselves.
    await _disconnected(tester, 51);
    await _disconnected(tester, 52);
    await _connection(tester, 54, authorized: true, file: true);
    expect(tabs.selectedTabInfo.key, '54');
    await disconnect();
    expect(_bind.calls, ['cmCloseConnection 54']);
    await _disconnected(tester, 54);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('files have ended, the screen goes on', (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    await _pump(tester, const Size(300, 490), Brightness.light,
        home: const DesktopServerPage());
    await _connection(tester, 41, authorized: true);
    await _connection(tester, 42, authorized: true, name: 'Ofis');
    await _connection(tester, 43, authorized: true, file: true);
    final tabs = gFFI.serverModel.tabController.state.value;
    gFFI.serverModel.jumpTo(43);
    await _settle(tester);
    _windowCalls.clear();
    gFFI.serverModel.onClientRemove({'id': '43', 'close': 'false'});
    // At once in front, the other tab a moment later.
    expect(tabs.selectedTabInfo.key, '41');
    await _settle(tester);
    expect(find.text('İpek Şahin bağlı'), findsOneWidget);
    expect(tabs.tabs, hasLength(3));
    gFFI.serverModel.jumpTo(42);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    expect([for (final t in tabs.tabs) t.key], ['41', '42']);
    // The user's choice stays.
    expect(tabs.selectedTabInfo.key, '42');
    expect(_windowCalls, isNot(contains('close')));
    await _disconnected(tester, 41);
    await _disconnected(tester, 42);
    await _close(tester);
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
    await _fit(tester);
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // The second click of a double click.
    for (final button in ['Disconnect', 'Elevate']) {
      await tester.tap(find.text(_tr(button)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }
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
    expect(tester.getSize(end).width, greaterThan(120));
    expect(
        tester
            .widgetList<AdaButton>(find.byType(AdaButton).hitTestable())
            .where((b) =>
                b.kind == AdaButtonKind.dangerFilled ||
                b.kind == AdaButtonKind.primary),
        hasLength(1));
    await _fit(tester);
    await _save(tester, boundary, 'gercek-bagli-dolu');
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 800)));
    _bind.calls.clear();
    await tester.tap(find.text(_tr('Elevate')));
    await _settle(tester);
    await tester.tap(find.text(_tr('Disconnect')));
    await _settle(tester);
    expect(_bind.calls, ['cmElevatePortable 9', 'cmCloseConnection 9']);
    client.disconnected = true;
    await _disconnected(tester, 9);
    await _close(tester);
  });

  testWidgets('connection window says what is asked for', (tester) async {
    desktopType = DesktopType.cm;
    addTearDown(() => desktopType = null);
    // As wide as Windows leaves it.
    final boundary = await _pump(tester, const Size(284, 481), Brightness.light,
        home: const DesktopServerPage());
    const s = AdaStrings.tr;
    Future<void> check(int id, String text, {bool permissions = true}) async {
      expect(tester.takeException(), isNull);
      expect(find.text(text), findsOneWidget);
      expect(find.text(s.changePermissions),
          permissions ? findsOneWidget : findsNothing);
      await _fit(tester);
      await _save(tester, boundary, 'gercek-istek-tur-$id');
      await _disconnected(tester, id);
    }

    await _connection(tester, 31,
        keyboard: false, clipboard: false, audio: false);
    expect(find.textContaining('Açık izinler'), findsNothing);
    await check(31, s.requestScreenOnly);
    // No mouse and keyboard, but files: not "only" the screen.
    await _connection(tester, 37,
        keyboard: false, clipboard: false, audio: false, filePaste: true);
    expect(find.textContaining('yalnız'), findsNothing);
    expect(find.text('Açık izinler: ${_tr('Enable file transfer')}'),
        findsOneWidget);
    await check(37, s.requestScreenNoInput);
    // And once connected.
    await _connection(tester, 38, authorized: true, filePaste: true);
    final summary = find.text('Açık izinler: Klavye ve fare, Pano, Ses, '
        'Dosya aktarımı');
    expect(summary, findsOneWidget);
    await _fit(tester);
    await tester.tap(find.text('İzinler'));
    await _settle(tester);
    await _fit(tester);
    await tester.tap(find.text('Pano'));
    await _settle(tester);
    await tester.tap(find.text('İzinler'));
    await _settle(tester);
    expect(summary, findsNothing);
    expect(find.text('Açık izinler: Klavye ve fare, Ses, Dosya aktarımı'),
        findsOneWidget);
    await _disconnected(tester, 38);
    await _connection(tester, 32, file: true);
    expect(find.text(_tr('Transfer file')), findsOneWidget);
    await check(32, s.requestFiles, permissions: false);
    await _connection(tester, 33, terminal: true);
    await check(33, s.requestTerminal, permissions: false);
    await _connection(tester, 34, portForward: 'localhost:22');
    expect(find.textContaining('localhost:22'), findsOneWidget);
    await check(34, s.requestTunnel, permissions: false);
    // A name cannot push the number away.
    await _connection(tester, 35, name: 'Destek \n\u202e' * 20);
    expect(find.textContaining('(148\u00a0302\u00a0577) bu bilgisayara'),
        findsOneWidget);
    await check(35, s.requestScreen);

    // Where the permissions are fixed, the switches do nothing.
    _bind.builtin[kOptionEnablePermChangeInAcceptWindow] = 'N';
    addTearDown(
        () => _bind.builtin.remove(kOptionEnablePermChangeInAcceptWindow));
    await _connection(tester, 36);
    await tester.tap(find.text('İzinler'));
    await _settle(tester);
    await _fit(tester);
    _bind.calls.clear();
    await tester.tap(find.text(_tr('Enable audio')));
    await _settle(tester);
    expect(_bind.calls, isEmpty);
    await _disconnected(tester, 36);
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

  testWidgets('before a session begins', (tester) async {
    desktopType = DesktopType.remote;
    addTearDown(() => desktopType = null);
    final boundary = await _pump(
        tester, const Size(1000, 640), Brightness.light,
        home: const Scaffold());
    final session = SessionID('123e4567-e89b-12d3-a456-426614174000');
    enterPasswordDialog(session, gFFI.dialogManager);
    await _settle(tester);
    expect(find.text('Parola gerekli'), findsOneWidget);
    expect(find.text('Parolayı yaz ya da karşıdakinin kabul etmesini bekle.'),
        findsOneWidget);
    await _save(tester, boundary, 'gercek-parola-sor');
    showWaitAcceptDialog(
        session,
        'wait-remote-accept-nook',
        'Prompt',
        'Please wait for the remote side to accept your session request...',
        gFFI.dialogManager);
    await _settle(tester);
    expect(find.text('Bağlanıyor'), findsOneWidget);
    expect(find.text('Bilgi'), findsNothing);
    expect(tester.takeException(), isNull);
    gFFI.dialogManager.dismissAll();
    await _settle(tester);
    // The names of the tabs.
    expect(getDesktopTabLabel('537928826', ''), '537 928 826');
    expect(getDesktopTabLabel('537928826', 'Ofis'), 'Ofis');
  });

  testWidgets('a connection that fails can be tried again', (tester) async {
    desktopType = DesktopType.remote;
    addTearDown(() => desktopType = null);
    final boundary = await _pump(
        tester, const Size(1000, 640), Brightness.light,
        home: const Scaffold());
    final session = gFFI.sessionId;
    Future<void> message(String text) async {
      gFFI.ffiModel.handleMsgBox({
        'type': 'error',
        'title': 'Connection Error',
        'text': text,
        'link': '',
        'hasRetry': ''
      }, session, '123456789');
      await _settle(tester);
    }

    final retry = find.text(_tr('Retry'));
    expect(_tr('Retry'), 'Tekrar dene');
    await message('Remote desktop is offline');
    expect(find.text(_tr('OK')), findsOneWidget);
    await _save(tester, boundary, 'gercek-tekrar-dene');
    _bind.calls.clear();
    await tester.tap(retry);
    await _settle(tester);
    expect(_bind.calls, ['sessionReconnect $session false']);
    expect(retry, findsNothing);

    for (final text in ['ID does not exist', 'Closed manually by the peer']) {
      await message(text);
      expect(find.text(_tr('OK')), findsOneWidget, reason: text);
      expect(retry, findsNothing, reason: text);
    }
    gFFI.ffiModel.pi.isSet.value = true;
    final removed = <String>[];
    Get.delete<DesktopTabController>();
    final tabs = Get.put(DesktopTabController(
        tabType: DesktopTabType.remoteScreen,
        onRemoved: (_, id) => removed.add(id)));
    addTearDown(() => Get.delete<DesktopTabController>());
    gFFI.id = '123456789';
    addTearDown(() => gFFI.id = '');
    for (final key in [gFFI.id, '2']) {
      tabs.state.value.tabs.add(TabInfo(
          key: key, label: key, page: SizedBox(key: ValueKey(key))));
    }
    // An error stays, an end goes by itself.
    await message('Closed manually by the peer');
    expect(find.text('Bağlantı sona erdi'), findsOneWidget);
    expect(retry, findsNothing);
    await message('Reset by the peer');
    await tester.pump(const Duration(seconds: 20));
    expect(find.text(_tr('OK')), findsOneWidget);
    expect(removed, isEmpty);
    await message('Closed manually by the peer');
    expect(removed, isEmpty);
    await tester.pump(kAdaEndedTabStays);
    await _settle(tester);
    expect(removed, ['123456789']);
    expect(find.text('Bağlantı sona erdi'), findsNothing);
    gFFI.ffiModel.pi.isSet.value = false;
  });

  testWidgets('toolbar of a session', (tester) async {
    // A session window is not the main one.
    desktopType = DesktopType.remote;
    addTearDown(() => desktopType = null);
    initSharedStates('148302577');
    gFFI
      ..id = '148302577'
      ..connType = ConnType.defaultConn;
    gFFI.ffiModel.pi.isSet.value = true;
    // Left closed by an earlier session.
    _bind.toggles.add(kOptionCollapseToolbar);
    addTearDown(() {
      _bind.toggles.clear();
      _bind.flutterOptions.clear();
    });
    late void Function(bool) enterImage;
    Future<GlobalKey> open(ToolbarState state, Brightness brightness) =>
        _pump(tester, const Size(900, 300), brightness,
            home: Scaffold(
              body: ChangeNotifierProvider.value(
                value: gFFI.recordingModel,
                child: RemoteToolbar(
                  key: ObjectKey(state),
                  id: '148302577',
                  ffi: gFFI,
                  state: state,
                  onEnterOrLeaveImageSetter: (_, f) =>
                      enterImage = f as void Function(bool),
                  onEnterOrLeaveImageCleaner: (_) {},
                  setRemoteState: (f) => f(),
                ),
              ),
            ));
    final end = find.text('Bağlantıyı kes'), send = find.text('Dosya gönder');
    for (final (name, brightness) in const [
      ('acik', Brightness.light),
      ('koyu', Brightness.dark)
    ]) {
      _bind.calls.clear();
      final state = ToolbarState();
      final boundary = await open(state, brightness);
      expect(tester.takeException(), isNull);
      expect(state.pin, isTrue);
      expect(_bind.calls.single, contains(kOptionCollapseToolbar));
      // "End" is the last one, and nothing closes by itself.
      for (final button in [end, send]) {
        expect(button.hitTestable(), findsOneWidget);
      }
      expect(tester.getCenter(end).dx, greaterThan(tester.getCenter(send).dx));
      enterImage(true);
      await tester.pump(const Duration(seconds: 6));
      await _settle(tester);
      expect(end.hitTestable(), findsOneWidget);
      await _save(tester, boundary, 'gercek-cubuk-$name');
      _bind.calls.clear();
      await tester.tap(send);
      await _settle(tester);
      expect(_bind.calls, contains(startsWith('mainHandleRelayId 148302577')));
      // Closed by hand it is one word.
      await tester.tap(find.byIcon(Icons.expand_less));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(end, findsNothing);
      expect(find.byIcon(Icons.fullscreen), findsNothing);
      await _save(tester, boundary, 'gercek-cubuk-kapali-$name');
      await tester.tap(find.text('Menü'));
      await _settle(tester);
      expect(end.hitTestable(), findsOneWidget);
      await _close(tester);
    }

    // What nobody but an expert knows is out of sight until asked for.
    addTearDown(() => _bind.local.remove(kAdaAdvancedSettingsOption));
    for (final advanced in [false, true]) {
      await AdaAdvancedSettings.instance.show(advanced);
      await open(ToolbarState(), Brightness.light);
      expect(find.byTooltip('Sürükleyip taşı'), findsOneWidget);
      await tester.tap(find.byTooltip(_tr('Keyboard Settings')));
      await _settle(tester);
      expect(find.text(_tr('View Mode')), findsOneWidget);
      for (final text in [_tr('Legacy mode'), _tr('Map mode'), 'Kaynak 1']) {
        expect(find.text(text), advanced ? findsOneWidget : findsNothing);
      }
      expect(tester.takeException(), isNull);
      await _close(tester);
    }

    // Who has taken the pin off keeps the old way.
    _bind.toggles.clear();
    _bind.flutterOptions[kOptionRemoteMenubarState] = '{"pin":false}';
    final state = ToolbarState();
    await open(state, Brightness.light);
    expect(state.pin, isFalse);
    expect(end.hitTestable(), findsOneWidget);
    enterImage(true);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    expect(find.text('Menü'), findsOneWidget);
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

  testWidgets('lists of files', (tester) async {
    desktopType = DesktopType.fileTransfer;
    addTearDown(() => desktopType = null);
    const long = r'C:\Users\sinama\Desktop\Uzun bir klasör adı 2026-2027';
    final sides = [
      gFFI.fileModel.localController,
      gFFI.fileModel.remoteController
    ];
    void show(String path, List<Entry> entries) {
      for (final side in sides) {
        side.options.value.isWindows = true;
        side.directory.value = FileDirectory()
          ..path = path
          ..entries = entries
          ..format(true);
      }
    }

    final time = DateTime(2027, 1, 1, 18, 55, 7).millisecondsSinceEpoch ~/ 1000;
    Entry entry(String name, int type, int size) => Entry()
      ..name = name
      ..entryType = type
      ..size = size
      ..modifiedTime = time;
    for (final (width, name) in [
      (1024.0, 'dosya-1024'),
      (800.0, 'dosya-800'),
      (1600.0, 'dosya-1600')
    ]) {
      show(r'C:\Users\sinama\Desktop', [
        entry('AdaDesk.exe', 4, (24.73 * 1024 * 1024).round()),
        entry('deneme-belge.txt', 4, 16),
      ]);
      await _pump(tester, Size(width, 700), Brightness.light,
          name: name,
          home: Scaffold(
              body: Row(children: [
            for (final side in sides)
              Expanded(
                  flex: 5,
                  child: FileManagerView(side, gFFI, MouseFocusScope.none.obs)),
            const Spacer(flex: 3),
          ])));
      expect(tester.takeException(), isNull);
      expect(find.text('Masaüstü'), findsNWidgets(2));
      expect(find.text('16 B'), findsNWidgets(2));
      expect(find.text('24,7 MB'), findsNWidgets(2));
      // Nothing of a row is cut.
      if (width >= 1024) {
        for (final text in [
          'deneme-belge.txt',
          '01.01.2027 18:55',
          '24,7 MB'
        ]) {
          final shown = tester.renderObject<RenderParagraph>(find.descendant(
              of: find
                  .text(text == 'deneme-belge.txt' ? text.nonBreaking : text)
                  .first,
              matching: find.byType(RichText)));
          expect(shown.getMaxIntrinsicWidth(double.infinity),
              lessThanOrEqualTo(shown.size.width),
              reason: '$text at $width');
        }
      }

      show(long, [entry('Alt klasör', 3, 0)]);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      // Only the end of the path, and the rest is one click away.
      expect(find.textContaining('Uzun bir'), findsNWidgets(2));
      if (width == 800) expect(find.text('…'), findsNWidgets(2));
    }
    await _close(tester);
    for (final side in sides) {
      side.directory.value = FileDirectory();
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('state of a file transfer', (tester) async {
    await _pump(tester, const Size(300, 300), Brightness.light,
        home: const SizedBox());
    final job = JobProgress()
      ..type = JobType.transfer
      ..state = JobState.done
      ..fileCount = 1
      ..totalSize = 16;
    expect(job.getStatus(), 'Tamamlandı, 1/1 dosya, 16 B');
    job.err = 'cancel';
    expect(job.getStatus(), 'İptal edildi');
    await _close(tester);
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
