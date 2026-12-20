// Korean fork, RustDesk Public flavor: what a new user needs on the home
// screen. A first-run guide that picks the start tab, the left-pane card on
// how this Mac receives connections over Tailscale, a next step for every Tailscale
// state, the reason a device card cannot be used, and the internet sign-in.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/public_layout.dart';
import 'package:flutter_hbb/common/tailscale.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_home_page.dart'
    show setPasswordDialog;
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/multi_window_manager.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

const String kOptionPublicWelcomeDone = 'public-welcome-done';
const String kOptionPublicStartTab = 'public-start-tab';
const String _kStartTabInternet = 'internet';
const String _kStartTabOnPrem = 'onprem';
const String _kTailscaleDownloadUrl = 'https://tailscale.com/download/mac';

bool get publicWelcomeDone =>
    bind.getLocalFlutterOption(k: kOptionPublicWelcomeDone) == 'Y';

bool get publicStartsOnInternet =>
    bind.getLocalFlutterOption(k: kOptionPublicStartTab) == _kStartTabInternet;

/// Asks how the user will connect; [onChoose] gets true for the internet tab.
/// Closing it without a choice keeps the start tab as it was. Without
/// Tailscale on this Mac ([teamDevices] false) there is nothing to choose: the
/// guide explains the internet connection alone.
void showPublicWelcome(void Function(bool internet) onChoose,
    {bool teamDevices = true}) {
  if (!teamDevices) {
    _showInternetOnlyWelcome();
    return;
  }
  gFFI.dialogManager.show((setState, close, context) {
    void finish(bool? internet) {
      bind.setLocalFlutterOption(k: kOptionPublicWelcomeDone, v: 'Y');
      close();
      if (internet == null) return;
      bind.setLocalFlutterOption(
          k: kOptionPublicStartTab,
          v: internet ? _kStartTabInternet : _kStartTabOnPrem);
      onChoose(internet);
    }

    final hint = TextStyle(fontSize: 12, color: Theme.of(context).hintColor);
    return CustomAlertDialog(
      title: Text(translate('Welcome to {$kPublicAppDisplayName}')),
      contentBoxConstraints: const BoxConstraints(maxWidth: 460),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(keepKoreanWords(translate('public_welcome_tip'))),
          const SizedBox(height: 14),
          _choiceCard(context, Icons.lan_outlined, 'Connect to team devices',
              'public_onprem_choice_tip', () => finish(false)),
          const SizedBox(height: 10),
          _choiceCard(context, Icons.public, 'Connect over the internet',
              'public_internet_choice_tip', () => finish(true)),
          const SizedBox(height: 14),
          Text(keepKoreanWords(translate('public_incoming_tip')), style: hint),
        ],
      ),
      actions: [
        dialogButton('Later', onPressed: () => finish(null), isOutline: true),
      ],
      onCancel: () => finish(null),
    );
  });
}

void _showInternetOnlyWelcome() {
  gFFI.dialogManager.show((setState, close, context) {
    void finish() {
      bind.setLocalFlutterOption(k: kOptionPublicWelcomeDone, v: 'Y');
      close();
    }

    final hint = TextStyle(fontSize: 12, color: Theme.of(context).hintColor);
    return CustomAlertDialog(
      title: Text(translate('Welcome to {$kPublicAppDisplayName}')),
      contentBoxConstraints: const BoxConstraints(maxWidth: 460),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(keepKoreanWords(translate('public_welcome_internet_tip'))),
          const SizedBox(height: 14),
          Text(keepKoreanWords(translate('public_incoming_no_tailscale_tip')),
              style: hint),
        ],
      ),
      actions: [dialogButton('Start', onPressed: finish)],
      onSubmit: finish,
      onCancel: finish,
    );
  });
}

Widget _choiceCard(BuildContext context, IconData icon, String title,
    String tip, VoidCallback onTap) {
  final theme = Theme.of(context);
  return InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Icon(icon, size: 28, color: MyTheme.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(translate(title),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text(keepKoreanWords(translate(tip)),
                    style: TextStyle(fontSize: 12, color: theme.hintColor)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: theme.hintColor),
        ],
      ),
    ),
  );
}

/// "GUJO Rustdesk 1.5.0 (ko.N)" in the tab bar, so this window is never taken for the main
/// RustDesk app. The fork build number is upstream build * 100 + N (pubspec.yaml).
class PublicAppLabel extends StatelessWidget {
  const PublicAppLabel({Key? key}) : super(key: key);

  static final Future<String> _versionOnce = _version();

  static Future<String> _version() async {
    final version = await bind.mainGetVersion();
    final build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
    return build != null && build >= 100 ? '$version (ko.${build % 100})' : version;
  }

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).hintColor;
    return FutureBuilder<String>(
      future: _versionOnce,
      builder: (context, snapshot) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          loadIcon(16),
          const SizedBox(width: 6),
          const Text(kPublicAppDisplayName,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          if (snapshot.hasData) const SizedBox(width: 6),
          if (snapshot.hasData)
            Text(snapshot.data!, style: TextStyle(fontSize: 12, color: hint)),
        ],
      ),
    );
  }
}

