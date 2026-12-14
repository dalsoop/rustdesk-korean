This file is written in English only.

# Crosswall Support build recipe

Builds `crosswall-support-1.5.5-ko.N-x86_64.deb` (the `crosswall` flavor, docs/crosswall-support.md)
from the public tag `1.5.5-ko.N` of https://github.com/dalsoop/rustdesk-korean alone: no private
repository, registry, cache or secret. It runs the steps of the fork owner's private CI release jobs
with public, pinned sources, in containers, and prints the SHA-256 of the package.

The builder owns the build inputs (rendezvous host and key pin), the package's distribution (APT
repository and its signature) and the key provisioned on the devices. This recipe signs nothing.
The package is AGPL-3.0; it names the tag as its Corresponding Source
(`/usr/share/doc/crosswall-support/SOURCE`), so build and ship only a tagged commit.

| File | Role |
|---|---|
| `build.sh` | the entry point on an x86_64 Docker or Podman host |
| `stage.sh` | the steps of each stage; also what CI jobs run |
| `Dockerfile` | the three stage images: Ubuntu pinned by digest plus the stage's packages |
| `gitlab-ci.example.yml` | the same stages as GitLab CI jobs |
| `inputs.example` | the build inputs file, with placeholders |

## Build inputs

A text file whose path the caller passes; nothing builds without it. `KEY=value` lines; blank lines
and lines starting with `#` are ignored; any other key, a repeated key or a malformed value stops the
build.

| Key | Required | Value |
|---|---|---|
| `CROSSWALL_RD_HOST` | yes | the rendezvous and relay host, e.g. `rd.example.org` (compiled in; the only server the package uses) |
| `CROSSWALL_RD_SHA256` | yes | SHA-256 of the server's 32-byte public key, 64 lowercase hex digits: `base64 -d < id_ed25519.pub \| sha256sum` |
| `CROSSWALL_DEB_MAINTAINER` | no | the deb's `Maintainer:` field, `Name <address>` (default: the fork's) |

The values are not secrets. The key itself is not a build input: each device holds it at
`/etc/crosswall-support/server.pub`, and the service refuses to start unless its SHA-256 equals the pin.

## On a Docker host

An x86_64 host with Docker (or Podman: `CONTAINER_ENGINE=podman`), internet access and some 30 GB
of free disk (elsewhere the amd64 containers run emulated, many times slower). From a clean clone of
the tag (a clone, not a git worktree, whose metadata would lie outside the mounted checkout):

```sh
git clone --recursive --branch 1.5.5-ko.N https://github.com/dalsoop/rustdesk-korean.git
cd rustdesk-korean
res/crosswall/recipe/build.sh --inputs /path/to/crosswall-build-inputs --out /path/to/new-dir
```

It refuses a checkout with local changes, a missing submodule, or a commit that is not the public
tag of its own version (`flutter/pubspec.yaml` `1.5.5+73NN` is ko.NN); `--untagged` builds another
commit as a test, never a release. It builds the three images, exports the tracked files to
`source.tar` (in a container, from the read-only checkout) and runs each stage in a fresh container:

1. `deps` (Ubuntu 22.04): vcpkg at its pinned commit, from source with binary caching off, release
   objects only; libdrmtap from the source `build.py` pins.
2. `bridge` (Ubuntu 24.04): the flutter_rust_bridge output, with Rust, cargo-expand,
   flutter_rust_bridge_codegen and Flutter 3.22.3 installed in the container.
3. `package` (Ubuntu 18.04, for the glibc floor): cargo and Flutter 3.24.5, then `build.py` packages
   the deb and the checks below run.

Results in the output directory: `deb/crosswall-support-1.5.5-ko.N-x86_64.deb`, its `.sha256`,
`deb/build-info.txt` (commit, inputs, pins, image IDs, hashes), and the intermediate `source.tar`,
`deps/` and `bridge/`. On a 32-core runner the stages took about 6, 9 and 15 minutes.

