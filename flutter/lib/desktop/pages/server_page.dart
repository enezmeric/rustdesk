// original cm window in Sciter version.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/adadesk/files.dart';
import 'package:flutter_hbb/adadesk/cm_window.dart';
import 'package:flutter_hbb/adadesk/session_end.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/theme.dart';
import 'package:flutter_hbb/adadesk/widgets/buttons.dart';
import 'package:flutter_hbb/adadesk/widgets/connection_request.dart';
import 'package:flutter_hbb/adadesk/widgets/session_end.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/audio_input.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/chat_model.dart';
import 'package:flutter_hbb/models/cm_file_model.dart';
import 'package:flutter_hbb/utils/platform_channel.dart';
import 'package:get/get.dart';
import 'package:percent_indicator/linear_percent_indicator.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../common.dart';
import '../../common/widgets/chat_page.dart';
import '../../models/file_model.dart';
import '../../models/platform_model.dart';
import '../../models/server_model.dart';

/// Set only by this window's own close control, and only once the user has confirmed. Any other
/// way the window can go - a session logout closing every window, the window manager, a native
/// title-bar button this app does not draw - leaves it false, which is the honest answer:
/// nothing in that close says who asked for it. It lives at file scope because the control that
/// sets it (`ConnectionManagerState`) and the handler that reads it (`_DesktopServerPageState`)
/// are different widgets.
bool _cmClosedByOperator = false;

class DesktopServerPage extends StatefulWidget {
  const DesktopServerPage({Key? key}) : super(key: key);

  @override
  State<DesktopServerPage> createState() => _DesktopServerPageState();
}