/// Left pane card in place of the incoming ID and password board: how other
/// tailnet devices reach this Mac. The ID is shown, the one-time password is not.
class PublicIntroCard extends StatefulWidget {
  const PublicIntroCard({Key? key}) : super(key: key);

  @override
  State<PublicIntroCard> createState() => _PublicIntroCardState();
}

class _PublicIntroCardState extends State<PublicIntroCard> {
  bool _passwordSet = false;

  @override
  void initState() {
    super.initState();
    Tailscale.latest.addListener(_onTailscaleRead);
    gFFI.serverModel.addListener(_onTailscaleRead);
  }

  @override
  void dispose() {
    Tailscale.latest.removeListener(_onTailscaleRead);
    gFFI.serverModel.removeListener(_onTailscaleRead);
    super.dispose();
  }

  // No timer of its own: each finished Tailscale read (and a fetched ID)
  // rebuilds the card, and every build re-reads the password state a settings
  // change may have altered.
  void _onTailscaleRead() {
    if (mounted) setState(() {});
  }

  Future<void> _readPasswordSet() async {
    final set =
        (await bind.mainGetCommon(key: "permanent-password-set")) == "true";
    if (mounted && set != _passwordSet) setState(() => _passwordSet = set);
  }

  @override
  Widget build(BuildContext context) {
    _readPasswordSet();
    final theme = Theme.of(context);
    final line = TextStyle(fontSize: 12, color: theme.hintColor);
    final snapshot = Tailscale.latest.value;
    final ip = snapshot != null && snapshot.state == TailscaleState.running
        ? snapshot.selfIpv4
        : null;
    final id = gFFI.serverModel.serverId.text;
    final hasId = id.isNotEmpty && id != translate('Generating ...');
    Widget copyButton(String text) => Tooltip(
          message: translate('Copy'),
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () {
              Clipboard.setData(ClipboardData(text: text));
              showToast(translate('Copied'));
            },
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(Icons.copy, size: 13, color: theme.hintColor),
            ),
          ),
        );
    // The value and its copy button move to the next line together when the
    // line is too narrow, instead of the button standing alone on a line.
    Widget copyLine(String text, String value) {
      final at = text.lastIndexOf(value);
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (at > 0) Text(text.substring(0, at), style: line),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(at < 0 ? text : text.substring(at), style: line)),
            copyButton(value),
          ]),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(translate('Receive connections on this Mac'),
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          if (hasId) copyLine('${translate('ID')}: $id', id),
          if (hasId) const SizedBox(height: 4),
          if (ip != null)
            copyLine(translate('public_incoming_address_{$ip}'), ip)
          else
            Text(
                keepKoreanWords(translate(_tailscaleStateUnsettled(snapshot?.state)
                    ? 'public_incoming_checking_tailscale'
                    : 'public_incoming_needs_tailscale')),
                style: line),
          const SizedBox(height: 4),
          Text(
              translate(_passwordSet
                  ? 'public_password_set'
                  : 'public_password_not_set'),
              style: line),
          if (Get.isRegistered<RxBool>(tag: 'stop-service'))
            Obx(() => Get.find<RxBool>(tag: 'stop-service').value
                ? Text(keepKoreanWords(translate('public_incoming_stopped')),
                    style: line.copyWith(color: theme.colorScheme.error))
                : const SizedBox.shrink()),
          // Read on every rebuild (each Tailscale read): another app holding
          // the direct port means nothing reaches this app until it restarts.
          if (bind.mainPublicDirectPortBusy())
            Text(keepKoreanWords(translate('public_incoming_port_busy')),
                style: line.copyWith(color: theme.colorScheme.error)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                  textStyle: const TextStyle(fontSize: 13),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 10)),
              onPressed: () =>
                  setPasswordDialog(notEmptyCallback: _readPasswordSet),
              child: Text(translate('Set permanent password')),
            ),
          ),
          const SizedBox(height: 14),
          Text(keepKoreanWords(translate('public_incoming_tip')),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.hintColor, height: 1.45)),
        ],
      ),
    );
  }
}

// Not known yet, starting up, or not answering: the address may still come.
bool _tailscaleStateUnsettled(TailscaleState? state) =>
    state == null ||
    state == TailscaleState.connecting ||
    state == TailscaleState.notResponding ||
    state == TailscaleState.unreadable;

/// The next step for an on-prem tab that has no device to show. [state] is
/// [TailscaleState.running] when the tailnet simply has no other device.
class PublicTailscaleGuide extends StatelessWidget {
  final TailscaleState state;
  // Null while a read is already running.
  final VoidCallback? onCheckAgain;
  final VoidCallback onUseInternet;

