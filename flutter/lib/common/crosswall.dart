// Korean fork: Crosswall Support identity and pure helpers (docs/crosswall-support.md).
// No FFI here, so tests can import it.

/// The core's app name under RUSTDESK_FLAVOR=crosswall (src/crosswall.rs).
const kCrosswallAppName = 'CrosswallSupport';
const kCrosswallDisplayName = 'Crosswall Support';

/// The flavor comes from the running core, never from a setting or an environment variable.
bool isCrosswallAppName(String internal, {required bool linux}) =>
    linux && internal == kCrosswallAppName;

/// The product a peer's automated source notice names, or null when it is not one of ours.
String? sourceNoticeName(String text) {
  for (final name in const ['GUJO RustDesk', 'GUJO Rustdesk', kCrosswallDisplayName]) {
    if (text.startsWith('[$name · automated AGPL-3.0 source notice] ')) {
      return name;
    }
  }
  return null;
}

/// Skip the session toast when the peer runs the exact same release tag as this build.
bool shouldToastPeerSource(String source, {required String ownSource}) =>
    ownSource.isEmpty || source != ownSource;

/// A local click may admit only a remote-desktop request that is alone: a second request
/// must never inherit a click meant for the first.
bool crosswallCanAccept({required bool remoteDesktop, required int pending}) =>
    remoteDesktop && pending == 1;

/// The local support request as the core reports it ("idle", "paired", "waiting <code> <secs>").
class CrosswallRequest {
  final String? code;
  final int secondsLeft;
  final bool paired;
  const CrosswallRequest.idle()
      : code = null,
        secondsLeft = 0,
        paired = false;
  const CrosswallRequest._(this.code, this.secondsLeft, this.paired);

  bool get waiting => code != null;

  static CrosswallRequest parse(String state) {
    final parts = state.trim().split(' ');
    if (parts.first == 'paired') return const CrosswallRequest._(null, 0, true);
    if (parts.length == 3 &&
        parts[0] == 'waiting' &&
        RegExp(r'^\d{6}$').hasMatch(parts[1])) {
      final secs = int.tryParse(parts[2]);
      if (secs != null && secs > 0) return CrosswallRequest._(parts[1], secs, false);
    }
    return const CrosswallRequest.idle();
  }

  /// How the code is read out: "482 917".
  String get display => code == null ? '' : '${code!.substring(0, 3)} ${code!.substring(3)}';
}