class _DesktopServerPageState extends State<DesktopServerPage>
    with WindowListener, AutomaticKeepAliveClientMixin {
  final tabController = gFFI.serverModel.tabController;

  _DesktopServerPageState() {
    gFFI.ffiModel.updateEventListener(gFFI.sessionId, "");
    Get.put<DesktopTabController>(tabController);
    tabController.onRemoved = (_, id) {
      onRemoveId(id);
    };
  }

  @override
  void initState() {
    windowManager.addListener(this);
    gFFI.serverModel.addListener(_updateSessionEnd);
    super.initState();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    gFFI.serverModel.removeListener(_updateSessionEnd);
    super.dispose();
  }

  // Adadesk: the card of the session end, see adadesk/session_end.dart.
  void _updateSessionEnd() =>
      AdaCmSessionEnd.instance.update(gFFI.serverModel.clients);

  Widget _buildSessionEnd() {
    final end = AdaCmSessionEnd.instance;
    return ListenableBuilder(
      listenable: end,
      builder: (context, _) {
        final duration = end.duration;
        if (duration == null) return const SizedBox.shrink();
        return AdaSessionEnd(
          duration: duration,
          vitrin: end.vitrin,
          images: end.images,
          onClose: windowManager.close,
          compact: true,
        );
      },
    );
  }

  // Adadesk: a minimized window is not resized.
  @override
  void onWindowRestore() {
    AdaCmWindow.instance.apply();
    super.onWindowRestore();
  }

  // Adadesk: it stays where the user has put it.
  @override
  void onWindowMoved() {
    AdaCmWindow.instance.wasMoved();
    super.onWindowMoved();
  }

  @override
  void onWindowClose() {
    AdaCmSessionEnd.instance.stop(); // Adadesk
    // Other platforms keep the old behaviour exactly: the ambiguity this guards against is a
    // Linux session logout, which closes every window in the session.
    final byOperator = _cmClosedByOperator || !isLinux;
    Future.wait(
            [gFFI.serverModel.closeAll(byOperator: byOperator), gFFI.close()])
        .then((_) {
      if (isMacOS) {
        RdPlatformChannel.instance.terminate();
      } else {
        windowManager.setPreventClose(false);
        windowManager.close();
      }
    });
    super.onWindowClose();
  }

  void onRemoveId(String id) {
    if (tabController.state.value.tabs.isEmpty &&
        !AdaCmSessionEnd.instance.update(gFFI.serverModel.clients)) {
      windowManager.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: gFFI.serverModel),
        ChangeNotifierProvider.value(value: gFFI.chatModel),
      ],
      child: Consumer<ServerModel>(
        builder: (context, serverModel, child) {
          final body = Scaffold(
            backgroundColor: Theme.of(context).colorScheme.background,
            body: Stack(children: [
              Positioned.fill(child: ConnectionManager()),
              // Adadesk: under the title bar of the empty window.
              Positioned.fill(
                  top: kDesktopRemoteTabBarHeight, child: _buildSessionEnd()),
            ]),
          );
          return isLinux
              ? buildVirtualWindowFrame(context, body)
              : workaroundWindowBorder(
                  context,
                  Container(
                    decoration: BoxDecoration(
                        border:
                            Border.all(color: MyTheme.color(context).border!)),
                    child: body,
                  ));
        },
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class ConnectionManager extends StatefulWidget {
  @override
  State<StatefulWidget> createState() => ConnectionManagerState();
}

class ConnectionManagerState extends State<ConnectionManager>
    with WidgetsBindingObserver {
  final RxBool _controlPageBlock = false.obs;
  final RxBool _sidePageBlock = false.obs;

  ConnectionManagerState() {
    gFFI.serverModel.tabController.onSelected = (client_id_str) {
      final client_id = int.tryParse(client_id_str);
      if (client_id != null) {
        final client =
            gFFI.serverModel.clients.firstWhereOrNull((e) => e.id == client_id);
        if (client != null) {
          AdaCmWindow.instance.select(client.id); // Adadesk
          gFFI.chatModel.changeCurrentKey(MessageKey(client.peerId, client.id));
          if (client.unreadChatMessageCount.value > 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              client.unreadChatMessageCount.value = 0;
              gFFI.chatModel.showChatPage(MessageKey(client.peerId, client.id));
            });
          }
          windowManager.setTitle(getWindowNameWithId(client.peerId));
          gFFI.cmFileModel.updateCurrentClientId(client.id);
        }
      }
    };
    gFFI.chatModel.isConnManager = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (!allowRemoteCMModification()) {
        shouldBeBlocked(_controlPageBlock, null);
        shouldBeBlocked(_sidePageBlock, null);
      }
    }
  }

  @override
  void initState() {
    gFFI.serverModel.updateClientState();
    WidgetsBinding.instance.addObserver(this);
    super.initState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final serverModel = Provider.of<ServerModel>(context);
    // Adadesk: the window no longer goes to the taskbar by itself, so there is
    // no timer to stop here.
    if (serverModel.clients.isEmpty) AdaCmWindow.instance.select(null);

    return serverModel.clients.isEmpty
        ? Column(
            children: [
              buildTitleBar(),
              Expanded(
                child: Center(
                  child: Text(translate("Waiting")),
                ),
              ),
            ],
          )
        : DesktopTab(
              showTitle: false,
              showMaximize: false,
              showMinimize: true,
              showClose: true,
              onWindowCloseButton: handleWindowCloseButton,
              controller: serverModel.tabController,
              selectedBorderColor: MyTheme.accent,
              tail: null, //buildScrollJumper(),
              tabBuilder: (key, icon, label, themeConf) {
                final client = serverModel.clients
                    .firstWhereOrNull((client) => client.id.toString() == key);
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Tooltip(
                        message: key,
                        waitDuration: Duration(seconds: 1),
                        child: label),
                    unreadMessageCountBuilder(client?.unreadChatMessageCount)
                        .marginOnly(left: 4),
                  ],
                );
              },
              pageViewBuilder: (pageView) => LayoutBuilder(
                builder: (context, constrains) {
                  var borderWidth = 0.0;
                  if (constrains.maxWidth >
                      kConnectionManagerWindowSizeClosedChat.width) {
                    borderWidth = kConnectionManagerWindowSizeOpenChat.width -
                        constrains.maxWidth;
                  } else {
                    borderWidth = kConnectionManagerWindowSizeClosedChat.width -
                        constrains.maxWidth;
                  }
                  if (borderWidth < 0 || borderWidth > 50) {
                    borderWidth = 0;
                  }
                  final realClosedWidth =
                      kConnectionManagerWindowSizeClosedChat.width -
                          borderWidth;
                  final realChatPageWidth =
                      constrains.maxWidth - realClosedWidth;
                  final row = Row(children: [
                    if (constrains.maxWidth >
                        kConnectionManagerWindowSizeClosedChat.width)
                      Consumer<ChatModel>(
                          builder: (_, model, child) => SizedBox(
                                width: realChatPageWidth,
                                child: allowRemoteCMModification()
                                    ? buildSidePage()
                                    : buildRemoteBlock(
                                        child: buildSidePage(),
                                        block: _sidePageBlock,
                                        mask: true),
                              )),
                    SizedBox(
                        width: realClosedWidth,
                        child: SizedBox(
                            width: realClosedWidth,
                            child: allowRemoteCMModification()
                                ? pageView
                                : buildRemoteBlock(
                                    child: _buildKeyEventBlock(pageView),
                                    block: _controlPageBlock,
                                    mask: false,
                                  ))),
                  ]);
                  return Container(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: row,
                  );
                },
              ),
            );
  }

  Widget buildSidePage() {
    final selected = gFFI.serverModel.tabController.state.value.selected;
    if (selected < 0 || selected >= gFFI.serverModel.clients.length) {
      return Offstage();
    }
    final clientType = gFFI.serverModel.clients[selected].type_();
    if (clientType == ClientType.file) {
      return _FileTransferLogPage();
    } else {
      return ChatPage(type: ChatPageType.desktopCM);
    }
  }

  Widget _buildKeyEventBlock(Widget child) {
    return ExcludeFocus(child: child, excluding: true);
  }

  Widget buildTitleBar() {
    return SizedBox(
      height: kDesktopRemoteTabBarHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const _AppIcon(),
          Expanded(
            child: GestureDetector(
              onPanStart: (d) {
                windowManager.startDragging();
              },
              child: Container(
                color: Theme.of(context).colorScheme.background,
              ),
            ),
          ),
          const SizedBox(
            width: 4.0,
          ),
          const _CloseButton()
        ],
      ),
    );
  }

  Widget buildScrollJumper() {
    final offstage = gFFI.serverModel.clients.length < 2;
    final sc = gFFI.serverModel.tabController.state.value.scrollController;
    return Offstage(
        offstage: offstage,
        child: Row(
          children: [
            ActionIcon(
                icon: Icons.arrow_left, iconSize: 22, onTap: sc.backward),
            ActionIcon(
                icon: Icons.arrow_right, iconSize: 22, onTap: sc.forward),
          ],
        ));
  }

  Future<bool> handleWindowCloseButton() async {
    var tabController = gFFI.serverModel.tabController;
    final connLength = tabController.length;
    if (connLength <= 1) {
      _cmClosedByOperator = true;
      windowManager.close();
      return true;
    } else {
      final bool res;
      if (!option2bool(kOptionEnableConfirmClosingTabs,
          bind.mainGetLocalOption(key: kOptionEnableConfirmClosingTabs))) {
        res = true;
      } else {
        res = await closeConfirmDialog();
      }
      if (res) {
        // After the dialog, never before it: an external close while it is open must not
        // inherit an intent the user had not expressed yet.
        _cmClosedByOperator = true;
        windowManager.close();
      }
      return res;
    }
  }
}

