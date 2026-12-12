// Korean fork: both About screens and the receiving side offer this build's source.
import 'dart:convert';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher.dart';

// A remote host is untrusted. Only offer a release tag on this fork's fixed origin,
// and never open it without an explicit tap.
void offerPeerSource(dynamic additions) {
  if (additions is! String || !additions.contains('gujo_source')) return;
  dynamic metadata;
  try {
    metadata = jsonDecode(additions);
  } on FormatException {
    return;
  }
  if (metadata is! Map) return;
  final source = metadata['gujo_source'];
  if (source is! String ||
      !RegExp(r'^https://github\.com/dalsoop/rustdesk-korean/tree/\d{1,4}\.\d{1,4}\.\d{1,4}-ko\.\d{1,2}$')
          .hasMatch(source)) return;
  BotToast.showSimpleNotification(
    title: 'GUJO Rustdesk · ${translate('fork_source')} · AGPL-3.0',
    subTitle: source.split('/').last,
    duration: const Duration(seconds: 10),
    onTap: () => launchUrl(Uri.parse(source)),
  );
}

class ForkNotice extends StatelessWidget {
  const ForkNotice({super.key});

  static void show(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(forkDisplayName),
        scrollable: true,
        content: const ForkNotice(),
        actions: [CloseButton(onPressed: () => Navigator.pop(context))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final source = bind.mainGetCommonSync(key: 'fork-source');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(translate('fork_notice')),
        TextButton.icon(
          icon: const Icon(Icons.code),
          label:
              Text('${translate('fork_source')} · ${source.split('/').last}'),
          onPressed: () => launchUrl(Uri.parse(source)),
        ),
        SelectableText(source),
        TextButton(
          child: const Text('GNU AGPL-3.0'),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('GNU AGPL-3.0'),
              content: SingleChildScrollView(
                child:
                    SelectableText(bind.mainGetCommonSync(key: 'fork-license')),
              ),
              actions: [CloseButton(onPressed: () => Navigator.pop(context))],
            ),
          ),
        ),
      ],
    );
  }
}

class ForkSourceButton extends StatelessWidget {
  const ForkSourceButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => ForkNotice.show(context),
        child: Text(translate('fork_source')),
      );
}
