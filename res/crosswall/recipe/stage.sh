#!/usr/bin/env bash
# Crosswall Support build recipe: the steps of one build stage (README.md in this directory).
#
#   stage.sh check-inputs <inputs-file>
#   stage.sh export <checkout> <out-dir>              source.tar + source.env of a clean checkout
#   stage.sh apt <deps|bridge|package>                the stage's Ubuntu packages, from the pinned snapshot
#   stage.sh <deps|bridge|package> <out-dir> <inputs-file>
#   stage.sh ci <deps|bridge|package> <checkout> <out-dir> <inputs-file>    apt + export + stage
#
# The stages are those of the private CI jobs this recipe replaces (rustdesk:crosswall-release-deps,
# -bridge and -linux-x64): deps (vcpkg and libdrmtap, Ubuntu 22.04), bridge (flutter_rust_bridge output,
# Ubuntu 24.04), package (cargo, Flutter and the deb, Ubuntu 18.04). Each runs as root in a fresh
# container of its own image (Dockerfile) and builds under /build, which this script owns.
set -euo pipefail

# Pins. The toolchain values are the ones the private CI builds the released package with.
UBUNTU_SNAPSHOT=20261214T120000Z
RUST_VERSION=1.75
RUSTUP_VERSION=1.29.3
RUSTUP_SHA256=b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55
FLUTTER_VERSION=3.24.5
FLUTTER_SHA256=a7c82f551a9eae018e078f6bb186171e5a77920d35a3d75a61d9a593d0a9e4ae
BRIDGE_FLUTTER_VERSION=3.22.3
BRIDGE_FLUTTER_SHA256=9c5f70ba118b9163552144901a2efd91d40b22a68a04e67271d6a5ad936e8368
FLUTTER_RUST_BRIDGE_VERSION=1.80.1
CARGO_EXPAND_VERSION=1.0.95
VCPKG_COMMIT_ID=9e593bb18ea69cc5095e012465dcd675a822ed0d
FEATURES=hwcodec,flutter,unix-file-copy-paste,drm,drm-wake
PUBLIC_REPO=https://github.com/dalsoop/rustdesk-korean.git

# Fixed paths: build paths end up in the binaries (panic locations, plugin RUNPATHs, Dart source
# URIs), so a rebuild that is to be byte-identical uses the same ones. CW_SRC_DIR and CW_WORK_DIR
# change them only to rebuild a package that was made under other paths.
SRC=${CW_SRC_DIR:-/build/src}
W=${CW_WORK_DIR:-/build/work}

fail() { echo "error: $*" >&2; exit 1; }