// Adadesk: from the top down what happens, the buttons and, folded, the
// permissions; the window is as high as that.
Widget buildConnectionCard(Client client) =>
    _ConnectionCard(key: ValueKey(client.id), client: client);

class _ConnectionCard extends StatefulWidget {
  final Client client;

  const _ConnectionCard({Key? key, required this.client}) : super(key: key);

  @override
  State<_ConnectionCard> createState() => _ConnectionCardState();
}

class _ConnectionCardState extends State<_ConnectionCard> {
  Client get client => widget.client;

  @override
  Widget build(BuildContext context) {
    final type = client.type_();
    final hasPermissions = !client.disconnected &&
        (type == ClientType.remote || type == ClientType.camera);
    return Consumer<ServerModel>(
      builder: (context, value, child) => AdaCmFit(
        connection: client.id,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CmHeader(client: client),
            if (!client.authorized)
              Text(
                _requestText(client),
                style: adaText(13.5, 600, AdaColors.of(context).text),
              ).marginOnly(left: 7, right: 7, top: 4, bottom: 8),
            if (!client.authorized &&
                hasPermissions &&
                _openPermissions(client).isNotEmpty)
              Text(
                _openPermissions(client),
                style: adaText(12, 600, AdaColors.of(context).text2),
              ).marginOnly(left: 7, right: 7, bottom: 8),
            _CmControlPanel(client: client),
            if (hasPermissions)
              // The sentence above names what is switched here.
              _PrivilegeBoard(client: client, onChanged: () {
                if (mounted) setState(() {});
              }),
          ],
        ).paddingSymmetric(vertical: 4.0, horizontal: 8.0),
      ),
    );
  }
}

