This file is written in English only.

# Decisions

| # | Decision | Date |
|---|---|---|
| 0001 | Two macOS apps from one tree, chosen at build time | 2026-11-08 |
| 0002 | Incoming connections only from the Tailscale range (ko.24 addendum: plus the office subnet on the Craft Macs) | 2026-11-13 |
| 0003 | Fork only: upstream merged in, nothing sent upstream, minimal diff | 2026-11-17 |
| 0004 | Keep upstream's AGENTS.md byte for byte under a fork block | 2026-11-17 |
| 0005 | KOREAN.md and README's Korean section stay Korean | 2026-11-17 |
| 0006 | macOS releases are signed on the owner's Mac, not in CI (ko.24 addendum: internal builds signed with a stable internal identity) | 2026-11-17 |
| 0007 | ranode stays registered with the public server while it accepts incoming (ko.24 addendum: ID shown and accepted) | 2026-11-17 |
| 0008 | ranode accepts only its permanent password | 2026-11-17 |
| 0009 | ranode trusts a Tailscale-range peer only on the Tailscale interface (ko.24 addendum: the same rule for the office subnet) | 2026-11-21 |
| 0010 | ranode keeps each own device's access password, encrypted on the Mac, for its Tailscale address | 2026-11-22 |
| 0011 | ranode receives through a user-session server agent (`--server`, Aqua only), never a LaunchDaemon | 2026-12-02 |
