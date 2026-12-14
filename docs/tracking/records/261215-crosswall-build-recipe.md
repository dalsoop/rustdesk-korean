This file is written in English only.

# Crosswall build recipe: proof of ko.36 (2026-12-15)

`res/crosswall/recipe` (fork MR !17, released as `1.5.5-ko.36` on `92549b42`) lets the package's owner
build `crosswall-support` from the public tag. Owner's go: 2026-12-14. Build inputs in every run below:
Crosswall's current host and key pin (the values of upstream-mono's `.crosswall-build-inputs`).

## Builds of `92549b42`

| Build | Where | Result (deb SHA-256) |
|---|---|---|
| private CI release job 47957 (pipeline 12253) | upstream-mono runner (Intel i9-14900K), live Ubuntu archive | `34f2995e5289acabe671d646a99d66dbe05fea25ec1a0eaaae0dd26517d33ac4` (released) |
| recipe, CI form, runs a and b (pipeline 12218) | same runner, pinned base digests, no shared cache | `4c0d4aa6698bbab5ffb5bc089f10796b33d30cf1b31507a11430a037395c40d2`, both runs |
| recipe, `build.sh` (Docker) | container host with an AMD Threadripper 3990X | `20810821f706eaa1ea59d85d5b1758acc65796fe1f4a9e0bb70f3a4751aceb17` |
| recipe, `build.sh` (Docker) | Apple Silicon Mac, amd64 emulated by Rosetta | `ee63d5782fe8e52bc495ad8e50e52cb1a314516423a1ca99610dc3260801fe17` |
| recipe under the CI job's paths, minute and archive state (pipeline 12283) | upstream-mono runner | `028e9e2e9e7e4e1cef0286e1fdeeecc9e5b66d9e577188ae1d5ae2032c73138a` |

All exports of the commit gave the same `source.tar` (`c83b33c7…be679`), the bridge output equalled
the CI job's file for file, and every package passed the recipe's checks.

## What differs, and why

- **Recipe vs recipe, same host**: nothing (runs a and b byte-identical).
- **Recipe vs recipe, other hosts**: only `librustdesk.so` (same size, same instructions; a 41 KB
  run of mozjpeg's SIMD routines in another order, with its constant tables, relocations and the
  build ID). `mozjpeg-sys` 2.2.2 (also the newest release, 2.2.3) lists `vendor/simd/x86_64` with an
  unsorted `fs::read_dir`, so the NASM objects reach the archive in the host filesystem's order.
- **Recipe vs CI (same host)**: 13 files. The runner `crosswall-support`, the 9 plugin libraries,
  `libapp.so` and `librustdesk.so` depend on the build paths (CI: `/builds/<runner>/<slot>/…` and
  `/tmp/crosswall-release.<random>`; recipe: `/build/src`, `/build/work`): they embed them, or for the
  runner its layout changes with them (the run with the CI's paths reproduces it); `librustdesk.so`
  also holds the build time (`BUILD_DATE`, OpenSSL's "built on"). `libdrmtap.so.0.6.1` differs only in its compiler line and build ID: gcc-11
  `11.4.0-1ubuntu1~22.04.5` reached jammy-security between the recipe's snapshot (12:00 UTC) and the
  CI job (15:34 UTC), and the job takes the live archive. File times differ (CI: build time; recipe:
  commit time).
- **Recipe with the CI job's paths, minute and archive state vs CI**: 129 of 130 files identical;
  `librustdesk.so` differs in two bytes of OpenSSL's "built on" time (the job's second vs the
  minute) and in the build ID. The vcpkg tree (431 files) equalled the CI deps job's except its SPDX
  metadata, and libdrmtap equalled the CI's.
- Host and pin: every `librustdesk.so` holds `CROSSWALL_RD_HOST` and `CROSSWALL_RD_SHA256` and not
  the previous pin `ac233ab9…43f5`, nor `/usr/lib/rustdesk/libdrmtap.so.0`.

## Follow-ups

- Byte-identical packages across hosts need `mozjpeg-sys` to sort its NASM file list (upstream fix,
  or a `[patch]` of the crate in this fork); until then compare by contents.
- The private CI job is reproducible only against itself on one runner slot; moving it onto the
  recipe's stages would make its packages equal the recipe's.
