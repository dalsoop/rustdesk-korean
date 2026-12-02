This file is written in English only.

# Architecture (fork-owned parts)

Upstream RustDesk 1.5.0 is the base: a Rust core (`src/`, `libs/`) compiled into a library that the
Flutter UI (`flutter/`) calls through flutter_rust_bridge (`src/flutter_ffi.rs`). The fork adds
the components below on top of it.

## Component map

| Component | Where | Role | Depends on |
|---|---|---|---|
| Peer 한/영 key mapping | `src/hangul_key.rs`, hooks in `src/keyboard.rs` | Controlling side: replaces the local 한/영 key (or the Mac's input-source shortcut) with the peer OS's own 한/영 key before it is sent | upstream key event pipeline (`rdev`), option `enable-peer-hangul-key` |
| macOS input-source switch | `src/platform/macos_input_source.rs`, `src/platform/macos.mm`, hook in `src/server/input_service.rs` | Controlled Mac: an arriving F18 / Hangul / LANG1 key triggers the Mac's own "previous input source" shortcut at HID level, or a direct TIS switch | option `enable-input-source-toggle`, macOS TIS / CGEvent |
| Local hotkey pause | `src/platform/macos.mm`, `src/platform/macos_input_source.rs` | Controlling Mac: turns off its own input-source shortcuts while a remote window holds the keyboard, restores them after | macOS symbolic hotkeys |
| Android Korean soft keyboard | `flutter/lib/models/soft_keyboard_input_utils.dart`, `hangul_dubeolsik.dart`, `korean_toggle_key.dart`, `flutter/lib/mobile/pages/remote_page.dart` | Phone: diffs keyboard edits by grapheme, sends 두벌식 keys + F19/F24 to Linux, 한/영 button | upstream input model |
| Fork update check | `src/fork_update.rs`, edits in `src/updater.rs`, `build.rs` | Compares this build's ko number with the fork's GitHub "Latest" release | GitHub releases API |
| Build flavor | `build.rs` (`RUSTDESK_BUILD_FLAVOR`), `build.py` (`RUSTDESK_FLAVOR`, `Flavor.xcconfig`), `flutter/macos/Runner/Configs/AppInfo.xcconfig` | Chooses main app or ranode at build time | — |
| ranode core | `src/public_flavor.rs`, gates in `src/common.rs`, `src/platform/macos.rs`, `src/core_main.rs` | App name `RustDeskPublic`, pinned options plus the per-Mac incoming policy, `--set-permanent-password` / `--set-incoming-policy`, no upstream service install, the user-session server agent plist (`--server-agent-plist`, ko.28), one-time cleanup, LAN discovery probe | `hbb_common::config` |
| ranode home | `flutter/lib/desktop/pages/public_home.dart`, `public_onboarding.dart`, `flutter/lib/common/public_onprem.dart`, `public_login.dart`, `tailscale_range.dart` | On-prem tab (Tailscale devices) and internet tab (public server), first-run guide | Tailscale module, ranode core via FFI |
| Tailscale module | `flutter/lib/common/tailscale.dart` | Runs the local `tailscale` CLI (status, profiles, switch), probes TCP 21118 on peers | the Tailscale app / CLI on the same Mac |
| Release tooling | `res/release-ko.py`, `res/release-ko-build-macos.sh`, `res/release-ko-build-windows.ps1`, `res/osx-sign-notarize.sh`, `res/android-sign-release.sh`, `flutter-unit-test.yml` | Release driver; build macOS (m5m1) and Windows (win-build); sign/notarize macOS, sign Android | owner's signing keys, the upstream-mono GitLab CI (Linux, Android) |

Dependency direction: fork Flutter code → FFI (`mainIsPublicFlavor`, `mainPublicProbeRustdesk`) → fork
Rust modules → upstream. Upstream code calls fork code only through one-line hooks.

## The two macOS apps

One source tree, two builds. `RUSTDESK_FLAVOR=public` is read by `build.py` (writes
`flutter/macos/Runner/Configs/Flavor.xcconfig`, copies the globe icon) and by `build.rs` (emits
`RUSTDESK_BUILD_FLAVOR`, so `public_flavor::is_public()` is a compile-time constant). Unset → main app.

| | Main app | ranode |
|---|---|---|
| Display name | "RustDesk (for korean)" (localized display name added by `build.py` after the build) | "RustDesk (forked ranode)" |
| Bundle file | `/Applications/RustDesk.app` | `/Applications/RustDesk (forked ranode).app` |
| Bundle id / app name / scheme | `com.carriez.rustdesk` / `RustDesk` / `rustdesk` | `net.ranode.rustdesk-public` / `RustDeskPublic` / `rustdeskpublic` |
| Config, IPC socket, logs | under `RustDesk` | under `RustDeskPublic` (never shared) |
| Rendezvous server | the owner's own RustDesk server, reachable only inside Tailscale | public RustDesk server (internet tab; registers its ID there, shown in the left pane from ko.24) |
| Incoming | yes; direct port 21118 + whitelist 100.64.0.0/10 set on each Mac with `sudo RustDesk --option` | from ko.23 yes, in its own GUI process (from ko.28, where the server agent is installed, in that agent's `--server` process instead): pinned `direct-server=Y`, whitelist 100.64.0.0/10 and fd7a:115c:a1e0::/48, arriving on the Tailscale interface only (decision 0009), permanent password only; from ko.24 also by ID via the public server, whitelist + the Mac's extra private subnets (arriving on this Mac's own address in that subnet on a non-tunnel interface) and approve mode from `--set-incoming-policy` (read at start); until ko.22 no |
| Service (LaunchDaemon/Agent) | upstream's service can be installed per Mac; the owner does not need login-screen access | upstream's install (LaunchDaemon, login-window agent, admin prompt) refused in code; from ko.28 only the user-session server agent `com.carriez.RustDeskPublic_server` (`--server`, `Aqua` only, `KeepAlive`), printed by `--server-agent-plist` and installed by the machine setup on the receiving Macs (decision 0011). With it running, the GUI is an IPC client of that `--server` (upstream's flow) and quitting the GUI does not stop receiving |

Both use TCP 21118 (direct access) and UDP 21119 (LAN discovery) when they listen, so only one of
them can listen at a time.

## Representative flow: on-prem connect from ranode

1. `public_home.dart` asks `Tailscale.read()`; `tailscale.dart` finds the binary
   (`/Applications/Tailscale.app/Contents/MacOS/Tailscale`, then `PATH`, then `/opt/homebrew/bin`,
   `/usr/local/bin`; the app bundle last while `/var/run/tailscaled.socket` exists) and runs
   `status --json` and `switch --list` with a 5 s timeout. The page reads again every 5 s while
   the on-prem tab waits for Tailscale, otherwise every 30 s and on coming to the front.
2. Exit code, stdout and stderr become `TailscaleState` (`notFound`, `notResponding`,
   `unreadable`, `stopped`, `connecting`, `otherUser`, `needsLogin`, `needsApproval`, `running`)
   plus devices and profiles (a failed `switch --list` keeps the last profiles).
3. For every device with an IPv4 the tab opens TCP to `<tailscale ip>:21118` (1.5 s: open,
   refused or no answer); to each online one it also sends a UDP discovery ping to 21119 through
   `mainPublicProbeRustdesk` to read the peer's RustDesk ID and hostname. A timed re-read repeats
   this only for devices whose online state or IP changed.
4. The device lands in a section ("바로 접속", "직접 접속 꺼짐", "확인 중", "RustDesk 응답 없음", "오프라인").
5. A click connects to the device's current Tailscale IP as the peer id; the peer accepts because
   the IP is inside its whitelist and its direct server is on.

## Boundaries

- What crosses into the owner's devices: only connections from 100.64.0.0/10 (ranode also
  fd7a:115c:a1e0::/48, and on a company Craft Mac's ranode the office subnet) to port 21118, by
  Tailscale IP or by RustDesk ID through the public RustDesk server, or via the owner's server
  inside Tailscale. ranode is registered with the public RustDesk server; a peer arriving that way
  on a direct path is checked by its own address, and ranode refuses every relayed incoming
  connection before opening it (its address is only the server's claim; decision 0009 addendum),
  so only a direct path from an allowed network gets in. A Tailscale-range address that reaches ranode outside its Tailscale
  interface is refused (decision 0009), and an office-subnet address is accepted only on this
  Mac's own address in that subnet on a non-tunnel interface with the route back through it.
- ranode does not answer LAN discovery on UDP 21119 (upstream starts that listener only for an
  "installed" app), so other Macs find a ranode-only Mac through TCP 21118 alone.
- The Tailscale module never talks to Tailscale's servers or LocalAPI; it only runs the local CLI.
- Release keys never enter GitHub Actions or any CI; GitHub Actions runs the fork's tests, the
  upstream-mono GitLab CI builds Linux and Android unsigned, and the Windows build VM builds Windows
  unsigned.