## GitLab CI

`gitlab-ci.example.yml` runs the stages as three jobs in the pinned base images: each job installs its
packages from the pinned snapshot (`stage.sh apt`), exports its checkout and runs its stage
(`stage.sh ci`). The pipeline has to run on a checkout of the tag with its submodule, for example a
project that mirrors the fork (with the CI configuration file kept in another project, GitLab's
"CI/CD configuration file" `path@group/project`), or a project of your own with the fork as a
submodule at the tag (`CW_CHECKOUT: $CI_PROJECT_DIR/<path>`). Give the inputs as a CI/CD variable of
type File named `CROSSWALL_BUILD_INPUTS`, or set it to a file in your project. The jobs run as root
(the Docker images' default) and need internet access; nothing is cached between pipelines.

## Checks

The `package` stage fails unless the deb is `crosswall-support`, version `1.5.5+koN`, `amd64`; owns
only the Crosswall paths (none of the `rustdesk` package's); has no world-writable file; ships the
libdrmtap built in `deps` under `/usr/lib/crosswall-support`; its `librustdesk.so` holds that dlopen
path, the DRM wake marker, `CROSSWALL_RD_HOST` and `CROSSWALL_RD_SHA256`; and no bundled ELF file
needs glibc newer than 2.39. To check a package yourself:

```sh
sha256sum -c crosswall-support-1.5.5-ko.N-x86_64.deb.sha256
dpkg-deb -f crosswall-support-1.5.5-ko.N-x86_64.deb Package Version Architecture Maintainer
dpkg-deb --fsys-tarfile crosswall-support-1.5.5-ko.N-x86_64.deb |
  tar -xOf - ./usr/share/crosswall-support/lib/librustdesk.so | grep -acF -e <host> -e <sha256>
```

## Reproducibility

Everything the build reads is pinned, and nothing depends on the build's paths or clock:

- base images by digest; Ubuntu packages from the archive snapshot `UBUNTU_SNAPSHOT` in `stage.sh`;
  rustup-init, Flutter archives (SHA-256 also checked against Flutter's `releases_linux.json`) and
  vcpkg by version and hash; crates and Dart packages by the lock files in the tag;
- fixed build paths (`/build/src`, `/build/work`): they end up in the binaries. `CW_SRC_DIR` and
  `CW_WORK_DIR` in a stage's environment change them, only to rebuild a package made under other
  paths;
- `SOURCE_DATE_EPOCH` is the tag commit's time: the build date the binary reports
  (`crosswall-support --build-date`, UTC), OpenSSL's "built on" line and every file time in the deb.

Builds of the same tag with the same inputs on the same build host are byte-identical. On another
host, every file is identical except `librustdesk.so`, whose size and code are the same but in which
mozjpeg's SIMD routines can lie in another order: the crate `mozjpeg-sys` (2.2.2) collects its NASM
sources with an unsorted directory listing, whose order depends on the host's filesystem. Compare
two such builds file by file, and `librustdesk.so` by its size and by the instructions it holds.

The fork owner's private CI builds the same steps with the same tool versions, but under random
directories, with the build machine's clock and from the live Ubuntu archive at the time of the
job. Rebuilt with the CI job's paths (`CW_SRC_DIR`, `CW_WORK_DIR`), its minute and its archive state,
the recipe reproduces every file of the CI's package; `librustdesk.so` differs only in OpenSSL's
"built on" time and in the build ID that follows from it.

## Maintaining the recipe (fork)

The pins in `stage.sh` (Rust, rustup, Flutter and their SHA-256, flutter_rust_bridge, cargo-expand,
vcpkg commit, features) and the package lists follow the private CI jobs
`rustdesk:crosswall-release-*` of `ranode/apps/upstream-mono`; change both together. Moving a base
image digest or `UBUNTU_SNAPSHOT` changes the bytes of the package, so do it in a release of its own.