/// What accepting means; nothing more than the permissions allow.
String _requestText(Client client) {
  final s = AdaStrings.current;
  return switch (client.type_()) {
    ClientType.remote => client.keyboard
        ? s.requestScreen
        : _permissionsOf(client).any((p) => p.enabled)
            ? s.requestScreenNoInput
            : s.requestScreenOnly,
    ClientType.file => s.requestFiles,
    ClientType.camera => s.requestCamera,
    ClientType.terminal => s.requestTerminal,
    ClientType.portForward => s.requestTunnel,
  };
}

typedef _Permission = ({
  String label,
  String name,
  bool enabled,
  void Function(bool) set
});

/// The permissions of a screen or camera session that exist on this computer.
List<_Permission> _permissionsOf(Client client) {
  final isCamera = client.type_() == ClientType.camera;
  _Permission permission(
          String label, String name, bool enabled, void Function(bool) set) =>
      (label: label, name: name, enabled: enabled, set: set);
  return [
    if (!isCamera) ...[
      permission('Enable keyboard/mouse', 'keyboard', client.keyboard,
          (v) => client.keyboard = v),
      permission('Enable clipboard', 'clipboard', client.clipboard,
          (v) => client.clipboard = v),
    ],
    permission(
        'Enable audio', 'audio', client.audio, (v) => client.audio = v),
    if (!isCamera) ...[
      // Adadesk: it covers "Send file" of the same session as well, which is
      // not asked about again (src/adadesk/files.rs).
      permission('Enable file transfer', 'file', client.file,
          (v) => client.file = v),
      permission('Enable remote restart', 'restart', client.restart,
          (v) => client.restart = v),
    ],
    permission('Enable recording session', 'recording', client.recording,
        (v) => client.recording = v),
    // only windows support block input
    if (!isCamera && isWindows)
      permission('Enable blocking user input', 'block_input', client.blockInput,
          (v) => client.blockInput = v),
    if (!isCamera && bind.mainSupportedPrivacyModeImpls() != '[]')
      permission('Enable privacy mode', 'privacy_mode', client.privacyMode,
          (v) => client.privacyMode = v),
  ];
}

/// The names of those that are on, so that none is on unseen; empty when all
/// are off.
String _openPermissions(Client client) =>
    AdaStrings.current.openPermissions([
      for (final p in _permissionsOf(client))
        if (p.enabled) translate(p.label)
    ]);

class _AppIcon extends StatelessWidget {
  const _AppIcon({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      // Adadesk: as in the title bar of DesktopTab; 30 px is higher than the bar.
      margin: EdgeInsets.only(left: 5.0, right: 10.0),
      child: loadIcon(16),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: () {
        windowManager.close();
      },
      icon: const Icon(
        IconFont.close,
        size: 18,
      ),
      splashColor: Colors.transparent,
      hoverColor: Colors.transparent,
    );
  }
}

class _CmHeader extends StatefulWidget {
  final Client client;

  const _CmHeader({Key? key, required this.client}) : super(key: key);

  @override
  State<_CmHeader> createState() => _CmHeaderState();
}

class _CmHeaderState extends State<_CmHeader>
    with AutomaticKeepAliveClientMixin {
  Client get client => widget.client;

  final _time = 0.obs;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Adadesk: the tab of files opened in a session is first seen later.
    if (client.authorized && !client.disconnected) {
      _time.value = DateTime.now().difference(client.since).inSeconds;
    }
    _timer = Timer.periodic(Duration(seconds: 1), (_) {
      if (client.authorized && !client.disconnected) {
        _time.value = _time.value + 1;
      }
    });
    // Call onSelected in post frame callback, since we cannot guarantee that the callback will not call setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      gFFI.serverModel.tabController.onSelected?.call(client.id.toString());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    // Adadesk: the look of adadesk/widgets/connection_request.dart.
    final kind = switch (client.type_()) {
      ClientType.terminal => translate('Terminal'),
      ClientType.file => translate('Transfer file'),
      ClientType.camera => translate('View camera'),
      ClientType.portForward =>
        '${translate('TCP tunneling')}: ${client.portForward}',
      ClientType.remote => null,
    };
    final s = AdaStrings.current;
    final number = formatID(client.peerId);
    return AdaRequestHeader(
      title: !client.authorized
          ? s.requestTitle(client.name, number)
          : client.disconnected
              ? '${AdaStrings.shortName(client.name)}: '
                  '${translate("Disconnected")}'
              : s.connectedTitle(client.name, number),
      name: client.name,
      number: number,
      avatar: (initial) =>
          buildAvatarWidget(avatar: client.avatar, size: 44, fallback: initial),
      status: !client.authorized && kind == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (kind != null) Text(kind),
                if (client.authorized)
                  Wrap(spacing: 12, children: [
                    Text(number),
                    Obx(() => Text(formatDurationToTime(
                        Duration(seconds: _time.value)))),
                  ]),
              ],
            ),
    ).marginOnly(left: 5, right: 5, top: 8, bottom: 6);
  }

  @override
  bool get wantKeepAlive => true;
}

