This file is written in English only.

# Crosswall remote support

`crosswall` (`RUSTDESK_FLAVOR=crosswall`, product name "Crosswall Support") is an incoming-only
support endpoint for managed hospital desktops on Linux x86_64. It is not a controller or a public
release. Deployment settings and credentials stay out of the source tree and out of the public
build and update channels: the rendezvous host and the SHA-256 of its public key are build inputs
(`CROSSWALL_RD_HOST`, `CROSSWALL_RD_SHA256`) and the key itself is provisioned on the device. Other
flavors keep their own incoming policies; nothing here grants them an exception.

Anyone can build the package from a public tag with `res/crosswall/recipe` (its README): containers
pinned by digest, the inputs from a file the builder passes, the same steps as the fork owner's
private CI release job, and the same deb bytes for the same tag and inputs on one build host (on
another host only the order of mozjpeg's SIMD routines in `librustdesk.so` may differ; the recipe's
README says why).

Status: on-site consent (below) is what the build implements. Tickets are a design that the build
denies until every part of "Enforcement prerequisites" exists.

## 1. On-site consent (implemented)

1. The operator requests a desktop session through the configured private rendezvous and relay.
   There is no public server fallback, direct listener, LAN discovery, hole punching or WebRTC; a
   relay other than the configured one, or an unsecured stream, is refused. Rendezvous signalling
   is not authenticated by the pinned key (UDP messages are unsigned, and the deployed server does
   not offer the signed TCP exchange), so a forged request can at most raise a prompt, as anyone
   reaching the relay can. Requiring the signed exchange waits for a server that offers it. The
   relay carries the connection; its address, the reported peer name and ID do not identify a
   staff member. So no request is offered at all until a person at the PC asks for support (the
   one-time pairing code below); without that, every login is refused at once, with no prompt and
   no window.
2. **One-time pairing code.** The person presses **Request support** in the Crosswall Support
   window, or something running as that user starts `crosswall-support --request-support` (the
   documented local trigger, for example a staff desk app; it takes no argument, prints no code,
   opens the window only if it is not open already, and exits 1 when refused). This works only from the active, unlocked, local desktop of the server's
   user and opens one waiting request for 60 s on the monotonic clock. A random 6-digit code from
   the OS CSPRNG is shown only in that desktop's window, never on disk, in logs, argv, the
   environment or `/run`; the window gets it from the user's server over its IPC, which answers
   only that uid running this binary. The person reads the code to the operator, who connects with
   a stock RustDesk client to the support ID and types the code into its password box (with or
   without the space or a hyphen). The client sends only `sha256(sha256(code + salt) + challenge)`
   for that connection's challenge; the server compares it in constant time. A wrong code is
   answered after 2 s with the stock "Wrong Password"; the third voids the request and closes the
   connection. The request is also void when the code matched (used), on Cancel, Decline, a closed
   connection, timeout, a locked or switched desktop or a restart; it never carries over. Only a
   matching code makes the Accept prompt appear. Without a request the stock client may only show
   its password box and then "Logging in..." although the connection was already refused; the
   operator then has to ask for a new request.
3. A person at the active desktop must also click **Accept** for this request. The server process
   admits one connection at a time, including the pending prompt, and only while the seat's active
   logind session is the server user's own, local (`Remote=no`), unlocked (`LockedHint=no`), a
   `user` class Wayland or X11 session. The greeter, a locked screen and a remote session never
   qualify. Decline, dismissal, timeout or no usable prompt means no session. No password,
   remembered approval, trusted device, automatic acceptance or ticket can substitute for the click
   (the server refuses a logon response whose primary authentication is not the click). The
   existing click-time guard stops a click from being carried over to a replacement request.
   The server takes the click only from its own manager: the manager socket's directory must be
   private to the server's uid, and the peer must be that uid running the installed binary. The
   service, server, manager and their helpers run only inside the system service's cgroup, so a
   terminal or `ssh -X` login cannot start a server whose prompt nobody sees. A pending request
   holds the single slot for at most 60 s. Reconnecting needs another decision.
