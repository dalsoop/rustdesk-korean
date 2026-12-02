This file is written in English only.

# Release speed-up: where the time went, what changed, what it was worth (2026-12-02)

Up to ko.28 this fork was released on m5m1 by the machine-setup repository's watch
`net.ranode.dotfiles.rustdesk-release-watch`, which ran `res/release-ko.py` every 15 minutes with
`--wait-seconds 600`. This record measures a release before the change, explains the changes, and weighs them.
Task thread: ranode-corp `#970-에이전트-작업`, thread `1796217422.612489`.

## Status after 2026-12-03: the watch is retired

On 2026-12-03 (session m5m1-46) the owner retired the machine-setup repository (gujoai/infra/dotfiles): everything it
installed is being removed from the Macs, the release watch included, and the project is to be archived. The watch's
removal from m5m1 was not yet confirmed when this record was written. So:

- The driver change (#58) is merged and is used by whatever runs `res/release-ko.py` next.
- The companion change to the watch, `wait_seconds` 600 → 3600 (dotfiles MR !82), was never merged and was closed.
  The 12.5-minute saving below that it carried is therefore not in effect through the watch; a hand run gets it by
  default (the driver's own default is `--wait-seconds 10800`), and so does any replacement trigger that passes a wait
  longer than the Windows build (about 13 minutes).
- The automatic release is retired and must not be relied on; it was not verified inactive when this was written (the
  watch's stop file stays the precaution before a hand run until its job is confirmed gone from launchd). Until the
  owner's replacement exists, a release is run by hand on the release Mac as `docs/operations.md` "By hand" says
  (`findings.md` "No automatic release trigger").

## Changes

| repository | change | link |
| --- | --- | --- |
| fork | Windows build started on the `rustdesk:bridge` job, macOS built and the CI files downloaded while it runs, the sync MR waited for in the run, the Windows build's bridge checked against the deb's | #58, merge `a1c1a581` |
| machine-setup (retired) | the watch's `wait_seconds` 600 → 3600 | gujoai/infra/dotfiles !82, closed unmerged |

## Before: ko.26, ko.27, ko.28

Sources, all read-only: the watch log `~/Library/Logs/rustdesk-release-watch.log` (m5m1); upstream-mono MR
`created_at`/`merged_at` and job `started_at`/`finished_at` (GitLab API, selected fields only); the Windows run markers
`C:\build\rdk\runs\<commit>\started` and the modification time of `...\exit` on win-build. Times are KST.

| event | ko.26 (11-26) | ko.27 (11-27) | ko.28 (12-02) |
| --- | --- | --- | --- |
| first tick, driver starts | 22:00:38 | 12:58:23 | 21:28:55 |
| sync MR queued, run ends (exit 75) | 22:01:29 | 12:58:58 | 21:29:40 |
| sync MR merged | 22:10:58 | 13:08:39 | 21:41:17 |
| `rustdesk:bridge` job done | 22:13:28 | 13:10:39 | 21:43:25 |
| `rustdesk:android-arm64` job done | 22:16:01 | 13:12:42 | 21:46:01 |
| second tick | 22:16:47 | 13:14:16 | 21:44:59 |
| `rustdesk:linux-x64` job done | 22:18:49 | 13:15:35 | 21:49:15 |
| Windows build started on win-build | 22:20:45 | 13:16:48 | 21:51:58 |
| run ends after 600 s of waiting (exit 75) | 22:31:14 | 13:27:16 | 22:02:29 |
| Windows build done | 22:33:46 | 13:29:18 | 22:05:40 |
| third tick collects it | 22:46:45 | 13:42:45 | 22:20:50 |
| macOS built, signed, notarized | 22:54:27 | 13:50:35 | 22:29:06 |
| published | 22:55:33 | 13:51:29 | 23:30:54 (1) |
| first tick → published | 54.9 min | 53.1 min | 61.2 min to the checks (1) |

(1) ko.28's run failed in the checks step at 22:30:07 (LaunchServices still listed the build checkout's `RustDesk.app`)
and was published by the hourly retry at 23:30:54; that failure is not part of this change and is left out of the
comparison.

Durations: merge queue 9.6–11.7 min; bridge job done 2.0–2.3 min after the merge, Linux job 6.9–8.0 min after it;
Windows build 12.5–13.7 min; macOS build plus two notarizations 7.7–8.3 min. Idle time while a finished part waited for
the next tick: the Windows build 13.0, 13.4 and 15.2 min from its end to its files collected (ko.28 includes a
3-minute collection), the sync MR 0.8–1.6 min
past the Android job (the second tick happened to come right after the CI jobs). ko.25 (2026-11-22) predates the
Windows/Linux move off GitHub-hosted runners and is not comparable.

Where the time went, in ko.27's 53.1 minutes:

- 13.3 min: the finished Windows build waited for the third tick (`wait_seconds` 600 was shorter than the build).
- 7.8 min: macOS ran after Windows, though it depends on neither Windows nor CI.
- 4.9 min: Windows waited for the Linux job only to get the bridge files, which the bridge job had 4.9 min earlier.
- about 1.6 min: the second tick came after the Android job; with a slower merge queue this is up to 15 min.
- The rest is real work: merge queue 9.7, CI 2.0, Windows 12.5, publish 1.0.

## Practice consulted

- Build the platforms in parallel and publish once all assets are on a draft (the common GitHub release pattern: a
  draft release, parallel jobs upload to it, a final job publishes; `gh release upload`,
  https://cli.github.com/manual/gh_release_upload). The driver already uses a draft and publishes only after every
  check; what it lacked was the parallel part.
- Start a job as soon as the jobs it needs are done, not when a whole stage is (GitLab `needs`,
  https://docs.gitlab.com/ci/yaml/needs/: "Jobs start as soon as their dependencies finish"). Here: Windows needs only
  the bridge job.
- launchd `StartInterval` skips a firing while the job runs and while the Mac sleeps
  (https://keith.github.io/xcode-man-pages/launchd.plist.5.html), so waiting inside a run is safe: no second tick
  starts, and the lock and resume files are unchanged. A longer in-run wait is simpler than a second trigger.
- The web search tool was unavailable in this session; the three pages above were fetched directly.

## Design

Chosen, each the smallest change that removes one waste and keeps every safety property (one run at a time, resume
from files on disk after a crash or sleep, keys only in the signing scripts on m5m1, Windows on win-build, Linux and
Android on gitlab1 CI, macOS and all signing on m5m1):

1. The watch's `wait_seconds` 3600 (not merged, see the status above): one run waits for the Windows build to end
   (polled every 60 s) instead of ending at 600 s.
2. Order (merged #58, `go()`): `windows(start_only)` → `macos` → a Windows build that has already ended is collected
   (or fails the run) → `android` → `linux` while Windows still builds → `windows` (wait, collect) → checks. macOS and
   the CI downloads overlap the Windows build without threads, because the Windows build is a scheduled task on
   win-build that outlives the run. When the APK or deb step ends the run as waiting, the run first rechecks its
   Windows build and fails on a failed or vanished one, so no CI wait hides a Windows failure. (Rehearsal 1 ran an
   earlier order that collected the APK and deb after the Windows wait.)
3. The bridge from the `rustdesk:bridge` job. The Windows build now reports the sha256 of the five bridge inputs it
   used (`build-info.json` `bridge_sha256`), and the driver refuses the release when they differ from the bridge in the
   Linux job's artifact, the deb's. A build without that report (an older script) is built again.
4. The sync MR is waited for in the run (the MR's state polled every 60 s); a closed, draft, blocked, held or unlabelled
   MR ends the run as waiting and the next run handles it exactly as before (never re-queued when blocked).

Rejected:

- Platform-scoped releases (publish macOS without waiting for the others): every release must carry all 12 files and
  `.sha256`s (`docs/contracts.md`, the driver's Latest checks, the Windows updater's names); a partial Latest would
  break the update check on the other platforms. The saving would be at most the Windows tail.
- Threads or a second process for macOS: the scheduled task on win-build already runs on its own; reordering gives the
  same overlap with no new concurrency in the driver.
- A shorter tick (`interval_seconds`) or `KeepAlive`: more launches and more notices for the same effect as a longer
  in-run wait.
- Pinning Linux to the bridge job's pipeline: the CI caches the bridge by Rust key, so same-tree pipelines give the
  same bytes; a real difference fails cleanly at the checks instead.

## After

### Measured: two dry-run rehearsals on m5m1 (not a release)

The PR #58 driver run by hand on the ko.28 commit `b3d85c0f` with `--dry-run --wait-seconds 3600` in a separate work
folder `~/tmp/rdk-rehearsal` (fresh clones, an APFS copy of the build checkout's `target/`; nothing under
`~/work/rdk-release` written), after ko.28 was published and the release lock was free. A dry run builds, signs,
notarizes and checks everything but writes nothing to GitHub or GitLab. The sync MR was already merged and the CI jobs
done, so a rehearsal starts at the point the second tick of a real release reaches.

| step | rehearsal 1 (12-02 23:31) | rehearsal 2 (12-03 00:00) |
| --- | --- | --- |
| bridge from job 12666 | 8 s | 9 s |
| Windows build started | after macOS (1) | 00:00:57, 19 s after the start |
| macOS built, signed, notarized | 8.8 min | 8.0 min, while Windows built |
| APK downloaded and signed | 3.8 min, after Windows | 1.2 min, while Windows built |
| deb downloaded | 2.0 min, after Windows | 2.4 min, while Windows built |
| Windows build collected | 12.6 min after its start | 00:13:51, 12.9 min after its start |
| checks passed, `bridge_sha256` equal to the deb's | yes | yes |
| start → all 12 files checked | 27.9 min | 13.3 min |

(1) Rehearsal 1 found win-build's earlier ko.28 build, made by the older script without `bridge_sha256`; the driver
rejected it and built again, but only at the second Windows call, after macOS. It also showed the APK and deb downloads
(30 MB and 25 MB from GitLab, 2–4 min each) on the critical path when they came after the Windows wait, which led to the
final order. Rehearsal 2 marked the previous build as refused (`windows-rejected.json`), so Windows started first, as
it does for a new commit. Rehearsal 2 ran PR head `88e1cfb8`; the final head adds only the Windows check when a CI step
ends the run as waiting, a path a successful run does not take.

The same segment (CI ready → all files checked) took 37.2 min in ko.27 (13:14:16 → 13:51:29 published), 38.8 min in
ko.26 and 45.1 min in ko.28 (to the checks): about 37–45 min before, 13.3 min plus about one minute of draft, upload and
publish after.

### Projected: a whole release

Not measured: no version bump was due, and no release was cut only to measure. Projection from each release's own
timestamps, with polls of 60 s (on average 0.5 min late), the measured 0.3 min to start Windows, publish 1 min, and the
macOS, APK and deb steps (11.6 min in rehearsal 2) shorter than the Windows build:

| release | before (measured) | after (projected) | saved |
| --- | --- | --- | --- |
| ko.26 | 54.9 min | about 28 min | about 27 min |
| ko.27 | 53.1 min | about 27 min | about 26 min |
| ko.28 | 61.2 min to the checks | about 31 min | about 30 min |

The merge queue (10–12 min), the bridge job (2 min) and the Windows build (12.5–13.7 min) are what is left. These
projections assume a wait longer than the Windows build (see "Status after 2026-12-03"); with the watch's old 600 s
and its 15-minute ticks, the first row below would not apply. A real release can be measured the same way from the
driver's run log (`~/work/rdk-release/1.5.0-ko.N/logs/run-*.log`).

## Value

Per change, ko.27 as the base (53.1 min), each change added in this order:

| change | ko.27 after it | saved | cost | verdict |
| --- | --- | --- | --- | --- |
| a wait longer than the Windows build (the watch's `wait_seconds` 600 → 3600, never merged: the watch was retired) | 40.6 min | 12.5 min | one setting; a stuck wait holds the run up to an hour per wait before exit 75 | worth it: the largest saving for the least change; any replacement trigger should pass such a wait |
| macOS while Windows builds, CI downloads too | 32.6 min | 8.0 min | about 20 driver lines; no new process or thread (the Windows build is a scheduled task on win-build); m5m1 and win-build build at the same time, as they are different machines | worth it |
| bridge from the bridge job, checked against the deb's | 30.1 min | 2.5 min | about 30 driver lines and 6 lines in the Windows script; one 78 KB download; Windows' bridge is now checked against the deb's, which it was not before | worth it, mostly for the check; the time is modest |
| sync MR waited for in the run | 27.0 min | 3.1 min (0.8–3.1 on ko.26–28; up to 15 min when the queue takes longer than a tick) | about 25 lines; one GET of the MR per minute while it is queued | worth it: cheap, and it removes the tick-phase luck |

Total: about 26 min of 53 (49 %) per release, projected; 23–31 min of the CI-ready segment measured in the rehearsal
(37.2–45.1 min before, about 14.3 min after).
No extra build runs per release, and no key, token or signing step moved. The cost of this work itself: two extra
Windows builds on win-build and four notarizations for the rehearsals, and five review rounds on the fork PR.

Known limits: a commit whose win-build result was made by the older script (none after ko.28) is rebuilt only after
macOS; a Windows build that fails after the run's last status read (the recheck when a CI step ends the run as
waiting) is seen by the next run, as before.

## Verification

- Fork: `python3 -I -m py_compile res/release-ko.py` exit 0; the Windows script parsed on win-build
  (`[Parser]::ParseFile`, no errors); `um_mr_merged()` against upstream-mono !7 (merged: True) and !1 (not open: ends as
  waiting); the two rehearsals above (exit 0, every check passed, `verify_bridge_match()` passed on a build of the new
  script). Independent review in five rounds, no blocking finding left (#58 comment). Merged after `1.5.0-ko.28` was
  published (2026-12-02 23:30:54 KST) and the release lock was free.
- Not verified live: no release ran with the new driver before the watch was retired.
