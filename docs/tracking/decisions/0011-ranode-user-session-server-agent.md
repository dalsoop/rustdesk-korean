This file is written in English only.

# 0011 ranode receives through a user-session server agent, never a LaunchDaemon

## Context
From ko.23 ranode received incoming connections inside its GUI process, and ranode refused every
service install. On 2026-12-02 m5m2's ranode had not been running since 2026-11-27 (it ended with no
crash report); nothing started it again because the only autostart was a login item that runs once
at login, and the Mac had been up for 19 days. The machine setup's update step relaunches ranode
only when it was running, so an install on that day did not start it either. Receiving must not
depend on the window staying open.

The owner chose to re-enable RustDesk's own service mechanism in the fork (2026-12-02, session
m5m1: "1번"), scoped by the main session to the user-session server agent only: no root
LaunchDaemon, so unattended access at the login screen stays outside the policy. The owner rejected
ad-hoc relaunchers (polling watchdogs, periodic "is it running?" checks).

## Decision
- ranode gets one CLI command, `RustDeskPublic --server-agent-plist` (macOS, ranode only). It prints
  the LaunchAgent `com.carriez.RustDeskPublic_server` built from upstream's agent template's
  settings: `ProgramArguments` = this installed copy's executable + `--server`, `KeepAlive` true,
  `RunAtLoad` true, `ProcessType` Interactive, `AssociatedBundleIdentifiers`
  `net.ranode.rustdesk-public`, and `LimitLoadToSessionType` **`Aqua` only** (upstream also lists
  `LoginWindow`, which is what gives access at the login screen; ranode never does).
  `ThrottleInterval` is launchd's default of 10 s (upstream's 1 s would let a crash loop spin).
  It prints only for a copy at `/Applications/<name>.app/Contents/MacOS/RustDeskPublic`, so an
  agent never points at a download or build folder. It writes nothing and needs no root.
- The label follows upstream's `<org>.<app name>_server`, so it never collides with the main app's
  `com.carriez.RustDesk_server`.
- The machine setup (dotfiles self-apply on the owner's receiving Macs) writes that output to the
  console user's `~/Library/LaunchAgents/com.carriez.RustDeskPublic_server.plist` and boots it into
  that user's `gui/<uid>` domain. A per-user agent (not upstream's `/Library/LaunchAgents`) loads
  only for that account, so no other account of the Mac starts a receiving `--server` with its own
  settings, and no root write is needed. The machine setup runs the installed copy for this only
  after its code signature, notarization and team ID check out, and accepts only the expected keys
  and values. It stops the agent before replacing the app, writes the plist from the new copy and
  boots it again, and never does any of that while ranode holds a session. The fork stays the only
  source of the plist's content.
- Upstream's own service install stays refused in ranode (`is_installed_daemon`, `write_plists`):
  no LaunchDaemon, no administrator prompt, no login-window agent.
- Exactly one process listens on 21118: upstream's GUI start (`start_server(false, …)`) first asks
  the main IPC and starts its own server only when nothing answers. With the agent running, the
  GUI is an IPC client of the `--server` (upstream's design when its service is installed) and
  quitting the GUI leaves receiving untouched.
- Every incoming rule (pinned options and whitelist, `incoming_path_allowed`,
  `relayed_incoming_allowed`, permanent password only, exclusive 21118) lives on the server path
  and runs in the `--server` process exactly as in the GUI. `--set-permanent-password` reaches the
  `--server` through the main IPC; `--set-incoming-policy` still refuses while the main IPC answers,
  so the agent is stopped and the GUI quit before it runs.

## Alternatives
- Upstream's install button and `install.scpt`: rejected; it needs an administrator prompt per Mac,
  installs the root LaunchDaemon and loads the agent at the login window too.
- A watchdog or periodic relaunch of the GUI: rejected by the owner; launchd's `KeepAlive` on
  RustDesk's own `--server` is the platform mechanism.
- `KeepAlive` on the dotfiles login LaunchAgent (`open -g -b`): rejected; `open` exits at once, so
  launchd would not track the app, and the GUI would keep being the receiver.
- A ranode command that writes the plist itself: rejected; printing keeps the command free of side
  effects and leaves where and when it is loaded to the machine setup.
- Upstream's `/Library/LaunchAgents`: rejected; an `Aqua` agent there loads for every account that
  logs in, and writing it needs root.

## Consequences
- Receiving continues when the GUI quits, crashes or is replaced, and starts at login without the
  GUI. The `--server` process shows upstream's menu bar icon ("Open" opens the window).
- The `--server` process needs the same Screen Recording, Accessibility and Input Monitoring grants
  as the app; macOS ties them to the bundle id and signing identity, which the agent's executable
  shares with the window.
- Known limits (upstream behaviour, no new state): the menu bar icon's "Stop service" only restarts
  the `--server` (ranode has no upstream service to uninstall); stop receiving with the window's
  Settings → Service → Stop, or by booting the agent out. If the GUI is opened during the seconds
  in which launchd restarts the `--server`, the GUI becomes the receiver; the restarted `--server`
  then finds the main IPC taken, closes that window (upstream's `stop_main_window_process`), exits
  and takes over at its next start. The left pane's busy-port line reads the GUI process's own
  listener state, so it does not show a `--server` that failed to bind 21118 (only possible while
  another app holds the port); such a `--server` binds again only when it restarts (upstream).
  `--server-agent-plist` runs after ranode's start-up like the other ranode commands (its one-time
  cleanup of old own-server entries included) and does not see flags upstream's argument loop
  removes first (`--no-server`).
- A Mac without the agent (the MacBooks, which only connect out) behaves as before.