4. The manager window stays visible (no hidden manager, no minimise, always on top; on GNOME
   Wayland it runs through XWayland, whose keep-above the compositor honours) with a
   **Disconnect** action throughout support. **Disconnect** closes the connection at once.
   Locking the screen or switching user is noticed by a separate 500 ms check (a logind query of
   up to 1 s), so the connection closes within about 1.5 s; if it has not closed one second after
   that (a stalled network send), the server process exits and the service restarts it with no
   grant. None of this waits for the operator, relay or any service. Remote permission changes
   from the manager are ignored. A process of the desktop user can still act on the manager (for
   example synthetic X input); that user is out of scope, and the pairing code is the answer to
   remote spoofing, not to local compromise.
5. Only a remote-desktop login for this device's ID is accepted: file transfer, port forwarding,
   camera, terminal, switch sides, clipboard, audio, printer, recording, remote restart, block
   input, privacy mode and remote configuration are off and cannot be turned on. The permanent
   password is disabled and cannot be set. The command line runs only `--service`, `--server`
   (optionally with `--logind-session=`), `--cm`, `--wayland-display-probe` and
   `--check-hwcodec-config` (each only under the system service), and `--tray`, `--get-id`,
   `--version`, `--build-date`, `--request-support` or no argument; anything else exits 2. The package conflicts with
   the other packages of this fork (`rustdesk`).

The attended path does not depend on a central authorization server or on the device agent. It does
not establish a verified staff identity or produce a central audit trail. The support ID the
service publishes at `/run/crosswall-support/id` (one line of digits, root-owned, removed when the
service stops) is an inventory routing hint for the device agent. Its presence is not consent,
readiness or a grant, and its absence must not open another access path.

## 2. Failure defaults (crash-safe closed)

- Every check fails to deny: a missing or mismatching provisioned key stops the process (exit 78,
  and the unit does not start without the key file); a failed or slow (1 s) logind query denies;
  an unknown command-line flag exits (2).
- No state survives a process: no grant, lease, ticket or acceptance is written to disk. A crash
  or restart of the service, server or manager drops the session, and the next session needs a new
  decision. A crashed manager closes the connection because the server sees the manager channel
  close.
- Future tickets follow the same rule: if the verifier, its IPC, the start record or the lease is
  unavailable, the session is refused or ended; the endpoint never falls back to another method.

## 3. Staff tickets (design, denied today)

A ticket lets a verified staff member reach one enrolled device for a short, fixed time without a
fresh click, where site policy explicitly allows unattended support. It never removes the local
indicator or **Disconnect**; if the desktop cannot show them, the session is refused.

- **Issue.** Only staff holding a separate support permission for the hospital may request one,
  with a reason. The support server checks site policy and device enrolment, records the issuer,
  and signs (Ed25519, versioned header, key ID) these claims: issuer, audience
  (`crosswall-support`), hospital, site, enrolled device UUID, ticket ID and single-use nonce,
  operator ID and the operator's proof-of-possession public key (bound to the staff member's
  browser through WebAuthn on the staff console, never held by a shared controller or service),
  purpose, allowed actions
  (`view`, `input`; nothing else exists), issue time, not-before and absolute expiry. Maximum
  lifetime 60 minutes; a support ID alone never selects the device. Signing keys stay on the
  server.
- **Redeem.** The ticket surface is versioned apart from the inventory API and offered only to
  agents that announce the capability. The device agent fetches the ticket over its authenticated
  device channel and
  verifies it (section 4). When a connection arrives it asks the server to consume the nonce for
  that session and connection, atomically, once. Concurrent use or replay is refused. The server
  returns a lease no longer than 2 minutes and never past the hard expiry.
- **Hard expiry.** The session ends at the ticket's absolute expiry whatever happens to the
  network: the endpoint runs its own cutoff from monotonic, suspend-aware time and never moves it
  later on clock change, reconnect or renewal. Renewal extends only the lease, never the ticket.
- **Revocation.** Staff can revoke a pending ticket or end an active session. The server stops
  renewing, so the endpoint ends the session at the lease deadline (at most 2 minutes plus clock
  skew) with no always-open channel per PC. A push channel may shorten that later; it never
  replaces the lease.
- **Audit.** The server stores idempotent `issue`, `revoke`, `start`, `end` and `deny` events keyed
  by event ID and correlated by ticket and session ID: server and event time, hospital, site,
  device, verified operator, mode (attended or ticket), allowed actions, structured reason. Never
  codes, raw tickets, keys, screen contents, keystrokes, clipboard data or patient details. A
  session starts only after the server has accepted its `start` record.