class _PrivilegeBoard extends StatefulWidget {
  final Client client;
  final VoidCallback onChanged;

  const _PrivilegeBoard(
      {Key? key, required this.client, required this.onChanged})
      : super(key: key);

  @override
  State<StatefulWidget> createState() => _PrivilegeBoardState();
}

// Adadesk: a named switch for each permission, folded until it is asked for.
class _PrivilegeBoardState extends State<_PrivilegeBoard> {
  late final client = widget.client;
  bool _isOpen = false;

  Widget buildPermission(
      String label, String name, bool enabled, void Function(bool) set,
      {required bool canModify}) {
    return AdaSwitchRow(
      label: translate(label),
      value: enabled,
      onChanged: canModify
          ? (enabled) => checkClickTime(client.id, () {
                bind.cmSwitchPermission(
                    connId: client.id, name: name, enabled: enabled);
                set(enabled);
                widget.onChanged();
              })
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canModify =
        bind.mainGetBuildinOption(key: kOptionEnablePermChangeInAcceptWindow) !=
            'N';
    return AdaFold(
      label: client.authorized || !canModify
          ? translate('Permissions')
          : AdaStrings.current.changePermissions,
      // Before it is accepted this stands under the sentence.
      summary: client.authorized ? _openPermissions(client) : '',
      isOpen: _isOpen,
      onTap: () => setState(() => _isOpen = !_isOpen),
      children: [
        for (final p in _permissionsOf(client))
          buildPermission(p.label, p.name, p.enabled, p.set,
              canModify: canModify),
      ],
    ).marginOnly(left: 5, right: 5, bottom: 8);
  }
}

const double buttonBottomMargin = 8;

/// Adadesk: "Disconnect" and "Elevate" come where "Accept" was, so the second
/// click of a double click must not end or widen what the first one has
/// accepted.
({int id, DateTime time})? _accepted;

bool _wasJustAccepted(int id) =>
    _accepted?.id == id &&
    DateTime.now().difference(_accepted!.time).abs() <
        const Duration(milliseconds: 700);

class _CmControlPanel extends StatelessWidget {
  final Client client;

  const _CmControlPanel({Key? key, required this.client}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return client.authorized
        ? client.disconnected
            ? buildDisconnected(context)
            : buildAuthorized(context)
        : buildUnAuthorized(context);
  }

