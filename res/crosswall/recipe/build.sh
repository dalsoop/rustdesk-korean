#!/usr/bin/env bash
# Crosswall Support: build crosswall-support-1.5.5-ko.N-x86_64.deb from a clean checkout of the fork's
# tag 1.5.5-ko.N, in containers on an x86_64 Docker (or Podman) host (README.md in this directory).
#
#   res/crosswall/recipe/build.sh --inputs <file> [--out <dir>] [--untagged]
#
#   --inputs    the build inputs (CROSSWALL_RD_HOST, CROSSWALL_RD_SHA256, optional
#               CROSSWALL_DEB_MAINTAINER); required, nothing builds without it
#   --out       a new or empty directory for the results (default ./crosswall-support-build)
#   --untagged  build a commit that is not the tag of its version (a test build, not a release)
#
# CONTAINER_ENGINE=podman uses Podman instead of Docker; the host needs nothing else. The checkout must
# be a clone (a git worktree's metadata lives outside it and is not mounted).
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
engine=${CONTAINER_ENGINE:-docker}

fail() { echo "error: $*" >&2; exit 1; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; }
sha256() { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; }

inputs='' out=''
while [ $# -gt 0 ]; do
  case "$1" in
    --inputs) [ $# -ge 2 ] || fail "--inputs needs a file"; inputs=$2; shift 2 ;;
    --out) [ $# -ge 2 ] || fail "--out needs a directory"; out=$2; shift 2 ;;
    --untagged) export CW_ALLOW_UNTAGGED=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; fail "unknown argument $1" ;;
  esac
done
[ -n "$inputs" ] || { usage >&2; fail "--inputs <file> is required"; }
bash "$here/stage.sh" check-inputs "$inputs"

command -v "$engine" >/dev/null || fail "$engine not found (CONTAINER_ENGINE)"
arch=$("$engine" info --format '{{.Architecture}}' 2>/dev/null || "$engine" info --format '{{.Host.Arch}}' 2>/dev/null || true)
case "$arch" in
  x86_64 | amd64) ;;
  *) echo "warning: $engine runs on '$arch', not x86_64; the linux/amd64 containers are emulated and very slow" >&2 ;;
esac

out=${out:-$PWD/crosswall-support-build}
if [ -e "$out" ] && [ -n "$(ls -A "$out")" ]; then fail "$out is not empty; give a new --out directory"; fi
mkdir -p "$out"
out=$(cd "$out" && pwd)

checkout=$(cd "$here/../../.." && pwd)
cp "$inputs" "$out/inputs"

id=$(cat "$here/Dockerfile" "$here/stage.sh" | sha256 | cut -c1-12)
images=''
for stage in deps bridge package; do
  image="crosswall-support-recipe-$stage:$id"
  "$engine" build --platform linux/amd64 --target "$stage" -t "$image" "$here"
  images="$images$stage image: $image $("$engine" image inspect --format '{{.Id}}' "$image")"$'\n'
done

# Each step in a fresh container, as root; the output stays the caller's.
run() {
  local stage=$1
  shift
  # shellcheck disable=SC2016
  "$engine" run --rm --platform linux/amd64 --security-opt label=disable -v "$out:/cw-out" \
    -e CW_ALLOW_UNTAGGED="${CW_ALLOW_UNTAGGED:-}" "$@" "crosswall-support-recipe-$stage:$id" bash -c '
      owner=$(stat -c %u:%g /cw-out)
      status=0
      bash /opt/crosswall-recipe/stage.sh "$@" || status=$?
      # Rootful engines: back to the owner of the output directory. Rootless ones map root to the caller.
      [ "$owner" = 0:0 ] || chown -R "$owner" /cw-out || status=1
      exit "$status"' stage "${STAGE_ARGS[@]}"
}
echo "== export"
STAGE_ARGS=(export /cw-src /cw-out)
run package -v "$checkout:/cw-src:ro"
for stage in deps bridge package; do
  echo "== $stage"
  STAGE_ARGS=("$stage" /cw-out /cw-out/inputs)
  run "$stage"
done

printf '%s' "$images" >> "$out/deb/build-info.txt"
deb=$(ls "$out"/deb/crosswall-support-*-x86_64.deb)
echo "built $deb"
cat "$deb.sha256"