- **Pairing (implemented, section 1).** The one-time code is local to the device and still needs
  the local click; it is neither a reusable password nor a ticket.

## 4. Who verifies what

| Step | Owner | Why |
| --- | --- | --- |
| Staff identity, entitlement, issuance, nonce consumption, lease, revocation, audit store | Support server | Holds staff authentication, policy and the signing key; the only place that can make redemption atomic across devices. |
| Ticket signature, claims, device binding, operator proof, time and scope | Device agent | Already holds the enrolled device identity and the authenticated server channel; keeps tickets and keys out of the desktop's processes. Issuer keys are pinned in its package, not fetched from policy. |
| Connection binding, permission ceiling, local cutoff, teardown | Crosswall Support (root service and server process) | Owns the connection and the capture/input; must stop them without asking anyone. It never parses a ticket. |

The fork accepts a grant only from the agent over the protected IPC below and intersects it with
its own fixed ceiling (view and input only). A grant never widens that ceiling.

### Protected local IPC (agent ↔ Crosswall Support)

- A Unix stream socket in a directory owned by the agent (`/run/crosswall-agent/support.sock`,
  directory 0750, group shared only with the root service). Both ends check `SO_PEERCRED`: the
  agent accepts only uid 0 whose `/proc/<pid>/exe` is `/usr/share/crosswall-support/crosswall-support`;
  the service accepts only the agent's dedicated uid. A desktop user's process is never a peer;
  the user-session server reaches the grant only through the root service's existing protected
  channel.
- JSON messages with a version, bounded size, and a fresh request ID bound to the live connection:
  `authorize{v, request_id, session_id, challenge, channel_binding, requested[], operator_proof}` →
  `grant{v, request_id, operator{id, name}, allowed[], hard_deadline_ms, lease_deadline_ms}` or
  `deny{v, request_id, reason}`; the agent pushes `lease{session_id, lease_deadline_ms}` and
  `revoke{session_id, reason}`. Deadlines are durations from now, applied on the monotonic clock.
  Stale, unknown or malformed messages are refused.
- No secret in argv, environment, URL, log or shared file. The ticket stays in the agent.

## 5. Enforcement prerequisites before any ticket is honoured

All of these together, or every ticket is denied even if it is correctly signed:

1. The operator controller proves possession of the bound key over a fresh endpoint challenge and
   the connection's channel binding (the relay stream's session key). A name, source address,
   relay assertion or copied ticket is not enough; without verifiable binding, deny.
2. The protected IPC and the agent verifier above.
3. Central acceptance of the `start` record before any frame or input is sent.
4. The endpoint's local cutoff timer, revocation handling and lease timeout, with the local
   indicator and **Disconnect** on screen.
5. On End, revocation, hard expiry, lease timeout, agent exit, broken IPC, lost indicator or a fork
   crash: capture and input stop at once, queued work is discarded and all channels close; a
   watchdog kills surviving workers. Terminal reasons go out through the agent's bounded outbox;
   disconnection never waits for audit I/O. The server closes orphaned starts when the lease
   lapses and reconciles late reports without counting a session twice.

## 6. Acceptance checks

- **Current build:** try a missing or wrong key file, a direct connection, a different relay,
  saved credentials, a ticket alone, a dismissed prompt, a locked screen, the greeter, a second
  concurrent request and a reconnect. None may open a desktop without a fresh local decision on
  the private path. Accept one request, then press **Disconnect** and, separately, lock the screen
  while the peer sends input; verify that both screen delivery and input stop. Check that
  `ps` arguments and logs carry no secret.
- **Before enabling tickets:** race two redemptions, reuse an expired ticket, alter a claim,
  substitute another site, device, operator or connection, and request extra rights. Check
  denial and audit correlation. A view-only grant must reject input. Refuse a new session with an
  untrusted IPC peer or an unavailable start record.
- **During a ticket session:** revoke, let the hard deadline pass, roll the clock back, suspend
  past expiry, lose the server, break IPC, kill the agent, crash the manager and kill the server
  in separate tests. Observe the last frame and the last accepted input, not just a closed window.
  Verify cutoff by the applicable deadline, no surviving worker or automatic resume, and one
  reconciled end record after recovery.