  buildAuthorized(BuildContext context) {
    final bool canElevate = bind.cmCanElevate();
    final model = Provider.of<ServerModel>(context);
    final showElevation = canElevate &&
        model.showElevation &&
        client.type_() == ClientType.remote;
    // Adadesk: was an icon in the header.
    final canOpenSidePage = client.type_() == ClientType.remote ||
        client.type_() == ClientType.file ||
        client.type_() == ClientType.camera;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Offstage(
          offstage: !client.inVoiceCall,
          child: Row(
            children: [
              Expanded(
                child: buildButton(context,
                    kind: AdaButtonKind.secondary,
                    onClick: null, onTapDown: (details) async {
                  final devicesInfo =
                      await AudioInput.getDevicesInfo(true, true);
                  List<String> devices = devicesInfo['devices'] as List<String>;
                  if (devices.isEmpty) {
                    msgBox(
                      gFFI.sessionId,
                      'custom-nocancel-info',
                      'Prompt',
                      'no_audio_input_device_tip',
                      '',
                      gFFI.dialogManager,
                    );
                    return;
                  }

                  String currentDevice = devicesInfo['current'] as String;
                  final x = details.globalPosition.dx;
                  final y = details.globalPosition.dy;
                  final position = RelativeRect.fromLTRB(x, y, x, y);
                  showMenu(
                    context: context,
                    position: position,
                    items: devices
                        .map((d) => PopupMenuItem<String>(
                              value: d,
                              height: 18,
                              padding: EdgeInsets.zero,
                              onTap: () => AudioInput.setDevice(d, true, true),
                              child: IgnorePointer(
                                  child: RadioMenuButton(
                                value: d,
                                groupValue: currentDevice,
                                onChanged: (v) {
                                  if (v != null)
                                    AudioInput.setDevice(v, true, true);
                                },
                                child: Container(
                                  child: Text(
                                    d,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                  constraints: BoxConstraints(
                                      maxWidth:
                                          kConnectionManagerWindowSizeClosedChat
                                                  .width -
                                              80),
                                ),
                              )),
                            ))
                        .toList(),
                  );
                }, icon: Icons.call_rounded, text: "Audio Input"), // Adadesk: the key as in src/lang
              ),
              Expanded(
                child: buildButton(
                  context,
                  kind: AdaButtonKind.danger,
                  onClick: () => closeVoiceCall(),
                  icon: Icons.call_end_rounded,
                  text: "Stop voice call",
                ),
              )
            ],
          ),
        ),
        Offstage(
          offstage: !client.incomingVoiceCall,
          child: Row(
            children: [
              Expanded(
                child: buildButton(context,
                    kind: AdaButtonKind.primary,
                    onClick: () => handleVoiceCall(true),
                    icon: Icons.call_rounded,
                    text: "Accept"),
              ),
              Expanded(
                child: buildButton(
                  context,
                  kind: AdaButtonKind.danger,
                  onClick: () => handleVoiceCall(false),
                  icon: Icons.phone_disabled_rounded,
                  text: "Dismiss",
                ),
              )
            ],
          ),
        ),
        Offstage(
          offstage: !client.fromSwitch,
          child: buildButton(context,
              kind: AdaButtonKind.secondary,
              onClick: () => handleSwitchBack(context),
              icon: Icons.reply,
              text: "Switch Sides"),
        ),
        Offstage(
          offstage: !showElevation,
          child: buildButton(
            context,
            kind: AdaButtonKind.secondary,
            onClick: () {
              if (!_wasJustAccepted(client.id)) handleElevate(context);
            },
            icon: Icons.security_rounded,
            text: 'Elevate',
          ),
        ),
        Row(
          children: [
            if (canOpenSidePage)
              Expanded(
                child: buildButton(context,
                    kind: AdaButtonKind.secondary,
                    onClick: handleSidePage,
                    text: client.type_() == ClientType.file
                        ? 'Transfer file'
                        : 'Chat'),
              ),
            Expanded(
              child: buildButton(context,
                  kind: AdaButtonKind.dangerFilled,
                  onClick: () {
                    if (!_wasJustAccepted(client.id)) handleDisconnect();
                  },
                  text: 'Disconnect'),
            ),
          ],
        )
      ],
    ).marginOnly(bottom: buttonBottomMargin);
  }

