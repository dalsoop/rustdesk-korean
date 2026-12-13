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
  for (final name in const ['GUJO Rustdesk', kCrosswallDisplayName]) {
    if (text.startsWith('[$name · automated AGPL-3.0 source notice] ')) {
      return name;
    }
  }
  return null;
}

/// A local click may admit only a remote-desktop request that is alone: a second request
/// must never inherit a click meant for the first.
bool crosswallCanAccept({required bool remoteDesktop, required int pending}) =>
    remoteDesktop && pending == 1;
