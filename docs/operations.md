This file is written in English only.

# Operations

## Machines (by role)

- **macOS build Mac**: an Apple Silicon Mac with Rust 1.81+, Flutter 3.24.5, Xcode; builds both
  macOS apps (arm64 only).
- **Signing Mac**: holds the age key for the SOPS repo with the owner's Developer ID and notary
  key, `bwsx` access to the Bitwarden Secrets Manager project `android-signing`, `rcodesign`, `sops`,
  Xcode command-line tools, Android build-tools 34.0.0 and JDK 17.
- Both roles are played by the owner's Mac Studio `m5m1` (checked 2026-11-21: it holds `~/work/sdk`
  with Flutter 3.24.5, vcpkg, Android build-tools and JDK 17, the SOPS checkout and age key, the
  Developer ID and `bwsx`; ko.21 to ko.23 were built, signed and released there by agents). The
  owner's device table in the machine-setup repo stays the binding if this changes.
- The signing scripts' defaults are set for `m5m1`. On any other Mac override:

| Variable | Script | Role | Default (`m5m1`) |
|---|---|---|---|
| `PRINCIPAL_SECRETS_ROOT` | osx-sign-notarize | checkout of the SOPS repo with `secrets/macbook-tools/` | `~/.environment-secret-broker/principal-secrets-mono` |
| `SOPS_AGE_KEY_FILE` | osx-sign-notarize | age key that decrypts those files | `~/.config/sops/age/m5m1-se.txt` |
| `BWSX` | android-sign-release | path to `bwsx` | newest `bin/bwsx` under the `agent-secret-controller-skills` plugin cache |
| `BWS_HANDLE` | android-sign-release | `bwsx` handle for the Secrets Manager access token | `ranode-m5m1` |
| `AGENT_SECRET_SE_IDENTITY` | android-sign-release | identity file `bwsx` uses | `~/.config/sops/age/$(hostname -s)-se.txt` |
| `ANDROID_BUILD_TOOLS`, `JAVA_HOME` | android-sign-release | apksigner 34.0.0, JDK 17 | under `~/work/sdk/` |

  Both scripts create their private temp folder in the private temporary folder of macOS (`mktemp -t`).

The release driver `res/release-ko.py` reads upstream-mono's pipelines, jobs and merge requests with `glab api`
and keeps a clone of upstream-mono (it fetches from and pushes to its `origin`, which the driver sets on every run):

| Variable | Role | Default |
|---|---|---|
| `RDK_GITLAB_HOST` | GitLab host for `glab api --hostname` | `gitlab.ranode.external.kr` |
| `RDK_UPSTREAM_MONO_GIT` | git URL of upstream-mono (needs read and branch-push access on the Mac) | `https://<RDK_GITLAB_HOST>/ranode/apps/upstream-mono.git` |
| `RDK_FORK_PROJECT` | project path of the fork's canonical repository on that GitLab (merged-change lookups) | set in `res/release-ko.py` |
| `RDK_FORK_GIT` | git URL of the canonical repository (needs read and tag-push access on the Mac) | `https://<RDK_GITLAB_HOST>/<RDK_FORK_PROJECT>.git` |
| `RDK_GUJO_PRODUCT_ID` | public Mac product binding from the internal app catalog, required for full releases from ko.38; never used by Linux-only builds | none |
| `RDK_MIRROR_WAIT_SECONDS` | how long the driver waits for the mirror to deliver the commit, and later the tag, to GitHub | `900` |

## Setup

```sh
git clone https://github.com/dalsoop/rustdesk-korean.git && cd rustdesk-korean
git remote add upstream https://github.com/rustdesk/rustdesk.git
git submodule update --init --recursive      # libs/hbb_common
```

Toolchains: the versions pinned in `.github/workflows/build-desktop-ko.yml` (`FLUTTER_VERSION`
3.24.5, `RUST_VERSION` 1.75, `MAC_RUST_VERSION` 1.81, vcpkg commit) and upstream's vcpkg
dependencies. The release builds keep the same pins: `res/release-ko-build-windows.ps1` (Windows)
and the Linux job of `ranode/apps/upstream-mono`'s CI.

