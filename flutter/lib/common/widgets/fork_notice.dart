// Korean fork: both About screens and the receiving side offer this build's source.
import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/crosswall.dart';
import 'package:flutter_hbb/common/public_layout.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher.dart';

// A remote host is untrusted. Only offer a release tag on this fork's fixed origin,
// and never open it without an explicit tap.
bool offerPeerSource(dynamic text) {
  if (text is! String) return false;
  final name = sourceNoticeName(text);
  if (name == null) return false;
  final source = text.substring('[$name · automated AGPL-3.0 source notice] '.length);
  if (!RegExp(
          r'^https://github\.com/dalsoop/rustdesk-korean/tree/\d{1,4}\.\d{1,4}\.\d{1,4}-ko\.\d{1,2}$')
      .hasMatch(source)) return false;
  final ownSource = bind.mainGetCommonSync(key: 'fork-source');
  if (!shouldToastPeerSource(source, ownSource: ownSource)) return true;
  BotToast.showSimpleNotification(
    title: '$name · ${translate('fork_source')} · AGPL-3.0',
    subTitle: source.split('/').last,
    duration: const Duration(seconds: 10),
    onTap: () => launchUrl(Uri.parse(source)),
  );
  return true;
}

class ForkNotice extends StatelessWidget {
  const ForkNotice({super.key});

  // Flush with the notice text above, in the link colour, not indented grey.
  static final ButtonStyle _linkStyle = TextButton.styleFrom(
    foregroundColor: MyTheme.accent,
    padding: EdgeInsets.zero,
    minimumSize: const Size(0, 32),
    alignment: Alignment.centerLeft,
  );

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
        Text(keepKoreanWords(
            translate(isCrosswallSupport ? 'crosswall_notice' : 'fork_notice'))),
        TextButton.icon(
          style: _linkStyle,
          icon: const Icon(Icons.code, size: 18),
          label:
              Text('${translate('fork_source')} · ${source.split('/').last}'),
          onPressed: () => launchUrl(Uri.parse(source)),
        ),
        SelectableText(source),
        TextButton(
          style: _linkStyle,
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
