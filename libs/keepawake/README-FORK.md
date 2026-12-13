This file is written in English only.

# keepawake (patched copy)

A copy of https://github.com/rustdesk-org/keepawake-rs at commit
`64d568586dd16551d02120e19668d2b0fec8e3c9` (MIT, see LICENSE), the revision RustDesk 1.5.5 pins.
Only the files the build uses are copied. `Cargo.toml` drops the optional dependencies of the
standalone command-line tool (not built here; as a workspace member their newest versions would be
resolved) and its release profile.

One change, in `src/sys/linux.rs`: `Drop for Awake` reports a failed `UnInhibit` on stderr instead
of `unwrap()`. At a logout gnome-shell can leave the session bus (or the bus itself goes) before
the last remote session ends; `UnInhibit` then fails with `ServiceUnknown`, and the panic in `Drop`
aborted the whole `--server` (release profile `panic = 'abort'`). The inhibit is already gone with
its session, so nothing is lost by not releasing it.

Drop this directory and point `keepawake` back at the git dependency once upstream handles the
error.