The Flutter↔Rust bridge files are generated and git-ignored; without them `flutter analyze` and
every build fail. Generate them after cloning and after any change to `src/flutter_ffi.rs`:

```sh
cargo install flutter_rust_bridge_codegen --version 1.80.1 --features uuid --locked
(cd flutter && flutter pub get)
~/.cargo/bin/flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs \
  --dart-output ./flutter/lib/generated_bridge.dart --c-output ./flutter/macos/Runner/bridge_generated.h
cp ./flutter/macos/Runner/bridge_generated.h ./flutter/ios/Runner/bridge_generated.h
```

## Verify

```sh
for m in hangul_key fork_update public_flavor updater; do cargo test --lib $m; done   # any OS
cargo test --lib platform::macos                                 # on a Mac: input source + hotkey tests
cd flutter && flutter pub get && flutter analyze <changed files> && \
  flutter test test/soft_keyboard_input_utils_test.dart test/hangul_dubeolsik_test.dart \
    test/korean_toggle_key_test.dart test/tailscale_test.dart test/public_onprem_test.dart
```

CI runs the first line (`fork-rust-tests.yml`, Linux x64) and the Flutter tests
(`flutter-unit-test.yml`) on pushes and on pull requests to the default branch. These two are the
only workflows enabled on the GitHub mirror. Every other workflow is disabled in the repository's
Actions settings (`gh workflow enable <name> -R dalsoop/rustdesk-korean` undoes it): upstream's
(their files stay byte-identical to upstream) and, since 2026-12-15, `build-desktop-ko.yml`, which
stays as the reference of the toolchain pins. Nothing in a release depends on a GitHub workflow:
builds come from GitLab jobs and the release guard reads only the tags the mirror delivers.


## Build the macOS apps

```sh
python3 build.py --flutter                          # main app → flutter/build/macos/Build/Products/Release/RustDesk.app
RUSTDESK_FLAVOR=public python3 build.py --flutter   # ranode  → …/Release/RustDeskPublic.app
```

Order matters: each run writes or deletes `flutter/macos/Runner/Configs/Flavor.xcconfig`; copy the
first `.app` away before the second build overwrites the Release folder.

## Release ko.N