  buildDisconnected(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
            child: buildButton(context,
                kind: AdaButtonKind.primary,
                onClick: handleClose,
                text: 'Close')),
      ],
    ).marginOnly(bottom: buttonBottomMargin);
  }

  buildUnAuthorized(BuildContext context) {
    final bool canElevate = bind.cmCanElevate();
    final model = Provider.of<ServerModel>(context);
    final showElevation = canElevate &&
        model.showElevation &&
        client.type_() == ClientType.remote &&
        bind.mainGetBuildinOption(
                key: kOptionHideElevateButtonInAcceptWindow) !=
            'Y';
    final showAccept = model.approveMode != 'password';
    // Adadesk
    return AdaRequestButtons(
      extra: !showElevation || !showAccept
          ? null
          : Tooltip(
              message: translate('accept_and_elevate_btn_tooltip'),
              // Below, it would cover the other buttons and take their click.
              preferBelow: false,
              child: AdaButton(
                label: translate('Accept and Elevate'),
                kind: AdaButtonKind.secondary,
                icon: Icons.security_rounded,
                expand: true,
                onTap: () => checkClickTime(client.id, () {
                  handleAccept(context);
                  handleElevate(context);
                }),
              ),
            ),
      onAccept: !showAccept
          ? null
          : () => checkClickTime(client.id, () {
                handleAccept(context);
              }),
      onReject: () => checkClickTime(client.id, handleDisconnect),
    ).marginOnly(left: 5, right: 5, bottom: buttonBottomMargin);
  }

  // Adadesk: the buttons of adadesk/widgets/buttons.dart.
  Widget buildButton(BuildContext context,
      {required AdaButtonKind kind,
      GestureTapCallback? onClick,
      IconData? icon,
      required String text,
      String? tooltip,
      GestureTapDownCallback? onTapDown}) {
    assert(!(onClick == null && onTapDown == null));
    // Where a menu opens; from the keyboard, at the button.
    TapDownDetails? tap;
    final btn = Builder(
      builder: (context) => Listener(
        onPointerDown: (e) => tap = TapDownDetails(globalPosition: e.position),
        child: AdaButton(
          label: translate(text),
          kind: kind,
          icon: icon,
          height: 34,
          fontSize: 13,
          padding: 8,
          expand: true,
          onTap: () => checkClickTime(client.id, () {
            onClick?.call();
            if (onTapDown == null) return;
            final box = context.findRenderObject() as RenderBox;
            onTapDown(tap ??
                TapDownDetails(
                    globalPosition:
                        box.localToGlobal(box.size.center(Offset.zero))));
            tap = null;
          }),
        ),
      ),
    );
    return (tooltip != null
            ? Tooltip(
                message: translate(tooltip),
                child: btn,
              )
            : btn)
        .marginAll(4);
  }

  void handleDisconnect() {
    for (final c in gFFI.serverModel.endingWith(client)) {
      bind.cmCloseConnection(connId: c.id);
    }
  }

  void handleAccept(BuildContext context) {
    final model = Provider.of<ServerModel>(context, listen: false);
    _accepted = (id: client.id, time: DateTime.now());
    model.sendLoginResponse(client, true);
  }

  void handleSidePage() {
    if (client.type_() == ClientType.file) {
      gFFI.chatModel.toggleCMFilePage();
    } else {
      gFFI.chatModel.toggleCMChatPage(MessageKey(client.peerId, client.id));
    }
  }

  void handleElevate(BuildContext context) {
    final model = Provider.of<ServerModel>(context, listen: false);
    model.setShowElevation(false);
    bind.cmElevatePortable(connId: client.id);
  }

  void handleClose() async {
    await bind.cmRemoveDisconnectedConnection(connId: client.id);
    if (await bind.cmGetClientsLength() == 0) {
      windowManager.close();
    }
  }

  void handleSwitchBack(BuildContext context) {
    bind.cmSwitchBack(connId: client.id);
  }

  void handleVoiceCall(bool accept) {
    bind.cmHandleIncomingVoiceCall(id: client.id, accept: accept);
  }

  void closeVoiceCall() {
    bind.cmCloseVoiceCall(id: client.id);
  }
}

void checkClickTime(int id, Function() callback) async {
  if (allowRemoteCMModification()) {
    callback();
    return;
  }
  var clickCallbackTime = DateTime.now().millisecondsSinceEpoch;
  await bind.cmCheckClickTime(connId: id);
  Timer(const Duration(milliseconds: 120), () async {
    var d = clickCallbackTime - await bind.cmGetClickTime();
    if (d > 120) callback();
  });
}

bool allowRemoteCMModification() {
  return option2bool(kOptionAllowRemoteCmModification,
      bind.mainGetLocalOption(key: kOptionAllowRemoteCmModification));
}

class _FileTransferLogPage extends StatefulWidget {
  _FileTransferLogPage({Key? key}) : super(key: key);

  @override
  State<_FileTransferLogPage> createState() => __FileTransferLogPageState();
}

class __FileTransferLogPageState extends State<_FileTransferLogPage> {
  @override
  Widget build(BuildContext context) {
    return statusList();
  }