  const PublicTailscaleGuide({
    Key? key,
    required this.state,
    required this.onCheckAgain,
    required this.onUseInternet,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, String title, String tip) = switch (state) {
      TailscaleState.notResponding => (
          Icons.sync_problem,
          'Tailscale is not responding',
          'public_ts_not_responding_tip'
        ),
      TailscaleState.notFound => (
          Icons.download_outlined,
          'Tailscale is not installed',
          'public_ts_install_tip'
        ),
      TailscaleState.unreadable => (
          Icons.help_outline,
          'Could not read the Tailscale status',
          'public_ts_unreadable_tip'
        ),
      TailscaleState.stopped => (
          Icons.power_settings_new,
          'Tailscale is turned off',
          'public_ts_off_tip'
        ),
      TailscaleState.connecting => (
          Icons.sync,
          'Tailscale is connecting',
          'public_ts_connecting_tip'
        ),
      TailscaleState.otherUser => (
          Icons.people_outline,
          'Tailscale is in use by another user',
          'public_ts_other_user_tip'
        ),
      TailscaleState.needsLogin => (
          Icons.login,
          'Sign in to Tailscale',
          'public_ts_login_tip'
        ),
      TailscaleState.needsApproval => (
          Icons.hourglass_empty,
          'Waiting for administrator approval',
          'public_ts_approval_tip'
        ),
      TailscaleState.running => (
          Icons.devices_other,
          'No other devices in this network',
          'public_ts_empty_tip'
        ),
    };
    final canOpenApp = state == TailscaleState.stopped ||
        state == TailscaleState.needsLogin ||
        state == TailscaleState.notResponding ||
        state == TailscaleState.unreadable ||
        state == TailscaleState.otherUser;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: theme.hintColor),
              const SizedBox(height: 12),
              Text(translate(title),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(keepKoreanWords(translate(tip)),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: theme.hintColor)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (state == TailscaleState.notFound)
                    ElevatedButton(
                      onPressed: () =>
                          launchUrl(Uri.parse(_kTailscaleDownloadUrl)),
                      child: Text(translate('Download Tailscale')),
                    ),
                  if (canOpenApp)
                    ElevatedButton(
                      onPressed: () async {
                        if (!await Tailscale.openApp()) {
                          showToast(translate('Tailscale not found'));
                        }
                      },
                      child: Text(translate('Open Tailscale')),
                    ),
                  OutlinedButton(
                    onPressed: onCheckAgain,
                    child: Text(translate('Check again')),
                  ),
                  if (state != TailscaleState.running)
                    TextButton(
                      onPressed: onUseInternet,
                      child: Text(translate('Connect over the internet instead')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// noAnswer: online in Tailscale, but neither its port nor its RustDesk answered.
enum PublicPeerProblem { directOff, missing, noAnswer, offline }

/// Says why [deviceName] cannot take a connection and what to do about it.
void showPublicPeerHelp(String deviceName, PublicPeerProblem problem) {
  final tip = switch (problem) {
    PublicPeerProblem.directOff => 'public_direct_off_help',
    PublicPeerProblem.missing => 'public_missing_help',
    PublicPeerProblem.noAnswer => 'public_no_answer_help',
    PublicPeerProblem.offline => 'public_offline_help',
  };
  gFFI.dialogManager.show((setState, close, context) {
    return CustomAlertDialog(
      title: Text(deviceName),
      content: Text(keepKoreanWords(translate(tip))),
      actions: [dialogButton('OK', onPressed: close)],
      onSubmit: close,
      onCancel: close,
    );
  });
}

/// The public server refused a connection because nobody is signed in. Says so
/// in the user's language and offers the same sign-in dialog as the home
/// screen; after a sign-in the main window refreshes its account and
/// [onSignedIn] tries the connection again. Otherwise the connection closes,
/// as after any connection error.
void showPublicLoginRequiredBox(
    OverlayDialogManager dialogManager, String title, VoidCallback onSignedIn) {
  dialogManager.dismissAll();
  void closeSession() {
    dialogManager.dismissAll();
    closeConnection();
  }

  Future<void> signIn() async {
    dialogManager.dismissAll();
    if (await loginDialog() == true) {
      rustDeskWinManager.call(WindowType.Main, kWindowRefreshCurrentUser, '');
      onSignedIn();
    } else {
      closeConnection();
    }
  }

  dialogManager.show(
    (setState, close, context) => CustomAlertDialog(
      title: null,
      content: SelectionArea(
          child: msgboxContent('error', title, 'public_login_required_tip')),
      actions: [
        dialogButton('Close', onPressed: closeSession, isOutline: true),
        dialogButton('Login', onPressed: signIn),
      ],
      onSubmit: signIn,
      onCancel: closeSession,
    ),
    tag: 'public-login-required',
  );
}

/// Shown above the internet tab while no account is signed in: the public
/// server needs the controlling side to sign in.
class PublicInternetLoginBanner extends StatelessWidget {
  const PublicInternetLoginBanner({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (gFFI.userModel.userName.value.isNotEmpty) {
        return const SizedBox.shrink();
      }
      return Container(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: MyTheme.accent),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: MyTheme.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(keepKoreanWords(translate('public_internet_login_tip')),
                  style: const TextStyle(fontSize: 13)),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: loginDialog,
              child: Text(translate('Login')),
            ),
          ],
        ),
      );
    });
  }
}
