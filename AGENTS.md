This file is written in English only.

# RustDesk Korean fork (dalsoop/rustdesk-korean)

A personal fork of upstream RustDesk 1.5.0 for the owner's own devices: Korean input and the
한/영 key across macOS, Windows, Linux and Android, plus two macOS apps built from one tree —
the main app "RustDesk (for korean)" (accepts incoming connections; to be removed from the owner's
Macs) and the second app "RustDesk (forked ranode)" (on-prem tab over Tailscale, internet tab over
the public RustDesk server, and from ko.23 also incoming from the tailnet; from ko.24 also by its
RustDesk ID, through the same per-Mac whitelist). Users: the owner's Macs, the office Linux server, the owner's Android phone,
the Windows machines that receive (set up by hand with upstream's options, docs/operations.md).
Releases are public GitHub prereleases/releases; from ko.24 macOS builds may also ship as internal
builds installed only on the owner's and the company's Macs. Nobody outside those devices is a target.
Nothing goes back upstream; upstream changes are merged in. Everything below this fork section,
from "# RustDesk Guide" on, is upstream's guide and stays byte-identical to upstream.

## Project structure (fork-owned parts)

```
rustdesk-korean/
├── CLAUDE.md                      → imports AGENTS.md (one line, upstream's)
├── AGENTS.md                      → this fork block, then upstream's guide unchanged
├── KOREAN.md                      → Korean user guide and release notes (stays Korean)
├── README.md                      → upstream README with a Korean fork section on top
├── build.py / build.rs            → flavor switch (RUSTDESK_FLAVOR), ko release number, macOS branding
├── res/
│   ├── osx-sign-notarize.sh       → macOS sign + notarize + zip (signing Mac only)
│   ├── android-sign-release.sh    → Android APK signing with the pinned certificate
│   ├── release-ko.py              → release driver: commit → GitHub release 1.5.0-ko.N (release Mac only)
│   ├── release-ko-build-macos.sh  → both macOS apps of one commit, run by the driver through the build queue
│   └── release-notes/             → optional per-release notes (`1.5.0-ko.N.md`) the driver publishes
├── .github/workflows/
│   ├── build-desktop-ko.yml       → manual only: the former Windows/Linux x64 release build (the pins reference)
│   ├── flutter-unit-test.yml      → 5 fork Flutter test files (Korean input, ranode) on push and PRs
│   └── fork-rust-tests.yml        → fork Rust unit tests (Linux x64) on push and PRs
├── docs/
│   ├── architecture.md            → fork components, the two apps, data flows
│   ├── business-rules.md          → Korean key rules, app identities, incoming policy, versions
│   ├── security-policy.md         → incoming policy, signing keys, secrets (SECURITY.md is upstream's)
│   ├── standards.md               → hard rules: minimal diff, versioning, verification
│   ├── engineering-notes.md       → traps (Tailscale CLI from a GUI app, macOS shortcuts, …)
│   ├── operations.md              → build, verify, release, install
│   ├── contracts.md               → release assets, update check, options, URL schemes
│   └── tracking/
│       ├── status.md              → what is released, what is next
│       ├── decisions/index.md     → decision records (NNNN-*.md)
│       ├── records/               → dated work records with measurements (YYMMDD-*.md)
│       └── findings.md            → unresolved problems
├── src/AGENTS.md                  → fork Rust modules (keys, flavor, updater, macOS input source)
└── flutter/AGENTS.md              → fork Flutter parts (ranode home, Tailscale, Korean soft keyboard)
```

## Hard rules

- Upstream code is given: change it only through thin, additive hooks; fork logic lives in
  fork-owned files (`src/hangul_key.rs`, `src/public_flavor.rs`, `src/fork_update.rs`,
  `src/platform/macos_input_source.rs`, `flutter/lib/common/tailscale*.dart`,
  `flutter/lib/desktop/pages/public_*.dart`, …). Never reformat or refactor upstream lines.
- The release number changes only in the `version:` line of `flutter/pubspec.yaml`
  (`1.5.0+<68*100+N>`); the protocol version `1.5.0` in `Cargo.toml` never changes.
- Bundle ids, app names and URL schemes of the two macOS apps never change
  (`com.carriez.rustdesk` / `RustDesk` / `rustdesk`; `net.ranode.rustdesk-public` /
  `RustDeskPublic` / `rustdeskpublic`): macOS permissions, settings and the service hang on them.
- Incoming connections to the owner's devices are accepted only from the Tailscale range
  100.64.0.0/10 (ranode from ko.23 also Tailscale's IPv6 fd7a:115c:a1e0::/48, and only when the
  connection arrives on this Mac's Tailscale interface, decision 0009), plus the office subnet on
  the company Craft Macs (set per Mac by the machine setup; from ko.24 only when the connection
  arrives on this Mac's own address in that subnet on a non-tunnel interface, the same rule);
  never from a public address, and ranode never through a relay. No change may open a device to
  the internet.
- The owner's personal release keys (Developer ID, notary key, Android key) never go into CI, a
  company store or the repo. The stable internal signing identity is a machine-setup build asset
  kept only in the vault and the build Mac's keychain, never in the repo or CI.

## Before you work

- Always: `docs/standards.md`, `docs/engineering-notes.md`, the `AGENTS.md` of the directory you edit.
- Before touching key handling (`src/hangul_key.rs`, `src/keyboard.rs`, macOS input source,
  Android soft keyboard): the 한/영 tables in `docs/business-rules.md`.
- Before touching the ranode app, its Tailscale code or incoming/outgoing behaviour:
  `docs/security-policy.md` and the Tailscale entries in `docs/engineering-notes.md`.
- Before a release or a version bump: `docs/operations.md` (release) and `docs/contracts.md`
  (asset names, update check).
- Before an upstream sync: the upstream-sync checklist in `docs/engineering-notes.md`.

## Report to the owner at once

- Anything that lets an address outside the Tailscale range (and, on the company Craft Macs, the
  office subnet) connect in, or turns on the direct port for such an address.
- A build whose Android signing certificate differs from the pinned one, a public macOS release
  that is not "Notarized Developer ID", or an internal macOS build not signed with the stable
  internal identity.
- A personal release key printed, committed or found in a company store; any signing key or
  secret printed or committed.
- A change that alters a bundle id, app name or URL scheme.

Everything else unresolved goes to `docs/tracking/findings.md`.


# RustDesk Guide

## Project Layout

### Directory Structure
* `src/` Rust app
* `src/server/` audio / clipboard / input / video / network
* `src/platform/` platform-specific code
* `src/ui/` legacy Sciter UI (deprecated)
* `flutter/` current UI
* `libs/hbb_common/` shared with the server: rendezvous proto, sockets, `Config` core
* `libs/base/` (crate `base`) client-only: option keys, message proto, file transfer, platform code
* `libs/scrap/` screen capture
* `libs/enigo/` input control
* `libs/clipboard/` clipboard
* `libs/base/src/config/keys.rs` the single import path for all options

### Key Components
- **Remote Desktop Protocol**: Custom protocol implemented in `src/rendezvous_mediator.rs` for communicating with rustdesk-server
- **Screen Capture**: Platform-specific screen capture in `libs/scrap/`
- **Input Handling**: Cross-platform input simulation in `libs/enigo/`
- **Audio/Video Services**: Real-time audio/video streaming in `src/server/`
- **File Transfer**: Secure file transfer implementation in `libs/base/src/fs.rs`

`hbb_common` is a git submodule shared with the server, so changing it costs a
round-trip. Put client-only code in `libs/base` instead; it is a normal
workspace member. `base::config::keys` re-exports the handful of keys
`hbb_common` still reads, so callers get the whole set from that one path.

### UI Architecture
- **Legacy UI**: Sciter-based (deprecated) - files in `src/ui/`
- **Modern UI**: Flutter-based - files in `flutter/`
  - Desktop: `flutter/lib/desktop/`
  - Mobile: `flutter/lib/mobile/`
  - Shared: `flutter/lib/common/` and `flutter/lib/models/`

## Rust Rules

* Avoid `unwrap()` / `expect()` in production code.
* Exceptions:

  * tests;
  * lock acquisition where failure means poisoning, not normal control flow.
* Otherwise prefer `Result` + `?` or explicit handling.
* Do not ignore errors silently.
* Avoid unnecessary `.clone()`.
* Prefer borrowing when practical.
* Do not add dependencies unless needed.
* Keep code simple and idiomatic.

### Logging

* `debug` and above are written to the log file. A log call that can fire
  repeatedly (per packet, frame, input event, or loop iteration, or at a rate a
  peer controls) must not use `debug` or higher unthrottled.
* For such a site, pick one:

  * `log::trace!` when the event is expected and the line only helps while
    actively debugging;
  * `hbb_common::throttled_log!(interval, level, ...)` when it signals a fault
    that should still show up in a user's log. It keeps one line per interval
    with a count of the rest. Use `hbb_common::log_throttle::LogThrottle`
    directly only when the decision drives more than one log call.

## Tokio Rules

* Assume a Tokio runtime already exists.
* Never create nested runtimes.
* Never call `Runtime::block_on()` inside Tokio / async code.
* Do not hide runtime creation inside helpers or libraries.
* Do not hold locks across `.await`.
* Prefer `.await`, `tokio::spawn`, channels.
* Use `spawn_blocking` or dedicated threads for blocking work.
* Do not use `std::thread::sleep()` in async code.

## Editing Hygiene

* Change only what is required.
* Prefer the smallest valid diff.
* Do not refactor unrelated code.
* Do not make formatting-only changes.
* Keep naming/style consistent with nearby code.

### Imports

* One `use` per crate. Everything a file takes from the same crate goes in a
  single braced block, not one statement per item:

  ```rust
  // no
  use base::fs;
  use base::message_proto::*;

  // yes
  use base::{fs, message_proto::*};
  ```

* The only reason to split is a `#[cfg(...)]` that does not apply to the whole
  block -- an attribute binds to one item, so a differently-gated import has to
  stand on its own. A `pub use` re-export likewise cannot join a plain `use`.

  ```rust
  #[cfg(not(feature = "flutter"))]
  use base::fs;
  use base::message_proto::*;
  ```

* When splitting an existing `use` because some of its items moved to another
  crate, fold each side into that crate's existing block rather than leaving a
  second statement behind.

### Comments

* Avoid comments unless they explain a non-obvious reason, constraint, or workaround.
* Never restate what the code does; prefer clearer code instead.
* If the code is self-explanatory, add no comment.

### Be minimally invasive

* Prefer purely additive changes: layer new (`#[cfg]`-gated) blocks or new functions around existing code instead of restructuring it. The ideal diff for a fix adds lines and modifies/deletes none.
* Do not extract or reshape existing code just to enable your new code; look for a mechanism that leaves existing lines untouched (e.g. hide/show an existing object instead of refactoring its construction into a helper for rebuilding).
* Accept a little duplication over a restructure. A new function that repeats a few lines of an existing one is a better diff than reshaping the original so both can share it.
* Put new logic in self-contained functions in the module it belongs to (platform-specific logic in `src/platform/`, with `use` inside the function body to avoid churning shared import blocks). Call sites in shared files (`src/tray.rs`, `src/core_main.rs`, `src/server/connection.rs`, …) should be thin one-line hooks.

### Scope check before touching shared code

* Before changing a shared trait, a shared struct, or the signature of a widely used function, check whether the bug or feature is specific to one path. If it is, keep the change inside that path unless that is impossible, and say in the PR why it was.
* If an unrelated caller needs `Default::default()`, `None`, or another placeholder solely to satisfy a signature you changed, the diff is too broad: stop and redesign.
* The expected shape of a fix is a new function in the feature's own module, plus at most a new field or a thin hook in the shared code it needs. Feature-specific state belongs beside the feature's existing state, not in a new abstraction every caller has to learn.

### Mandatory regression-surface check

Before considering any implementation complete, perform a minimization pass over the final diff.

* Inspect every modified existing file and every modified existing code path. Each must be strictly necessary for the requested change. Revert changes that are merely cleanup, refactoring, consistency improvements, or fixes for pre-existing issues.
* For new features, preserve the existing implementation path when the feature is disabled or unsupported whenever practical. `feature off` should run the old code, not a rewritten equivalent.
* Do not route existing behavior through a new abstraction merely to share code with the new feature. Prefer a parallel new function or a small amount of duplication over changing a proven existing path.
* Keep new implementation logic in new or feature-specific modules. Changes to shared/core files should normally be thin hooks, capability checks, or protocol plumbing.
* Do not fix unrelated pre-existing bugs in the same PR. Put them in a separate change unless they directly block correctness or security of the requested work.
* For submodule bumps, inspect the exact commit range and ensure unrelated changes are not being pulled into the parent PR.
* Before finalizing, explicitly report the regression surface: list the existing files and existing runtime paths whose behavior changed, and explain why each change is unavoidable.
* During review, treat an unnecessarily modified legacy path as a review finding even if tests pass and the rewritten behavior appears equivalent.

### Corner cases raised in review

A refactor added to cover a corner case rarely converges. Each new counter, timestamp, cache or eviction/expiry rule interacts with state that existing code relies on, and the next review round finds the problems it introduced.

* A corner case is still worth fixing when the fix is easy and low-risk: a local change of a few lines that adds no state and changes no existing lookup, such as moving a check or refusing bad input earlier.
* When the only fix needs new state, a new lifecycle rule or a restructure, and the code already fails cleanly there or behaves as master does, document it as a known limit in the PR instead. Anything beyond the easy fix needs the maintainer's explicit go-ahead first.
* Before adding state that reorders, expires or reuses existing data, list every lookup that reads that data and check each one still holds.
* Prefer a clean failure, where the operation reports an error, over machinery that tries to make a rare case succeed.
* A severity label from any reviewer (P1, Critical, Major) is not a triage result. Apply the next rule by consequence, not by label.
* A corner case whose fix needs new state is fixed only when it crashes, loses data, weakens security, or a user has reported it. A rare cosmetic or layout glitch (e.g. rotation during an active drag, a feature that is off by default) is a known limit: reply once, list it under "Known limits" in the PR body, and leave the code alone.
* When a finding is about behavior an earlier commit of this same PR introduced, fix it by removing or simplifying that commit, not by adding a layer on top.
* Judge growth across all rounds, not per round. If review follow-ups have grown the non-test diff by more than half of the first fix, or added a new kind of state (handles into another component, cross-component references, deferred / post-frame callbacks, timers, caches, flags), stop and ask the maintainer before pushing.
* When keeping the user's preferred state is hard in a rare case, fall back to a deterministic default computed from the current inputs. Do not coordinate mutable state across components or frames to preserve the preference.

## Tests

* A fix gets regression tests for the reported behavior only: they fail on master and pass with the fix. One to three tests is normal.
* Assert what the user sees or what the API returns. Do not test private state, the order an algorithm runs its steps in, or each corner case raised in review.
* Do not add test infrastructure (browser runners, golden/screenshot harnesses, new mock layers, test-only hooks in production code) for a bug fix unless the maintainer asks.
* If the test diff is more than twice the fix, cut it back to the tests that pin the reported behavior. A state that needs long setup to reach is usually too rare to fix.
* When the number of tests needed to describe the behavior keeps growing, the implementation is too complex: simplify it instead of adding tests.

## Reviewing a PR

* Review only what the diff introduces. Verify ownership with `gh pr diff` before reporting a finding — if the offending lines are untouched context, it is a pre-existing problem, not this PR's.
* List pre-existing problems in a separate section at the end, or leave out the ones that are not fatal. Never mix them into the findings the author has to fix.
* Before re-reviewing, read the author's reply comments. Do not re-raise items they declined on scope grounds.
* State a finding's consequence exactly: distinguish "the value is lost" from "the shortcut is inert but the value still saves".
* Do not report a rare corner case as blocking when fixing it needs new state; mark it as a known limit the author may leave unfixed.
* Treat growth across review rounds as a finding: if the latest commits add more state than the original fix, say so instead of asking for more handling.

## Localization (`src/lang/*.rs`)

Each file is a `HashMap<key, translation>`. Layout:

* `template.rs` is the master list of every key. **Never edit it** as part of translation work.
* `en.rs` holds only the keys whose English display text differs from the key itself.
* Every other file (`de.rs`, `fr.rs`, …) carries the full key set; an untranslated entry has an empty value: `("key", "")`.
* `it.rs` is maintained by hand by its translator. Never fill or change its entries; when adding new keys, append them to it with `""` and leave the translation to the maintainer.

### Finding the English source for a key

When filling an empty entry, determine the source English text with this rule:

* If `key` exists in `en.rs` **with a non-empty value**, that value is the source text (look it up in `en.rs`).
* Otherwise the **key string itself is the source text** (the key is already plain English).

Then translate that source into the file's target language (infer the language from the file's existing non-empty entries / filename).

### Translation hygiene

* Only fill empty values. Never change keys, and never touch existing non-empty translations.
* Preserve placeholders (`{}`) and escape sequences (`\n`, `\"`) exactly as in the source.
* Do not translate brand or technical tokens: `RustDesk`, `Socks5`, `TLS`, `UAC`, `Wayland`, `X11`, `TCP`, `UDP`, `2FA`, `RDP`, `D3D`, etc.
* Copy URL values (e.g. `doc_*` keys) verbatim from `en.rs`.

### Adding new keys (feature work)

* New English-text keys use sentence case, not Title Case: `Use ID whitelisting`, **not** `Use ID Whitelisting`. Acronyms (ID, IP, 2FA…) stay uppercase. Legacy Title-Case keys (e.g. `Use IP Whitelisting`) stay as-is — do not rename them.
* Since the key itself is the English display text, a sentence-case key usually needs **no** `en.rs` entry; add one only when the display text must differ from the key (e.g. `*_tip` keys).
* Append each new key to `template.rs` (with `""`) and to every `src/lang/*.rs` file (translated, or `""` if unsure; always `""` for `it.rs`), at the end of the list.
