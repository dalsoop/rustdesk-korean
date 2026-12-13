import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/crosswall.dart';

/// The local consent prompt and the in-session stop control share the same space.
class CrosswallSession extends StatelessWidget {
  const CrosswallSession({
    super.key,
    required this.translate,
    required this.peerId,
    required this.active,
    required this.onAccept,
    required this.onEnd,
  });

  final String Function(String) translate;
  final String peerId;
  final bool active;
  final VoidCallback? onAccept;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xffb42318);
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(active ? Icons.screen_share : Icons.desktop_windows_outlined,
              color: active ? red : null),
          const SizedBox(width: 10),
          Flexible(
            child: Text(translate(active ? 'Connected' : 'Incoming connection'),
                style: Theme.of(context).textTheme.titleLarge),
          ),
        ]),
        const Spacer(),
        // The requester chooses the ID it reports; say so rather than imply who is calling.
        Text('${translate('crosswall_requester_id')}: $peerId',
            maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(translate(active
            ? 'Control Remote Desktop'
            : onAccept == null
                ? 'Connection not allowed'
                : 'android_new_connection_tip'), textAlign: TextAlign.center),
        if (!active) ...[
          const SizedBox(height: 8),
          Text(translate('crosswall_code_verified'), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(translate('crosswall_prompt_warning'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: red, fontWeight: FontWeight.w600)),
        ],
        const Spacer(),
        if (active)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: red, foregroundColor: Colors.white),
            onPressed: onEnd,
            icon: const Icon(Icons.stop_circle_outlined),
            label: Text(translate('Disconnect')),
          )
        else
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: onEnd, child: Text(translate('Decline')))),
            if (onAccept != null) ...[
              const SizedBox(width: 12),
              Expanded(
                child: ExcludeFocus(
                  child: ElevatedButton(onPressed: onAccept, child: Text(translate('Accept'))),
                ),
              ),
            ],
          ]),
      ]),
    );
  }
}

/// The local "request support" panel: the button, or the code with its time left and Cancel.
class CrosswallRequestView extends StatelessWidget {
  const CrosswallRequestView({
    super.key,
    required this.translate,
    required this.request,
    required this.refused,
    required this.onRequest,
    required this.onCancel,
  });

  final String Function(String) translate;
  final CrosswallRequest request;
  final bool refused;
  final VoidCallback onRequest;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    if (request.paired) {
      return Text(translate('crosswall_code_used'), textAlign: TextAlign.center);
    }
    if (request.waiting) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Text(translate('crosswall_code_label')),
        // Shown, never selectable or copied: it is read out by phone.
        Text(request.display,
            key: const ValueKey('crosswall-code'),
            style: Theme.of(context)
                .textTheme
                .displaySmall
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 4)),
        Text('${translate('crosswall_code_left')}: ${request.secondsLeft} s'),
        const SizedBox(height: 6),
        OutlinedButton(onPressed: onCancel, child: Text(translate('Cancel'))),
      ]);
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      ElevatedButton.icon(
        onPressed: onRequest,
        icon: const Icon(Icons.support_agent),
        label: Text(translate('crosswall_request_support')),
      ),
      const SizedBox(height: 6),
      Text(translate(refused ? 'crosswall_request_refused' : 'crosswall_request_hint'),
          textAlign: TextAlign.center),
    ]);
  }
}