  Widget generateCard(Widget child) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.all(
          Radius.circular(AdaRadius.card),
        ),
      ),
      child: child,
    );
  }

  iconLabel(CmFileLog item) {
    switch (item.action) {
      case CmFileAction.none:
        return Container();
      case CmFileAction.localToRemote:
      case CmFileAction.remoteToLocal:
        return Column(
          children: [
            Transform.rotate(
              angle: item.action == CmFileAction.remoteToLocal ? 0 : pi,
              child: SvgPicture.asset(
                "assets/arrow.svg",
                colorFilter: svgColor(Theme.of(context).tabBarTheme.labelColor),
              ),
            ),
            Text(item.action == CmFileAction.remoteToLocal
                ? translate('Send')
                : translate('Receive'))
          ],
        );
      case CmFileAction.remove:
        return Column(
          children: [
            Icon(
              Icons.delete,
              color: Theme.of(context).tabBarTheme.labelColor,
            ),
            Text(translate('Delete'))
          ],
        );
      case CmFileAction.createDir:
        return Column(
          children: [
            Icon(
              Icons.create_new_folder,
              color: Theme.of(context).tabBarTheme.labelColor,
            ),
            Text(translate('Create Folder'))
          ],
        );
      case CmFileAction.rename:
        return Column(
          children: [
            Icon(
              Icons.drive_file_move_outlined,
              color: Theme.of(context).tabBarTheme.labelColor,
            ),
            Text(translate('Rename'))
          ],
        );
    }
  }

  Widget statusList() {
    return PreferredSize(
      preferredSize: const Size(200, double.infinity),
      child: Container(
          padding: const EdgeInsets.all(12.0),
          child: Obx(
            () {
              final jobTable = gFFI.cmFileModel.currentJobTable;
              statusListView(List<CmFileLog> jobs) => ListView.builder(
                    controller: ScrollController(),
                    itemBuilder: (BuildContext context, int index) {
                      final item = jobs[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: generateCard(
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 50,
                                    child: iconLabel(item),
                                  ).paddingOnly(left: 15),
                                  const SizedBox(
                                    width: 16.0,
                                  ),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.fileName,
                                        ).paddingSymmetric(vertical: 10),
                                        if (item.totalSize > 0)
                                          Text(
                                            '${translate("Total")} ${adaFileSize(item.totalSize.toDouble())}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: MyTheme.darkGray,
                                            ),
                                          ),
                                        if (item.totalSize > 0)
                                          Offstage(
                                            offstage: item.state !=
                                                JobState.inProgress,
                                            child: Text(
                                              '${translate("Speed")} ${adaFileSize(item.speed)}/s',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: MyTheme.darkGray,
                                              ),
                                            ),
                                          ),
                                        Offstage(
                                          offstage: !(item.isTransfer() &&
                                              item.state !=
                                                  JobState.inProgress),
                                          child: Text(
                                            translate(
                                              item.display(),
                                            ),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: MyTheme.darkGray,
                                            ),
                                          ),
                                        ),
                                        if (item.totalSize > 0)
                                          Offstage(
                                            offstage: item.state !=
                                                JobState.inProgress,
                                            child: LinearPercentIndicator(
                                              padding:
                                                  EdgeInsets.only(right: 15),
                                              animateFromLastPercent: true,
                                              center: Text(
                                                '${(item.finishedSize / item.totalSize * 100).toStringAsFixed(0)}%',
                                              ),
                                              barRadius: Radius.circular(15),
                                              percent: item.finishedSize /
                                                  item.totalSize,
                                              progressColor: MyTheme.accent,
                                              backgroundColor:
                                                  Theme.of(context).hoverColor,
                                              lineHeight:
                                                  kDesktopFileTransferRowHeight,
                                            ).paddingSymmetric(vertical: 15),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [],
                                  ),
                                ],
                              ),
                            ],
                          ).paddingSymmetric(vertical: 10),
                        ),
                      );
                    },
                    itemCount: jobTable.length,
                  );

              return jobTable.isEmpty
                  ? generateCard(
                      Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SvgPicture.asset(
                              "assets/transfer.svg",
                              colorFilter: svgColor(
                                  Theme.of(context).tabBarTheme.labelColor),
                              height: 40,
                            ).paddingOnly(bottom: 10),
                            Text(
                              translate("No transfers in progress"),
                              textAlign: TextAlign.center,
                              textScaler: TextScaler.linear(1.20),
                              style: TextStyle(
                                  color:
                                      Theme.of(context).tabBarTheme.labelColor),
                            ),
                          ],
                        ),
                      ),
                    )
                  : statusListView(jobTable);
            },
          )),
    );
  }
}
