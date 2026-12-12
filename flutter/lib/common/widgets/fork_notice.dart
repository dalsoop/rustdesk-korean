// Korean fork: both About screens and the receiving side offer this build's source.
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher.dart';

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
          label: Text('${translate('fork_source')} · ${source.split('/').last}'),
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
                child: SelectableText(bind.mainGetCommonSync(key: 'fork-license')),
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