Releases are made on the release Mac `m5m1` (it holds `~/work/sdk` and the signing keys). Shipping
is delegated to agents (owner, 2026-11-06), and from 2026-11-22 the release runs by itself (owner,
"진행", 2026-11-22, session m5m1: "버전이 올라간 커밋이 병합되면 m5m1이 빌드부터 GitHub 등록까지
진행합니다. 서명 키는 지금처럼 m5m1 밖으로 나가지 않습니다."). macOS builds run through the build
queue (`build-pipeline submit … --host m5m1`), never on the M1 MacBooks.

Where each part is built (from 2026-11-23; the owner's choice "둘 다 옮김" in session m5m1, which moved
Windows and Linux off GitHub-hosted runners): macOS on m5m1, and every signature there; Linux (the
deb) and Android (the unsigned APK) in the GitLab CI of `ranode/apps/upstream-mono` (jobs
`rustdesk:linux-x64` and `rustdesk:android-arm64`); Windows (exe and msi, unsigned as before) on the
Windows build VM `win-build` with `res/release-ko-build-windows.ps1`. Neither CI nor the VM holds a
signing key or a publishing token; assembly, checks and the GitHub release happen on m5m1. A run's
`result.json` lists the host of each part under `build_hosts`.

### Automatic release (retired 2026-12-03)

The owner retired the machine-setup repository on 2026-12-03 (session m5m1-46), and the watch below
went with it: on 2026-12-20 m5m1 had neither its label in `launchctl list` nor its plist
(`docs/tracking/findings.md` "No automatic release trigger"). Merging a version PR is not a release:
release by hand ("By hand" below). What follows describes how the retired watch worked; the driver
steps, checks, notes and work folder still apply to a hand run.

To release ko.N, merge the PR that sets `version: 1.5.5+73NN` in `flutter/pubspec.yaml` (with the
KOREAN.md notes and, optionally, `res/release-notes/1.5.5-ko.N.md`) into `feat/sync-upstream-1.5.0`.
With the watch, nothing else was needed:

- **Trigger**: the m5m1 LaunchAgent `net.ranode.dotfiles.rustdesk-release-watch` (machine-setup
  repo, README "RustDesk fork release watch") reads the branch head every 15 minutes (anonymous
  `git ls-remote` and the raw `pubspec.yaml`). When GitHub has no published release `1.5.5-ko.N`,
  it runs `res/release-ko.py <head>` from a checkout of that head. No workflow of this public
  repository runs on m5m1 (no self-hosted runner): only code merged to the default branch is run.
- **Driver** `res/release-ko.py` does the steps of "By hand" below, each resumable (a step whose
  result is already on disk and passes its checks is skipped): the upstream-mono MR that
  moves `rustdesk/` to the commit, put in its merge queue (a blocked, held or draft MR stops the run
  with its link; it is never re-queued), and the unsigned APK of the newest `rustdesk:android-arm64`
  job on a main pipeline whose `rustdesk/` equals the commit's tree file by file, signed with
  `res/android-sign-release.sh`; the deb of the `rustdesk:linux-x64` job of such a pipeline; the
  Windows build on `win-build` (`res/release-ko-build-windows.ps1`, copied there with the
  flutter_rust_bridge output of the pipeline's `rustdesk:bridge` job and run as a scheduled task,
  so it outlives the SSH session; the exe, msi and the commit, MSI version and bridge inputs it
  reports are copied back and compared by sha256, the bridge inputs with the Linux job's copy; a
  failed build is started again on the next attempt); both macOS apps built through the build queue
  (`res/release-ko-build-macos.sh`) and signed, notarized and zipped with `res/osx-sign-notarize.sh`;
  checks of every file; `.sha256` files; notes; a draft release with the 12 files, GitHub's sha256
  of each compared with ours; then publish and Latest. Order: the run waits for the sync MR to be
  merged and the bridge job, starts the Windows build (the longest part, about 13 minutes), builds
  and signs macOS while it runs, collects the APK and the deb (a Windows build that already ended is collected,
  or fails the run, first), then waits for the Windows files.
- **Checks before Latest** (all automatic): macOS zips hold exactly `RustDesk.app` / `GUJO Rustdesk.app` with the bundle id, `1.5.5` and build `73NN`, `codesign --verify --deep
  --strict`, team `V2Z46YY386`, `spctl` "Notarized Developer ID", stapled; the APK has versionName
  `1.5.5-ko.N`, versionCode `73NN+2000`, the pinned certificate and v1–v3 signatures; the deb's
  package version is `1.5.5+koN`; LaunchServices lists no build or signing copy of either bundle id;
  the process listening on TCP 21118 (the Mac's receiving RustDesk) is the same as at the start.
  The UI check of the new ranode is **skipped** on m5m1: its installed ranode receives remote
  sessions, and a second ranode would share its IPC socket (`/tmp/RustDeskPublic-<uid>/`), ID
  and settings, while the main-app bundle would register the same ID; so the live checks happen
  after the machine-setup repo installs the release (operations of that repo).
- **Notes**: `res/release-notes/1.5.5-ko.N.md` at the release commit when present (first line
  `# <short title>`, the rest is "what changed"); otherwise the titles of the PRs merged since the
  previous release. The version numbers and the file list are always added.
- **Waiting and failures**: a run waits for the upstream-mono merge queue, each CI job and the
  Windows build at most the watch's `wait_seconds` each (machine-setup repo
  `rustdesk-release-watch.yaml`), then ends with exit 75; the next tick continues. A failed run is
  retried after an hour, a refused one (commit not on the branch, bad version line) not until the
  head changes. Start, waiting, failure and success are posted in ranode-corp `#970-에이전트-작업`,
  thread `1795280360.472489`.
- **Work folder** `~/work/rdk-release` (external drive): `repo/` (fork clone), `build/` (build
  checkout, `target/` kept between releases), `upstream-mono/`, `tools/` (the trigger's checkout),
  `1.5.5-ko.N/` (`assets/`, `logs/run-*.log`, `notes.md`, `result.json`), `last-result.json`.
- **Stop it**: `touch ~/.config/rustdesk-release-watch/off` on m5m1 (remove the file to resume).

### By hand

For a full release from ko.38, export `RDK_GUJO_PRODUCT_ID` from the verified catalog entry for
`net.ranode.rustdesk-public` first. The signing Mac needs `app-release-publisher` with its production
profile. Before signing, the driver checks the completed build's commit and tree and stamps only
`RustDeskPublic.app`. The publisher supplies the registry URL and public verification key; its profile
output must not be logged. Verify the same fields in the notarized archive. This step does not publish a
catalog release, change an installation or start another app updater.

This is how a release runs since the watch was retired (2026-12-03). Run the driver on m5m1 from any
checkout of the default branch, on the merged head of the version change (it waits up to 3 hours per wait
by default; `--wait-seconds` changes that, and it should stay longer than the Windows build, about 13
minutes). A run that ends with 75 (waiting) is run again with the same commit; it resumes where it
stopped. A run that ends with 1 is run again after its cause is fixed:

```sh
/usr/bin/python3 -I res/release-ko.py <commit>                 # full release, same as the trigger
/usr/bin/python3 -I res/release-ko.py --dry-run <commit>       # build, sign, check; no GitHub/GitLab writes
/usr/bin/python3 -I res/release-ko.py --draft-only <commit>    # stop after the tag, the draft and its checks
```

Tags and the mirror: the fork is developed in its canonical repository and GitHub is a mirror of it. The
driver creates the tag `1.5.5-ko.N` on `<commit>` in the canonical repository (a plain push of one new
ref; an existing tag is never moved), waits until the mirror has delivered the tag to GitHub on the same
commit (at most `RDK_MIRROR_WAIT_SECONDS`, default 900, then exit 1 with what to check), and only then
creates the draft with `gh release create --verify-tag`; the draft is edited and published with
`--verify-tag` too. A release call therefore never creates a tag. Before the Windows build starts it
waits the same way until the mirror has `<commit>`, because win-build clones the public mirror. Nobody
creates a tag or a release by hand on GitHub. The former `--release-tag` (a draft under a throwaway tag
name) is gone: such a tag would have to be created in the canonical repository and would be mirrored;
use `--dry-run`, or `--draft-only` on the real tag. Once the tag exists it pins ko.N to that commit: a
later run for the same ko.N on another commit is refused, so a different commit needs a new version.
`gh release edit` checks `--verify-tag` only together with `--tag`, which the driver therefore passes.

`--dry-run` also runs for a release that exists and compares its files with the published ones.
A run on another commit of a ko.N that already has a release folder moves that folder aside (kept as
`1.5.5-ko.N.<commit>-<time>`). The driver accepts
only a state the branch itself had (the result of a merged change), never a commit from inside one: up
to the first commit made in the canonical repository that is a first-parent commit (the merge commit of
a pull request); after it, the head of a merged merge request as the canonical repository records it
(merge requests are merged fast-forward there, so the first-parent line alone no longer tells).
Exit 0 done, 1 failed (see `~/work/rdk-release/1.5.5-ko.N/logs/`), 2 refused, 75 waiting.

The steps it automates:

1. Merge the PR that sets `version: 1.5.5+73NN` in `flutter/pubspec.yaml` (and the KOREAN.md notes)
   into `feat/sync-upstream-1.5.0`.
2. Build both macOS apps from that commit on the build Mac; move them to the signing Mac.
3. On the signing Mac:
   ```sh
   res/osx-sign-notarize.sh <…/RustDesk.app> RustDesk.app rustdesk-1.5.5-ko.N-macos-aarch64.zip
   res/osx-sign-notarize.sh <…/RustDeskPublic.app> "GUJO Rustdesk.app" \
       rustdesk-public-1.5.5-ko.N-macos-aarch64.zip
   ```
   Each run fails unless `spctl` reports "Notarized Developer ID", and writes `<zip>.sha256`.
   `PRINCIPAL_SECRETS_ROOT` (default `~/.environment-secret-broker/principal-secrets-mono`) and
   `SOPS_AGE_KEY_FILE` point at the SOPS repo and its age key.
4. Android: the unsigned arm64 APK comes from the GitLab mirror `ranode/apps/upstream-mono`
   (an MR moving its `rustdesk/` subtree to the release commit), then on the signing Mac:
   `res/android-sign-release.sh <unsigned.apk> rustdesk-1.5.5-ko.N-aarch64.apk` (checks the pinned
   certificate, writes `.sha256`).
5. Linux: the deb from the `rustdesk:linux-x64` job of the same upstream-mono main pipeline (its
   artifact also carries the bridge output, the same files as the `rustdesk:bridge` job's
   artifact). Windows: on `win-build`, `res/release-ko-build-windows.ps1 -Action
   start -Commit <commit>` after copying the script to `C:\build\rdk\runs\<commit>\build.ps1` and
   the bridge files to its `bridge\` (`-Action status` reports the result). Rename the files to the
   published names `rustdesk-1.5.5-ko.N-x86_64.exe`, `…-x86_64.msi`, `…-x86_64.deb` (the builds
   name them `rustdesk-1.5.5-x86_64.*`; the Windows updater needs the exact names), write a
   `.sha256` for each, then create GitHub release `1.5.5-ko.N` on that commit with the macOS zips,
   Windows/Linux files, APK, and every `.sha256`; title in Korean naming what changed. The driver
   creates it as a draft and marks it Latest after the checks above (every release is meant to reach
   the update check; to hold one back, do not run the driver on it).
6. Roll out: the owner's Macs get GUJO RustDesk through mac-home (README "Installing apps on a Mac": GUJO Cloud
   Apps on some Macs, a pinned vendor copy on the others); the office
   Linux server pins `versions.rustdesk` (`1.5.5+koN`), sha256 and URL in its infrastructure repo.

### Linux-only flavors (Crosswall)

A flavor that ships only Linux (`FLAVORS` in `res/release-ko.py`; today `crosswall`, package
`crosswall-support`) is released without the full driver's macOS, Android and Windows stages:

```sh
/usr/bin/python3 -I res/release-ko.py --linux-only crosswall --pipeline-id <ID> --deb-sha256 <HASH> --dry-run <commit>
/usr/bin/python3 -I res/release-ko.py --linux-only crosswall --pipeline-id <ID> --deb-sha256 <HASH> <commit>
```

Before the run, upstream-mono's `rustdesk/` is synced to `<commit>` and the main pipeline of that
merge has run the flavor's release job (`rustdesk:crosswall-release-linux-x64`). `<ID>` is that
pipeline and `<HASH>` the SHA-256 in the job's `deb/crosswall-support-1.5.5-ko.N-x86_64.deb.sha256`,
read when the pipeline is checked.

Why that job: every pipeline on upstream-mono's runner, merge requests included, can write the
runner's shared caches (toolchains, cargo registry and target dirs, vcpkg, the bridge and pub
caches), so a deb built from them could carry what a merge request planted. The release job and its
two feeder jobs (`rustdesk:crosswall-release-deps`, `rustdesk:crosswall-release-bridge`) run only in
push pipelines of the protected main and read none of those caches: a fresh clone, then rustup,
cargo, Flutter (its SHA-256 checked against the pinned value and Flutter's `releases_linux.json`),
pub, vcpkg at its pinned commit without binary caching, libdrmtap from its pinned source and the
bridge, all made in the pipeline. `RUSTDESK_FLAVOR`, `CROSSWALL_RD_HOST` and `CROSSWALL_RD_SHA256`
are defined once, in `.crosswall-build-inputs` of upstream-mono's `.gitlab-ci.yml` (moving the
rendezvous server is that one edit); the jobs fail unless their variables equal those lines as the
commit's file holds them (a pipeline variable can override job variables, not the file), and unless the fork tag `1.5.5-ko.N` of the build number is absent or
on the fork commit being built (one build per version: apt never replaces an installed package
with another build of the same version). The cached `rustdesk:crosswall-linux-x64` still runs in
merge request pipelines as a check; its deb is never released. The run:

- applies the same commit and version rules as a full release: `<commit>` is a state of
  `feat/sync-upstream-1.5.0` itself (a merged change), N comes from its `flutter/pubspec.yaml`;
- checks that the pipeline is a push pipeline (not web, API, trigger or schedule, whose variables
  could change the build inputs) of upstream-mono's main, that main is protected, that the pipeline
  ran on a first-parent commit of main whose `rustdesk/` equals `<commit>`'s tree, whose newest
  `rustdesk/` squash is split at `<commit>` and whose `rustdesk/libs/hbb_common` squash is split at
  `<commit>`'s `libs/hbb_common` with the same tree, and that it has exactly one successful job of
  that name;
- reads the build inputs `CROSSWALL_RD_HOST` and `CROSSWALL_RD_SHA256` (one `NAME: value` line each)
  from upstream-mono's `.gitlab-ci.yml` at that commit;
- takes the job's artifact only if it holds exactly `deb/<package>-1.5.5-ko.N-x86_64.deb` and its
  `.sha256`, that `.sha256` names `<HASH>`, the deb's SHA-256 equals `<HASH>`, its control file
  says `Package: crosswall-support`, `Version: 1.5.5+koN`, `Architecture: amd64`, and its
  `usr/share/crosswall-support/lib/librustdesk.so` (one regular file) holds both values and not the
  main app's `/usr/lib/rustdesk/libdrmtap.so.0`. Only the control file and that library are read,
  in memory; nothing is unpacked to disk and no maintainer script runs;
- writes the notes as a full release does (`notes.md` in `~/work/rdk-release/1.5.5-ko.N-crosswall/`,
  with the version and file sections of this package) and keeps them there: no GitHub release
  carries them and the tag stays a plain tag;
- creates the tag `1.5.5-ko.N` on `<commit>` in the canonical repository and waits for the mirror
  to deliver it to GitHub (`ensure_tag`, as above; an existing tag is never moved).

The public build recipe `res/crosswall/recipe` (its README) runs the steps of these release jobs
from the tag alone, so the package's owner can build it in their own CI. Its pins in
`res/crosswall/recipe/stage.sh` (toolchains, Flutter SHA-256, vcpkg commit, features, package lists)
follow the `.crosswall-release` jobs: change both in one go. Its packages differ from the release
job's in build paths, the build time (date, OpenSSL's "built on", file times) and the state of the
Ubuntu archive (a snapshot, where the job installs from the live archive), and on another host in the
order of mozjpeg's SIMD routines (recipe README "Reproducibility"); so the two are compared by
contents. Checked for ko.36: rebuilt with the job's paths, minute and archive state, the recipe gave
every file of the job's deb except `librustdesk.so`, which differed only in OpenSSL's "built on"
time and the build ID (`docs/tracking/records/261215-crosswall-build-recipe.md`).

It never signs: it runs no signing script and reads no key, and has no macOS, Android or Windows
stage. It creates no GitHub release and uploads no file, because the package is private. A flavor
that ships macOS or Android (the main app, GUJO Rustdesk) is refused with exit 2 before anything
is read, so those releases always go through the full driver and its signing stages. `--dry-run`
stops before the tag; `--draft-only` does not apply. A full release of the same ko.N later
accepts the existing tag when it is on the same commit and is refused on another commit.

## Internal builds (from ko.24)

From ko.29, do not distribute an internal build or put it into network use unless its
exact source is already publicly reachable at the corresponding release tag. An untagged
local test build is not a distributable build.

- ko.24 and later may ship as internal builds (ko.23 was released as a notarized Developer ID
  release on 2026-11-21): made on the company build Mac by the machine-setup
  repo's `ranode-build` script from a merge commit on `feat/sync-upstream-1.5.0`, installed only on
  the owner's and the company's Macs. A notarized Developer ID release is optional and later.
- Signing rule: every internal build is signed with the one stable self-signed code-signing
  identity "ranode internal signing" (created once, kept in the vault, imported into the build
  Mac's keychain by the machine-setup build role). Never ad-hoc: macOS ties Screen Recording,
  Accessibility and Input Monitoring grants to the signing identity, and an ad-hoc signature
  changes with every build. Check with `codesign -dv` before installing.
- Before the first internal build of a commit, run the Rust tests of the changed fork modules on
  the build Mac (CI runs them on Linux only; `platform::macos` and the macOS listener need a Mac).

## ranode as the receiving app (from ko.23)

Order on a Mac that still has the main app (ranode retakes a busy 21118 only when it starts). If
the main app's service is installed (`/Library/LaunchDaemons/com.carriez.RustDesk_service.plist`,
`/Library/LaunchAgents/com.carriez.RustDesk_server.plist`), its `--server` keeps 21118 after the
window quits: unload and remove both plists (admin) before starting ranode.

```sh
osascript -e 'quit app "RustDesk"'             # the main app releases 21118
rm -rf /Applications/RustDesk.app               # after the cutover is approved
open -a "/Applications/GUJO Rustdesk.app"
printf '%s\n' "$PASSWORD" | "/Applications/GUJO Rustdesk.app/Contents/MacOS/RustDeskPublic" --set-permanent-password
```

The last command runs as the logged-in user (never `sudo`), needs ranode's window or its server
agent running, prints `Done!`
and exits 0; exit 2 means ranode was not running or did not apply it. Take `$PASSWORD` from the
vault without echoing it. ranode then needs Screen Recording, Accessibility and Input Monitoring.

### Server agent (from ko.28, decision 0011; installed by the machine-setup repo)

On a Mac that receives, ranode's `--server` runs as a user-session LaunchAgent so receiving does not
end with the window. The machine setup does this as the console user (no root needed; a per-user
agent loads only for that account, so no other account of the Mac starts a receiving `--server`):

```sh
exe="/Applications/GUJO Rustdesk.app/Contents/MacOS/RustDeskPublic"
plist=~/Library/LaunchAgents/com.carriez.RustDeskPublic_server.plist
"$exe" --server-agent-plist > "$plist"             # exit 0; the command writes no plist itself
launchctl bootstrap gui/$(id -u) "$plist"
```

Quit the window before the first `bootstrap` (a running window holds the main IPC and would be
closed by the new `--server`); open it again once the `--server` listens, it then talks to it.
Before replacing the app: `launchctl bootout gui/$(id -u)/com.carriez.RustDeskPublic_server`,
quit the window, replace, print and write the plist from the new copy, `bootstrap` again. Check:
`lsof -nP -iTCP:21118 -sTCP:LISTEN` shows one `RustDeskPublic` process, the agent's. Remove: `bootout`,
then delete the plist. Never add `LoginWindow` or install upstream's daemon.

### Saved passwords of the own devices (from ko.25, decision 0010)

On each controller Mac, as the logged-in user (ranode may be running), once per target device and
again after that device's permanent password or Tailscale address changes:

```sh
printf '%s\n' "$PASSWORD" | "/Applications/GUJO Rustdesk.app/Contents/MacOS/RustDeskPublic" --save-peer-password <target Tailscale IPv4>
```

It prints `Saved for <address>.` and exits 0; 1 means refused input (no Tailscale address, password
on the command line, empty, root), 2 not saved. Take `$PASSWORD` from the vault without echoing it
(the machine setup pipes `bw-agent exec … --stdin` into it over ssh). From then on a click on that
device's on-prem card connects without the password prompt; ranode's log says only "using the saved
password for <address>". To drop an entry, remove its line from
`~/Library/Preferences/com.carriez.RustDeskPublic/RustDeskPublic_saved_peer_passwords.toml`.

### Cutover keeping the Mac's ID (from ko.24; run by the machine-setup repo)

1. Quit the main app and ranode. Remove the main app, or at least disable everything that starts
   it (its login LaunchAgent, and its service plists where installed): a main app running with the
   same ID as ranode would clash.
2. Back up ranode's `~/Library/Preferences/com.carriez.RustDeskPublic/RustDeskPublic.toml`, then
   copy the main app's `~/Library/Preferences/com.carriez.RustDesk/RustDesk.toml` over it. This
   keeps the Mac's ID, key pair and permanent password; never read or print the file's values.
   ranode's local settings (`RustDeskPublic_local.toml`) are not touched.
3. `RustDeskPublic --set-incoming-policy`, ranode quit (and its server agent booted out, where
   installed), as the user: Craft Macs
   `--extra-subnets <office subnet> --approve-mode password`; the owner's own Macs: skip.
4. Start ranode, then `--set-permanent-password` from the vault (above).
5. Verify once by ID from inside the office (Craft Macs) and by Tailscale IP.

## Install on a Mac

On our Macs (the machine-setup repo's Mac list: m5m1, m1m1, m1m2, m2a1) only GUJO
Cloud Apps installs and updates ranode: internal product 332, bundle `net.ranode.rustdesk-public`,
at `/Applications/GUJO Rustdesk.app`. Never install or replace it there by hand; a Mac without a
Cloud Apps identity gets one first. m5m1 is on Cloud Apps. m1m1, m1m2 and m2a1
still carry the machine-setup repo's ko.29 vendor pin and move by that repo's handover (its README,
"GUJO RustDesk" rows): migrate only an idle Mac, take it off the pin, release its handover hold.
The bundle path stays the same across Cloud Apps updates, so the server agent (“Server agent”
above) keeps pointing at it.

### By hand, only on a Mac that is not ours

Only for a Mac outside that list that has no Cloud Apps (the company Craft Macs). From ko.29, back
up the former public bundle outside Applications. Never start both copies. Where the user-session
server agent is installed, arrange another access path first, boot out the agent before moving the
app and regenerate it from the new executable path before loading it again (see “Server agent”
above). Renaming the bundle does not update its absolute path.

```sh
ditto -x -k rustdesk-public-1.5.5-ko.N-macos-aarch64.zip /tmp/r && \
  ditto "/tmp/r/GUJO Rustdesk.app" "/Applications/GUJO Rustdesk.app"
```

Check the sha256 first. The main app needs Accessibility, Screen Recording and Input Monitoring;
ranode needs Input Monitoring only (to send ⌘Tab and system shortcuts). Main-app incoming options:
`sudo /Applications/RustDesk.app/Contents/MacOS/RustDesk --option direct-server Y` and
`--option whitelist 100.64.0.0/10`.

## Incoming on a Windows machine

For a Windows machine that receives, on the fork's Windows build or on stock upstream RustDesk
(installed, with its service running). The fork adds nothing here: these are upstream's options,
and the ranode commands (`--set-incoming-policy`, `--set-permanent-password`) do not exist on
Windows. Run in an elevated PowerShell, with `$pw` taken from the vault without echoing it:

```powershell
$exe = "C:\Program Files\RustDesk\rustdesk.exe"
& $exe --option direct-server Y | Out-String
& $exe --option whitelist 100.64.0.0/10 | Out-String
& $exe --option approve-mode password | Out-String
& $exe --option verification-method use-permanent-password | Out-String
& $exe --password $pw | Out-String                 # prints Done!
```

- Pipe each call as above to see its output. `--option <key>` without a value prints the stored
  value; `direct-access-port` stays empty for the default 21118.
- Windows takes the permanent password only as a command-line value (no stdin form as on ranode):
  keep it out of scripts, logs and shell history, and delete any temporary file that held it.
- Check: `Get-NetTCPConnection -State Listen -LocalPort 21118` shows the RustDesk `--server`
  process, and `Test-NetConnection <Tailscale IPv4> -Port 21118` succeeds.
- With this whitelist the machine refuses every source outside the tailnet, also by RustDesk ID
  and from its own LAN; peers connect by its Tailscale IPv4.
- The machine's RustDesk ID and permanent password go into the vault item of that device.
- Done this way on `desktop-pquu70m` (stock upstream 1.5.3, ID server left on RustDesk's public
  server) on 2026-12-03: options read back as set and 21118 listened; a connection from another
  device was not tried.