# The stage's Ubuntu packages: the package lists of the CI jobs, from the snapshot of the Ubuntu
# archive at UBUNTU_SNAPSHOT. The base images carry no CA certificates: ca-certificates alone comes
# over HTTPS without peer verification (apt still checks it against the archive's signing key in the
# image), then the indexes are fetched again and everything else installed over verified HTTPS.
apt_stage() {
  local stage=$1 codename
  # shellcheck disable=SC1091
  codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
  case "$stage:$codename" in
    deps:jammy | bridge:noble | package:bionic) ;;
    *) fail "stage $stage does not run on Ubuntu $codename (Dockerfile pins its image)" ;;
  esac
  local base="https://snapshot.ubuntu.com/ubuntu/$UBUNTU_SNAPSHOT" suite
  rm -f /etc/apt/sources.list.d/ubuntu.sources
  : > /etc/apt/sources.list
  for suite in "$codename" "$codename-updates" "$codename-backports" "$codename-security"; do
    echo "deb $base $suite main restricted universe multiverse" >> /etc/apt/sources.list
  done
  export DEBIAN_FRONTEND=noninteractive
  apt-get -o Acquire::https::Verify-Peer=false update -qq
  apt-get -o Acquire::https::Verify-Peer=false install -y -qq --no-install-recommends ca-certificates >/dev/null
  rm -rf /var/lib/apt/lists/*
  apt-get update -qq
  case "$stage" in
    deps)
      apt-get install -y -qq --no-install-recommends \
        ca-certificates curl git unzip zip tar xz-utils file python3 pkg-config build-essential cmake ninja-build \
        nasm autoconf automake libtool linux-libc-dev libva-dev libdrm-dev clang llvm \
        libx11-dev libxext-dev libxfixes-dev libxcb1-dev libxcb-shm0-dev libxcb-xfixes0-dev libxcb-shape0-dev \
        libxv-dev libegl-dev libgles-dev libgl-dev libwayland-dev meson >/dev/null
      ;;
    bridge)
      apt-get install -y -qq --no-install-recommends \
        ca-certificates curl git unzip xz-utils python3 build-essential clang cmake ninja-build nasm pkg-config \
        llvm-dev libclang-dev libssl-dev libgtk-3-dev >/dev/null
      ;;
    package)
      apt-get install -y -qq --no-install-recommends \
        ca-certificates curl git unzip xz-utils zip file python3 util-linux \
        build-essential clang cmake gcc g++ libayatana-appindicator3-dev libasound2-dev libclang-10-dev \
        libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev libgtk-3-dev libpulse-dev libva-dev \
        libxcb-randr0-dev libxcb-shape0-dev libxcb-xfixes0-dev libxdo-dev libxfixes-dev llvm-10-dev nasm \
        ninja-build pkg-config libssl-dev >/dev/null
      # libopus comes from vcpkg.
      apt-get remove -y -qq libopus-dev >/dev/null 2>&1 || true
      ;;
  esac
  rm -rf /var/lib/apt/lists/*
  echo "apt ($stage, Ubuntu $codename): snapshot $UBUNTU_SNAPSHOT"
}

# The caller's build inputs: KEY=value lines; blank lines and lines starting with # are ignored.
# CROSSWALL_RD_HOST and CROSSWALL_RD_SHA256 are required, CROSSWALL_DEB_MAINTAINER is optional.
# Nothing else is accepted, and nothing builds without the file.
read_inputs() {
  local file=$1 line key value n=0
  [ -n "$file" ] || fail "no build inputs file given"
  [ -f "$file" ] && [ -r "$file" ] || fail "build inputs file $file is not a readable file"
  unset CROSSWALL_RD_HOST CROSSWALL_RD_SHA256 CROSSWALL_DEB_MAINTAINER
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    line=${line%$'\r'}
    case "$line" in '' | '#'*) continue ;; esac
    [[ "$line" =~ ^([A-Z0-9_]+)=(.*)$ ]] || fail "$file:$n: expected KEY=value"
    key=${BASH_REMATCH[1]} value=${BASH_REMATCH[2]}
    case "$key" in
      CROSSWALL_RD_HOST | CROSSWALL_RD_SHA256 | CROSSWALL_DEB_MAINTAINER) ;;
      *) fail "$file:$n: unknown key $key" ;;
    esac
    [ -z "${!key+set}" ] || fail "$file:$n: $key is given twice"
    printf -v "$key" '%s' "$value"
  done < "$file"
  # Within the rule of build.rs, which refuses anything else.
  local label='[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?'
  [[ "${CROSSWALL_RD_HOST:-}" =~ ^$label(\.$label)+$ ]] ||
    fail "CROSSWALL_RD_HOST must be a host name such as rd.example.org"
  # Lowercase: the client compares it with a lowercase hex digest of the provisioned key.
  [[ "${CROSSWALL_RD_SHA256:-}" =~ ^[0-9a-f]{64}$ ]] ||
    fail "CROSSWALL_RD_SHA256 must be the SHA-256 of the server's public key, 64 lowercase hex digits"
  local maintainer='^[^<>{}[:cntrl:][:space:]]([^<>{}[:cntrl:]]*[^<>{}[:cntrl:][:space:]])? <[^<>{}[:cntrl:][:space:]]+@[^<>{}[:cntrl:][:space:]]+>$'
  if [ -n "${CROSSWALL_DEB_MAINTAINER+set}" ]; then
    [[ "$CROSSWALL_DEB_MAINTAINER" =~ $maintainer ]] ||
      fail "CROSSWALL_DEB_MAINTAINER must look like: Name <address> (no braces or control characters)"
  fi
  export RUSTDESK_FLAVOR=crosswall CROSSWALL_RD_HOST CROSSWALL_RD_SHA256
}

# The ko release number N of the checkout's flutter/pubspec.yaml (version 1.5.5+73NN).
ko_number() {
  local build
  build=$(sed -n 's/^version:[[:space:]]*1\.5\.5+\([0-9]*\)[[:space:]]*$/\1/p' "$1/flutter/pubspec.yaml")
  [ -n "$build" ] && [ "$build" -ge 7301 ] && [ "$build" -le 7399 ] ||
    fail "no 1.5.5+73NN version line in $1/flutter/pubspec.yaml"
  echo $((build - 7300))
}

# The tracked files of a clean checkout (with its submodule) as one tar, the same bytes for the same
# commit on any machine: owned by root, modes 644 or 755 whatever the checkout's umask (CI checkouts
# can be world-writable) and the commit time as mtime. A release build takes only the commit of the fork's
# public tag 1.5.5-ko.N of its own version (one build per version); CW_ALLOW_UNTAGGED=1 builds
# another commit, which is not a release.
export_source() {
  local checkout=$1 out=$2 commit epoch n tag tagged=yes
  command -v git >/dev/null || fail "export needs git"
  tar --version 2>/dev/null | grep -q 'GNU tar' || fail "export needs GNU tar"
  # In the stage container (build.sh and CI run every step there): a checkout may belong to another uid.
  git config --global --add safe.directory '*'
  checkout=$(cd "$checkout" && git rev-parse --show-toplevel) || fail "$1 is not a git checkout"
  [ -f "$checkout/res/crosswall/recipe/stage.sh" ] || fail "$checkout is not a checkout of the fork"
  [ -z "$(git -C "$checkout" status --porcelain --untracked-files=no --ignore-submodules=none)" ] ||
    fail "$checkout has local changes; build only a clean checkout"
  local submodules
  submodules=$(git -C "$checkout" submodule status --recursive) || fail "cannot read the submodules of $checkout"
  if printf '%s\n' "$submodules" | grep -q '^[^ ]'; then
    fail "a submodule of $checkout is missing or not at its recorded commit (git submodule update --init --recursive)"
  fi
  commit=$(git -C "$checkout" rev-parse HEAD)
  epoch=$(git -C "$checkout" log -1 --format=%ct HEAD)
  n=$(ko_number "$checkout")
  tag="1.5.5-ko.$n"
  # The public tag, which the package names as its Corresponding Source.
  local refs tagged_commit
  refs=$(git ls-remote --tags "$PUBLIC_REPO" "refs/tags/$tag" "refs/tags/$tag^{}") ||
    fail "cannot read the tags of $PUBLIC_REPO"
  tagged_commit=$(printf '%s\n' "$refs" | awk -v t="refs/tags/$tag" '$2 == t "^{}" { p = $1 } $2 == t { d = $1 }
    END { print (p != "" ? p : d) }')
  if [ "$tagged_commit" != "$commit" ]; then
    [ "${CW_ALLOW_UNTAGGED:-}" = 1 ] ||
      fail "$commit is not the commit of the public tag $tag (${tagged_commit:-absent}; flutter/pubspec.yaml says ko.$n); check out that tag, or set CW_ALLOW_UNTAGGED=1 for a build that is not a release"
    tagged=no
    echo "warning: $commit is not tagged $tag; this build is not a release" >&2
  fi
  mkdir -p "$out"
  [ ! -e "$out/source.tar" ] || fail "$out/source.tar exists; use a new output directory"
  (cd "$checkout" && git ls-files -z --recurse-submodules) |
    tar --null --no-recursion --format=gnu --owner=0 --group=0 --numeric-owner --mode=a+rX,u+w,go-w \
      --mtime="@$epoch" -C "$checkout" -cf "$out/source.tar" -T -
  printf 'CW_COMMIT=%s\nCW_SOURCE_DATE_EPOCH=%s\nCW_TAG=%s\nCW_TAGGED=%s\n' \
    "$commit" "$epoch" "$tag" "$tagged" > "$out/source.env"
  echo "source: $commit ($tag, tagged: $tagged), $(sha256sum "$out/source.tar" | cut -d' ' -f1)  source.tar"
}

# A fresh /build with the exported source, the inputs and a clean environment.
prepare() {
  local out=$1 inputs=$2
  read_inputs "$inputs"
  [ -f "$out/source.tar" ] && [ -f "$out/source.env" ] || fail "no source.tar and source.env in $out (stage.sh export)"
  local dir
  for dir in "$SRC" "$W"; do
    [[ "$dir" =~ ^(/[A-Za-z0-9._-]+)+$ ]] || fail "build path $dir is not a plain absolute path"
    [ ! -e "$dir" ] || fail "$dir exists; every stage starts in a fresh container"
  done
  # What would redirect a download, a cache or the libdrmtap pin, should the environment set it.
  unset X_VCPKG_ASSET_SOURCES VCPKG_BINARY_SOURCES VCPKG_DEFAULT_BINARY_CACHE VCPKG_DOWNLOADS \
    VCPKG_INSTALLED_ROOT VCPKG_ROOT DRMTAP_REPO DRMTAP_SHA DRMTAP_PREBUILT_DIR DRMTAP_ALLOW_UNPINNED \
    RUSTUP_HOME CARGO_HOME CARGO_TARGET_DIR RUSTUP_DIST_SERVER RUSTUP_UPDATE_ROOT RUSTFLAGS \
    CARGO_ENCODED_RUSTFLAGS RUSTC_WRAPPER CARGO_BUILD_JOBS PUB_CACHE PUB_HOSTED_URL FLUTTER_ROOT \
    FLUTTER_STORAGE_BASE_URL VCPKG_OVERLAY_PORTS VCPKG_OVERLAY_TRIPLETS CC CXX CFLAGS CXXFLAGS CPPFLAGS \
    LDFLAGS RUSTC RUSTC_WORKSPACE_WRAPPER CARGO_BUILD_RUSTFLAGS CARGO_INCREMENTAL TZ LANG LANGUAGE LC_ALL
  CW_COMMIT='' CW_SOURCE_DATE_EPOCH='' CW_TAG='' CW_TAGGED=''
  # shellcheck disable=SC1091
  . "$out/source.env"
  [[ "$CW_COMMIT" =~ ^[0-9a-f]{40}$ ]] && [[ "$CW_SOURCE_DATE_EPOCH" =~ ^[0-9]+$ ]] || fail "bad $out/source.env"
  # The commit time stands for the build time: file times in the deb and the binary's build date.
  export SOURCE_DATE_EPOCH=$CW_SOURCE_DATE_EPOCH
  mkdir -p "$SRC" "$W"
  tar -C "$SRC" -xf "$out/source.tar"
  [ "$CW_TAG" = "1.5.5-ko.$(ko_number "$SRC")" ] || fail "source.env does not match source.tar"
  git config --global --add safe.directory '*'
  umask 022
}

# Rust RUST_VERSION from the pinned rustup-init, in W.
install_rust() {
  export RUSTUP_HOME="$W/rustup" CARGO_HOME="$W/cargo"
  export PATH="$CARGO_HOME/bin:$PATH"
  curl --proto '=https' --tlsv1.2 -fsSL -o "$W/rustup-init" \
    "https://static.rust-lang.org/rustup/archive/$RUSTUP_VERSION/x86_64-unknown-linux-gnu/rustup-init"
  echo "$RUSTUP_SHA256  $W/rustup-init" | sha256sum -c - >/dev/null || fail "rustup-init $RUSTUP_VERSION is not $RUSTUP_SHA256"
  chmod +x "$W/rustup-init"
  "$W/rustup-init" -y --no-modify-path --default-toolchain "$RUST_VERSION" --profile minimal --component rustfmt >/dev/null
  rm "$W/rustup-init"
  rustc --version
}

# Flutter VERSION (stable, Linux) into DEST when its archive has SHA256 and releases_linux.json lists that.
install_flutter() {
  local version=$1 pin=$2 dest=$3 base=https://storage.googleapis.com/flutter_infra_release/releases listed
  local archive="stable/linux/flutter_linux_$version-stable.tar.xz"
  curl -fsSL -o "$dest.json" "$base/releases_linux.json"
  listed=$(python3 -c 'import json, sys
hits = [r.get("sha256") for r in json.load(open(sys.argv[1]))["releases"] if r.get("archive") == sys.argv[2]]
sys.exit("%s listed %d times" % (sys.argv[2], len(hits))) if len(hits) != 1 else print(hits[0])' \
    "$dest.json" "$archive")
  [ "$listed" = "$pin" ] || fail "Flutter $version: releases_linux.json lists $listed, the recipe pins $pin"
  curl -fsSL -o "$dest.tar.xz" "$base/$archive"
  echo "$pin  $dest.tar.xz" | sha256sum -c - >/dev/null || fail "Flutter $version: the archive is not $pin"
  mkdir -p "$dest"
  tar -xJf "$dest.tar.xz" -C "$dest" --strip-components=1
  rm "$dest.tar.xz" "$dest.json"
  echo "flutter $version: SHA-256 $pin, as pinned and in releases_linux.json"
}

# vcpkg (x64-linux, release objects only) and libdrmtap, as rustdesk:crosswall-release-deps.
stage_deps() {
  local out=$1/deps
  mkdir -p "$out/drmtap"
  # build.py fetches the pinned commit by its SHA and checks it before it builds.
  (cd "$SRC" && python3 - "$out/drmtap" <<'PY'
import shutil, sys, build
path = build.build_libdrmtap_so()
print('built', build.LIBDRMTAP_SHA_PINNED, path)
shutil.copy2(path, sys.argv[1])
PY
  )
  export VCPKG_ROOT="$W/vcpkg" VCPKG_BINARY_SOURCES=clear
  git clone -q https://github.com/microsoft/vcpkg.git "$VCPKG_ROOT"
  git -C "$VCPKG_ROOT" checkout -q "$VCPKG_COMMIT_ID"
  [ "$(git -C "$VCPKG_ROOT" rev-parse HEAD)" = "$VCPKG_COMMIT_ID" ] || fail "vcpkg is not at $VCPKG_COMMIT_ID"
  "$VCPKG_ROOT/bootstrap-vcpkg.sh" -disableMetrics >/dev/null
  # x64-linux with release objects only: cargo links nothing else.
  mkdir "$W/triplets"
  { cat "$VCPKG_ROOT/triplets/x64-linux.cmake"; echo 'set(VCPKG_BUILD_TYPE release)'; } > "$W/triplets/x64-linux.cmake"
  (cd "$SRC" && "$VCPKG_ROOT/vcpkg" install --triplet x64-linux --overlay-triplets="$W/triplets" \
    --x-install-root="$VCPKG_ROOT/installed" --binarysource=clear)
  tar -C "$VCPKG_ROOT/installed" -cf - x64-linux | xz -T8 -6 > "$out/vcpkg-x64-linux.tar.xz"
  (cd "$out" && sha256sum vcpkg-x64-linux.tar.xz drmtap/* | tee deps.sha256)
}

# The flutter_rust_bridge output, as rustdesk:crosswall-release-bridge.
stage_bridge() {
  local out=$1/bridge
  install_rust
  cargo install cargo-expand --version "$CARGO_EXPAND_VERSION" --locked
  cargo install flutter_rust_bridge_codegen --version "$FLUTTER_RUST_BRIDGE_VERSION" --features uuid --locked
  install_flutter "$BRIDGE_FLUTTER_VERSION" "$BRIDGE_FLUTTER_SHA256" "$W/flutter"
  export PUB_CACHE="$W/pub-cache" PATH="$W/flutter/bin:$PATH"
  cd "$SRC"
  sed -i -e 's/extended_text: 14.0.0/extended_text: 13.0.0/g' flutter/pubspec.yaml
  git apply .github/patches/flutter_3.22_bridge_pubspec.lock.diff
  (cd flutter && flutter pub get --enforce-lockfile >/dev/null)
  flutter_rust_bridge_codegen \
    --rust-input ./src/flutter_ffi.rs \
    --dart-output ./flutter/lib/generated_bridge.dart \
    --c-output ./flutter/macos/Runner/bridge_generated.h
  mkdir -p "$out"
  cp src/bridge_generated.rs src/bridge_generated.io.rs flutter/lib/generated_bridge.dart \
    flutter/lib/generated_bridge.freezed.dart flutter/macos/Runner/bridge_generated.h "$out/"
  (cd "$out" && sha256sum bridge_generated.rs bridge_generated.io.rs generated_bridge.dart \
    generated_bridge.freezed.dart bridge_generated.h | tee bridge.sha256)
}

# The deb, as rustdesk:crosswall-release-linux-x64, with its checks.
stage_package() {
  local out=$1 tag name f root app tap target lib floor
  [ -f "$out/deps/deps.sha256" ] && [ -f "$out/bridge/bridge.sha256" ] || fail "run the deps and bridge stages first"
  [ ! -e "$out/deb" ] || fail "$out/deb exists; use a new output directory"
  install_rust
  install_flutter "$FLUTTER_VERSION" "$FLUTTER_SHA256" "$W/flutter"
  git -C "$W/flutter" apply "$SRC/.github/patches/flutter_3.24.4_dropdown_menu_enableFilter.diff"
  export PUB_CACHE="$W/pub-cache" PATH="$W/flutter/bin:$PATH"
  (cd "$out/deps" && sha256sum -c deps.sha256)
  (cd "$out/bridge" && sha256sum -c bridge.sha256)
  export VCPKG_ROOT="$W/vcpkg"
  mkdir -p "$VCPKG_ROOT/installed"
  tar -C "$VCPKG_ROOT/installed" -xJf "$out/deps/vcpkg-x64-linux.tar.xz"
  cd "$SRC"
  cp "$out/bridge/bridge_generated.rs" "$out/bridge/bridge_generated.io.rs" src/
  cp "$out/bridge/generated_bridge.dart" "$out/bridge/generated_bridge.freezed.dart" flutter/lib/
  cp "$out/bridge/bridge_generated.h" flutter/macos/Runner/
  sed -i 's/\["cdylib", "staticlib", "rlib"\]/["cdylib"]/g' Cargo.toml
  if [ -n "${CROSSWALL_DEB_MAINTAINER+set}" ]; then
    python3 - res/crosswall/control.in "$CROSSWALL_DEB_MAINTAINER" <<'PY'
import re, sys
path, maintainer = sys.argv[1], sys.argv[2]
text = open(path, encoding='utf-8').read()
# control.in is a str.format template.
escaped = maintainer.replace('{', '{{').replace('}', '}}')
text, n = re.subn(r'^Maintainer: .*$', lambda _: 'Maintainer: ' + escaped, text, flags=re.M)
sys.exit('expected one Maintainer line in %s' % path) if n != 1 else open(path, 'w', encoding='utf-8').write(text)
PY
  fi
  export CARGO_TARGET_DIR="$W/target"
  cargo build --locked --lib --features "$FEATURES" --release
  ln -sfn "$CARGO_TARGET_DIR" target
  chmod -R go-w res
  export CARGO_INCREMENTAL=0 DEB_ARCH=amd64
  # The pinned libdrmtap checkout holding the object built from it in the deps stage; build.py's
  # pin gate stays on.
  local repo pin src
  read -r repo pin < <(python3 -c 'import build; print(build.LIBDRMTAP_REPO_PINNED, build.LIBDRMTAP_SHA_PINNED)')
  src="$SRC/third_party/libdrmtap"
  git init -q "$src"
  git -C "$src" fetch --depth=1 "$repo" "$pin"
  git -C "$src" checkout -q --detach FETCH_HEAD
  export DRMTAP_PREBUILT_DIR="$src/build-pkg"
  mkdir "$DRMTAP_PREBUILT_DIR"
  cp "$out"/deps/drmtap/libdrmtap.so.0.* "$DRMTAP_PREBUILT_DIR/"
  python3 ./build.py --flutter --skip-cargo --hwcodec --unix-file-copy-paste
  tag=$(python3 -c 'import build; print("%s-ko.%d" % (build.get_version(), build.get_ko_release()))')
  [ "$tag" = "$CW_TAG" ] || fail "built $tag, expected $CW_TAG"
  name="crosswall-support-$tag-x86_64.deb"
  mkdir -p "$out/deb"
  mv "crosswall-support-$tag.deb" "$out/deb/$name"
  [ -z "$(ls rustdesk*.deb 2>/dev/null)" ]
  f="$out/deb/$name"
  [ "$(dpkg-deb -f "$f" Package)" = crosswall-support ] || fail "not package crosswall-support"
  [ "$(dpkg-deb -f "$f" Version)" = "${tag/-ko./+ko}" ] || fail "not version ${tag/-ko./+ko}"
  [ "$(dpkg-deb -f "$f" Architecture)" = amd64 ] || fail "not amd64"
  root=$(mktemp -d)
  dpkg-deb -x "$f" "$root"
  app="$root/usr/share/crosswall-support"
  test "$(readlink "$root/usr/bin/crosswall-support")" = ../share/crosswall-support/crosswall-support
  test -x "$app/crosswall-support"
  test -f "$root/usr/lib/systemd/system/crosswall-support.service"
  test -f "$root/usr/share/applications/crosswall-support.desktop"
  test -d "$root/etc/crosswall-support"
  test -z "$(ls -A "$root/etc/crosswall-support")"
  for gone in usr/share/rustdesk usr/lib/rustdesk usr/bin/rustdesk; do test ! -e "$root/$gone"; done
  test -z "$(find "$root" -perm -o+w ! -type l)"
  tap="$root/usr/lib/crosswall-support/libdrmtap.so.0"
  target=$(readlink "$tap")
  [[ "$target" =~ ^libdrmtap\.so\.0\.[0-9]+\.[0-9]+$ ]]
  cmp "$tap" "$out/deps/drmtap/$target"
  lib="$app/lib/librustdesk.so"
  grep -aFq /usr/lib/crosswall-support/libdrmtap.so.0 "$lib"
  if grep -aFq /usr/lib/rustdesk/libdrmtap.so.0 "$lib"; then fail "GUJO dlopen path in $lib"; fi
  grep -aFq enable-drm-display-wake "$lib"
  grep -aFq -- "$CROSSWALL_RD_HOST" "$lib" || fail "$lib lacks CROSSWALL_RD_HOST"
  grep -aFq -- "$CROSSWALL_RD_SHA256" "$lib" || fail "$lib lacks CROSSWALL_RD_SHA256"
  grep -aFq org.crosswall.Support "$app/crosswall-support"
  echo "crosswall paths, identity, rendezvous host and key pin, DRM and wake markers present; libdrmtap.so.0 -> $target"
  find "$root" -type f -print0 | while IFS= read -r -d '' file; do
    if [[ $(file -b "$file") == ELF* ]]; then
      readelf -W --version-info "$file" >> "$root.versions"
    fi
  done
  floor=$(grep -oE 'GLIBC_[0-9]+(\.[0-9]+)+' "$root.versions" | sort -Vu | tail -1)
  echo "glibc floor of all bundled ELF files: $floor"
  dpkg --compare-versions "${floor#GLIBC_}" le 2.39
  rm -rf "$root" "$root.versions"
  (cd "$out/deb" && sha256sum "$name" > "$name.sha256")
  {
    echo "package: $name"
    echo "sha256: $(cut -d' ' -f1 "$f.sha256")"
    echo "commit: $CW_COMMIT ($CW_TAG, tagged: $CW_TAGGED)"
    echo "source.tar sha256: $(sha256sum "$out/source.tar" | cut -d' ' -f1)"
    echo "SOURCE_DATE_EPOCH: $SOURCE_DATE_EPOCH"
    echo "CROSSWALL_RD_HOST: $CROSSWALL_RD_HOST"
    echo "CROSSWALL_RD_SHA256: $CROSSWALL_RD_SHA256"
    echo "Maintainer: $(dpkg-deb -f "$f" Maintainer)"
    echo "Ubuntu snapshot: $UBUNTU_SNAPSHOT"
    echo "Rust $RUST_VERSION (rustup $RUSTUP_VERSION), Flutter $FLUTTER_VERSION, bridge Flutter $BRIDGE_FLUTTER_VERSION, flutter_rust_bridge $FLUTTER_RUST_BRIDGE_VERSION, cargo-expand $CARGO_EXPAND_VERSION, vcpkg $VCPKG_COMMIT_ID"
  } > "$out/deb/build-info.txt"
  cat "$out/deb/$name.sha256"
}

run_stage() {
  local stage=$1 out=$2 inputs=$3
  out=$(cd "$out" && pwd) || fail "no output directory $2"
  inputs=$(cd "$(dirname "$inputs")" && pwd)/$(basename "$inputs")
  prepare "$out" "$inputs"
  case "$stage" in
    deps) stage_deps "$out" ;;
    bridge) stage_bridge "$out" ;;
    package) stage_package "$out" ;;
  esac
}

case "${1:-}" in
  check-inputs)
    [ $# -eq 2 ] || fail "usage: stage.sh check-inputs <inputs-file>"
    read_inputs "$2"
    echo "build inputs: CROSSWALL_RD_HOST=$CROSSWALL_RD_HOST CROSSWALL_RD_SHA256=$CROSSWALL_RD_SHA256${CROSSWALL_DEB_MAINTAINER+ CROSSWALL_DEB_MAINTAINER=$CROSSWALL_DEB_MAINTAINER}"
    ;;
  export)
    [ $# -eq 3 ] || fail "usage: stage.sh export <checkout> <out-dir>"
    export_source "$2" "$3"
    ;;
  apt)
    [ $# -eq 2 ] || fail "usage: stage.sh apt <deps|bridge|package>"
    apt_stage "$2"
    ;;
  deps | bridge | package)
    [ $# -eq 3 ] || fail "usage: stage.sh $1 <out-dir> <inputs-file>"
    run_stage "$1" "$2" "$3"
    ;;
  ci)
    [ $# -eq 5 ] || fail "usage: stage.sh ci <deps|bridge|package> <checkout> <out-dir> <inputs-file>"
    case "$2" in deps | bridge | package) ;; *) fail "unknown stage $2" ;; esac
    # Check the inputs before the long steps; prepare reads them again.
    read_inputs "$5"
    apt_stage "$2"
    mkdir -p "$4"
    [ -e "$4/source.tar" ] || export_source "$3" "$4"
    run_stage "$2" "$4" "$5"
    ;;
  *)
    sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//' >&2
    exit 2
    ;;
esac
