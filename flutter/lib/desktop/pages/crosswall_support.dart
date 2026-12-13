import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/crosswall.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/fork_notice.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:window_manager/window_manager.dart';

import 'crosswall_session.dart';
import 'server_page.dart' show checkClickTime;

// The manager has its own visible-only startup, outside the hide_cm lifecycle.
Future<void> showCrosswallWindow({required bool manager}) async {
  final size = manager ? const Size(400, 400) : const Size(440, 440);
  await windowManager.setPreventClose(manager);
  await windowManager.waitUntilReadyToShow(WindowOptions(
    title: kCrosswallDisplayName,
    titleBarStyle: TitleBarStyle.hidden,
    size: size,
    minimumSize: size,
    alwaysOnTop: manager,
    skipTaskbar: false,
  ));
  await windowManager.setSizeAlignment(
      size, manager ? Alignment.topRight : Alignment.center);
  await windowManager.show();
  await windowManager.setOpacity(1);
  await windowManager.focus();
}

const _teal = Color(0xff006e66);

class _Title extends StatelessWidget {
  final bool canClose;
  const _Title({this.canClose = false});

  @override
  Widget build(BuildContext context) => Material(
        color: _teal,
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => windowManager.startDragging(),
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Row(children: [
                  Icon(Icons.health_and_safety, color: Colors.white),
                  SizedBox(width: 10),
                  Text(kCrosswallDisplayName,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
          if (canClose)
            IconButton(
              tooltip: translate('Quit'),
              onPressed: windowManager.close,
              icon: const Icon(Icons.close, color: Colors.white),
            ),
        ]),
      );
}

class CrosswallHome extends StatelessWidget {
  const CrosswallHome({super.key});

  @override
  Widget build(BuildContext context) {
    final server = gFFI.serverModel;
    return Scaffold(
      body: Column(children: [
        const _Title(canClose: true),
        Expanded(
          child: ListenableBuilder(
            listenable: server,
            builder: (context, _) {
              final id = server.serverId.text;
              final hasId = id.isNotEmpty && id != translate('Generating ...');
              final status = switch (server.connectStatus) {
                1 => 'Ready',
                0 => 'Connecting...',
                _ => 'not_ready_status',
              };
              return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${translate('Your Device')} · ID'),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(
                    child: SelectableText(hasId ? id : translate('Generating ...'),
                        style: Theme.of(context).textTheme.headlineMedium),
                  ),
                  if (hasId)
                    IconButton(
                      tooltip: translate('Copy to clipboard'),
                      icon: const Icon(Icons.copy_outlined),
                      onPressed: () => Clipboard.setData(ClipboardData(text: trimID(id))),
                    ),
                ]),
                const SizedBox(height: 12),
                Text(translate(status)),
                const SizedBox(height: 12),
                const CrosswallRequestPanel(),
              ]);
            },
          ),
        ),
        const Divider(height: 1),
        const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('GNU AGPL-3.0'),
          ForkSourceButton(),
        ]),
      ]),
    );
  }
}

/// Polls the user's server for the local support request; the code itself stays in memory.
class CrosswallRequestPanel extends StatefulWidget {
  const CrosswallRequestPanel({super.key});

  @override
  State<CrosswallRequestPanel> createState() => _CrosswallRequestPanelState();
}

class _CrosswallRequestPanelState extends State<CrosswallRequestPanel> {
  var request = const CrosswallRequest.idle();
  var refused = false;
  Timer? timer;

  Future<void> poll() async {
    final state = await bind.mainGetCommon(key: 'crosswall-pairing-state');
    if (mounted) setState(() => request = CrosswallRequest.parse(state));
  }

  @override
  void initState() {
    super.initState();
    poll();
    timer = Timer.periodic(const Duration(milliseconds: 500), (_) => poll());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CrosswallRequestView(
        translate: translate,
        request: request,
        refused: refused,
        onRequest: () async {
          final answer = await bind.mainGetCommon(key: 'crosswall-pairing-start');
          if (mounted) setState(() => refused = answer != 'ok');
          await poll();
        },
        onCancel: () async {
          await bind.mainGetCommon(key: 'crosswall-pairing-cancel');
          await poll();
        },
      );
}

class CrosswallManager extends StatefulWidget {
  const CrosswallManager({super.key});

  @override
  State<CrosswallManager> createState() => _CrosswallManagerState();
}

class _CrosswallManagerState extends State<CrosswallManager> with WindowListener {
  final server = gFFI.serverModel;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    server.updateClientState();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowEvent(String eventName) {
    if (eventName == 'minimize' || eventName == 'hide') {
      windowManager.show();
    }
  }

  // The parent mounts this as a const child, so it must listen to the server model itself:
  // without this the manager keeps its first, empty frame and never offers Accept.
  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: server, builder: (context, _) => _body());

  Widget _body() {
    final live = server.clients.where((c) => !c.disconnected);
    final active = live.where((c) => c.authorized).firstOrNull;
    final peer = active ?? live.firstOrNull;
    return Column(children: [
      const _Title(),
      Expanded(
        child: peer == null
            ? Center(child: server.clients.isEmpty
                ? Text(translate('Waiting'))
                : TextButton(onPressed: windowManager.close, child: Text(translate('Close'))))
            : CrosswallSession(
                key: ValueKey(peer.id),
                translate: translate,
                peerId: peer.peerId,
                active: peer.authorized,
                onEnd: () => bind.cmCloseConnection(connId: peer.id),
                onAccept: !crosswallCanAccept(
                        remoteDesktop: peer.type_() == ClientType.remote,
                        pending: live.length)
                    ? null
                    : () => checkClickTime(peer.id, () {
                          // Never transfer a delayed click to a replacement request.
                          if (mounted && live.length == 1 && live.single == peer && !peer.authorized) {
                            server.sendLoginResponse(peer, true);
                          }
                        }),
              ),
      ),
    ]);
  }
}
