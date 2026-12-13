This file is written in English only.

# Crosswall remote support

`crosswall` is an incoming-only support endpoint for managed hospital desktops on Linux x86_64.
It is not a controller or a public release. Keep deployment settings and credentials out of the
source tree and the public build and update channels. Other flavors retain their own incoming
policies; this design does not grant them a relay exception.

## What a local user can authorize today

1. The operator requests a desktop session through the configured private rendezvous and relay.
   There is no public server fallback, direct listener or direct peer path. The relay carries the
   connection; its address, the reported peer name and the RustDesk ID do not identify a staff
   member. Confirm the request with support through a known contact before accepting.
2. A person at the active desktop must click **Accept** for this request. Decline, dismissal,
   timeout or no usable local prompt means no session. No password, remembered approval, automatic
   acceptance or ticket can substitute for the click. Reconnecting needs another decision.
3. Keep a visible connection indicator and an **End** action on the local desktop throughout
   support. Ending locally cuts off screen sharing and remote input immediately, without waiting
   for the operator, relay or an authorization service to acknowledge it.

This attended path does not depend on a central authorization server or a ticket agent. It does
not establish a verified staff identity or provide the central audit trail described below.
The agent's optional `rustdesk_id` inventory field is a routing hint only. Presence is not
consent, readiness or a grant; absence must not turn on another access path.

## Proposed modes, not available today

- **Attended pairing.** A local user requests a short-lived random code and shares it with the
  intended operator through a separate channel. Limit attempts and bind the code to one device
  and one pending request. Redeem it atomically once; cancellation, replacement or expiry
  invalidates it. Show the verified operator, requested rights and end time for the local click.
  A code matches a request; it is neither a reusable RustDesk password nor permission to skip
  the click. The code's validity window is not the active session's time limit.
- **Staff ticket.** Only staff with a separate support permission for this hospital and device
  may request issuance. A signed ticket can replace the click only where site policy explicitly
  permits unattended support. It never removes the local indicator or End action. If the desktop
  cannot display them, refuse the session. Until the verifier, protected channel and active
  enforcement below exist together, deny every ticket, even if it appears correctly signed.
  A rejected ticket never falls through to a different login method.

## Proposed minimum interfaces

These are responsibilities, not existing API routes. Use a dedicated authenticated support
channel, separate from inventory polling and from the privileged installer.

### Support server

- **Issue.** Authenticate staff, check site and device entitlement, and record the issuer and
  reason. Sign a versioned ticket with an issuer, audience, key ID, hospital/site, enrolled
  device UUID, unique ticket ID/nonce, operator ID and proof-of-possession key binding, purpose,
  permitted actions, issue time, not-before time and absolute expiry. Apply a maximum lifetime.
  A support ID alone cannot select the device. Keep the signing key on the server.
- **Redeem and watch.** Deliver the ticket to the authenticated device agent. On its request,
  recheck policy, time and revocation and atomically consume the nonce for one session and
  connection. Reject concurrent use or replay. Return a short lease bounded by hard expiry;
  push revocations and renew only while authorized. A renewal cannot extend the ticket.
  Provide an authorized staff action to revoke a pending ticket or an active session.
- **Audit.** Accept idempotent `start`, `end` and `deny` events keyed by event ID, correlated by
  request/session ID. Record server and event time, site, device, verified operator if known,
  mode, scope, non-secret ticket reference if applicable, and a structured reason. Record
  issuance and revocation separately. Never collect codes, raw tickets, keys, screen contents,
  keystrokes, clipboard data or patient details in this trail.

### Endpoint agent and fork

1. **Bind the peer.** The fork creates a fresh challenge for this encrypted connection and sends
   the agent its session ID, challenge, channel binding, requested actions and operator proof.
   The operator must prove possession of the bound key over this challenge and channel. A name,
   source IP, relay assertion or copied ticket does not suffice. If the controller or transport
   cannot supply verifiable binding, deny rather than infer an identity.
2. **Verify in the agent.** Check the signature against provisioned issuer keys and allowed
   algorithms, audience, version, enrolled site/device, operator proof, scope and time bounds.
   Reject unknown keys, uncertain time, missing claims or unavailable online redemption. Intersect
   policy, grant and requested permissions; deny unsupported actions. Viewing does not imply
   input control. Neither implies file transfer, clipboard, shell, tunnelling or configuration.
3. **Authorize over protected local IPC.** Use a private Unix socket in a service-owned directory
   with restrictive permissions and mutual OS peer-credential checks for dedicated principals.
   Do not trust a path or the desktop user's UID alone. Bind replies to the live request and
   connection; reject stale, malformed or unknown messages. Return a denial or the verified
   operator, allowed actions, fixed deadline and lease deadline. Keep the ticket in the agent.
   Never pass secrets via command-line arguments, environment, URLs, logs or shared files.
4. **Enforce in the fork.** Require a live authorization channel, visible local controls and
   central acceptance of the start record before enabling any stream or input. Check the grant
   on every channel, including newly opened ones. Run an independent local cutoff timer using
   suspend-aware monotonic time derived from the remaining validity. Never move hard expiry
   later on clock rollback, reconnect or renewal. Recheck before resuming after suspend.
5. **Stop active access.** On local End, revocation, hard expiry, lease timeout, agent exit,
   broken IPC or loss of the indicator, immediately disable capture and input, discard queued
   work and close all session channels. Do not just block the next login. Missing server updates
   must end access by the short lease deadline, not the next inventory poll. A watchdog must
   tear down surviving workers on a fork crash. Restart disconnected; never restore a grant.
6. **Account for failures.** Send denials and terminal reasons through the agent. Never delay
   disconnection for audit I/O. Retry undelivered events from a protected, bounded outbox; the
   server closes orphaned starts on lease loss with an inferred reason if the endpoint crashed.
   Reconcile late reports without counting a session twice.

## Acceptance checks

- **Current build:** try a missing private configuration, a direct connection, saved credentials,
  a ticket alone, a dismissed prompt and a reconnect. None may open a desktop without a fresh
  local decision on the private path. Accept one request, check the indicator and press End
  while the peer is sending input. Verify both screen delivery and input stop immediately.
- **Before enabling pairing or tickets:** race two redemptions, reuse an expired code, alter a
  claim, substitute another site, device, operator or connection, and request extra rights.
  Check denial and audit correlation. A valid view-only session must reject input and side
  channels. Refuse a new session with an untrusted IPC peer or unavailable start audit.
- **During an authorized session:** revoke, let the hard deadline pass, roll the clock back,
  suspend past expiry, lose the server, break IPC, kill the agent, crash the UI and stop the
  fork in separate tests. Observe the last frame and accepted input, not just a closed window.
  Verify cutoff by the applicable deadline, no surviving worker or automatic resume, and one
  reconciled end record after recovery. Inspect process arguments and logs for secret leakage.
