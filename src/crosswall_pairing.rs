//! Korean fork: Crosswall Support one-time pairing code (docs/crosswall-support.md §1).
//!
//! No incoming request is offered at all unless a person at the PC first asks for support. That
//! opens one waiting slot for 60 s (monotonic) and shows a random 6-digit code on the local desktop.
//! The operator types the code into a stock RustDesk client's password box; the client sends only
//! `sha256(sha256(code + salt) + challenge)` for this connection's challenge. Only a matching code
//! raises the local Accept prompt, and the session still needs that click. The code lives in this
//! process's memory only: never on disk, in logs, argv, the environment or /run.
use hbb_common::rand::{rngs::OsRng, Rng};
use sha2::{Digest, Sha256};
use std::{
    sync::Mutex,
    time::{Duration, Instant},
};

pub const TTL: Duration = Duration::from_secs(60);
const MAX_WRONG: u8 = 3;
/// Every wrong code waits this long before its answer, so three tries take at least this much each.
pub const WRONG_DELAY: Duration = Duration::from_secs(2);

struct Slot {
    code: String,
    session: String,
    created: Instant,
    wrong: u8,
    /// The one connection this slot answers once that connection has spoken.
    bound: Option<i32>,
    paired: bool,
}

impl Drop for Slot {
    fn drop(&mut self) {
        wipe(&mut self.code);
    }
}

fn wipe(code: &mut String) {
    // Overwrite the digits before the allocation goes back; then forget them.
    unsafe { code.as_bytes_mut() }.fill(b'0');
    code.clear();
}

static SLOT: Mutex<Option<Slot>> = Mutex::new(None);

pub enum Verdict {
    /// No live request: nobody at the PC asked for support, or it lapsed or was used.
    NoSlot,
    /// The client sent no code yet; it will ask the operator for one.
    Empty,
    /// The code did not match; `exhausted` once the third wrong code has voided the slot.
    Wrong { exhausted: bool },
    /// The code matched. It is spent; only the local Accept click remains.
    Paired,
}

fn new_code() -> String {
    format!("{:06}", OsRng.gen_range(0..1_000_000u32))
}

/// How the code is shown and read out: "482 917".
pub fn display(code: &str) -> String {
    format!("{} {}", &code[..3], &code[3..])
}

fn hash2(plain: &str, salt: &str, challenge: &str) -> [u8; 32] {
    let h1 = Sha256::new()
        .chain_update(plain.as_bytes())
        .chain_update(salt.as_bytes())
        .finalize();
    Sha256::new()
        .chain_update(h1)
        .chain_update(challenge.as_bytes())
        .finalize()
        .into()
}

fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    a.iter().zip(b).fold(0u8, |acc, (x, y)| acc | (x ^ y)) == 0
}

/// Whether `sent` is this code for this connection, as typed with or without a space or hyphen.
/// Every form is compared in full, so the time does not depend on which one (if any) matched.
fn matches(code: &str, sent: &[u8], salt: &str, challenge: &str) -> bool {
    [code.to_owned(), display(code), format!("{}-{}", &code[..3], &code[3..])]
        .iter()
        .fold(false, |ok, form| {
            ok | constant_time_eq(&hash2(form, salt, challenge), sent)
        })
}

fn live(slot: &Slot) -> bool {
    slot.created.elapsed() < TTL
}

async fn desktop_now() -> Option<String> {
    crate::crosswall::Attended::active_session().await
}

/// Opens the waiting slot for the active local desktop of this process's user. A new request
/// replaces an unused older one (its code is void). Refused without an eligible desktop.
pub async fn start() -> bool {
    let Some(session) = desktop_now().await else {
        return false;
    };
    let mut slot = SLOT.lock().unwrap();
    if slot.as_ref().is_some_and(|s| s.paired || (s.bound.is_some() && live(s))) {
        // An operator is answering this request, or its session runs; finish or cancel that first.
        return false;
    }
    *slot = Some(Slot {
        code: new_code(),
        session,
        created: Instant::now(),
        wrong: 0,
        bound: None,
        paired: false,
    });
    true
}

pub fn cancel() {
    SLOT.lock().unwrap().take();
}

/// For the local GUI only: "idle", "paired", or "waiting <code> <seconds left>".
pub async fn state() -> String {
    let session = desktop_now().await;
    let mut slot = SLOT.lock().unwrap();
    if slot
        .as_ref()
        .is_some_and(|s| (!live(s) && !s.paired) || Some(&s.session) != session.as_ref())
    {
        slot.take();
    }
    match slot.as_ref() {
        None => "idle".into(),
        Some(s) if s.paired => "paired".into(),
        Some(s) => format!("waiting {} {}", s.code, (TTL - s.created.elapsed()).as_secs() + 1),
    }
}

/// Judges one login request of connection `conn`.
pub async fn check(conn: i32, sent: &[u8], salt: &str, challenge: &str) -> Verdict {
    let session = desktop_now().await;
    let mut guard = SLOT.lock().unwrap();
    let usable = guard.as_ref().is_some_and(|s| {
        live(s) && !s.paired && Some(&s.session) == session.as_ref() && s.bound.map_or(true, |b| b == conn)
    });
    if !usable {
        // A lapsed, used, locked-away or foreign slot never comes back.
        if guard.as_ref().is_some_and(|s| s.bound.map_or(true, |b| b == conn) || !live(s)) {
            guard.take();
        }
        return Verdict::NoSlot;
    }
    let slot = guard.as_mut().unwrap();
    slot.bound = Some(conn);
    if sent.is_empty() {
        return Verdict::Empty;
    }
    if matches(&slot.code, sent, salt, challenge) {
        slot.paired = true;
        wipe(&mut slot.code);
        return Verdict::Paired;
    }
    slot.wrong += 1;
    if slot.wrong >= MAX_WRONG {
        guard.take();
        return Verdict::Wrong { exhausted: true };
    }
    Verdict::Wrong { exhausted: false }
}

/// Whether `conn` proved the code of the live request.
pub fn paired(conn: i32) -> bool {
    SLOT.lock()
        .unwrap()
        .as_ref()
        .is_some_and(|s| s.paired && s.bound == Some(conn))
}

/// Ends the request that `conn` answered: on logon (used), decline, close or timeout (void).
pub fn end(conn: i32) {
    let mut slot = SLOT.lock().unwrap();
    if slot.as_ref().is_some_and(|s| s.bound == Some(conn)) {
        slot.take();
    }
}

/// Holds a connection's claim on the request for as long as the connection lives.
pub struct Claim(pub i32);

impl Drop for Claim {
    fn drop(&mut self) {
        end(self.0);
    }
}

/// The IPC names the local GUI and `--request-support` use (`ipc::get_config`), answered by the
/// user's `--server`, which owns the slot.
pub async fn ipc(name: &str) -> Option<String> {
    match name {
        "crosswall-pairing-start" => Some(if start().await { "ok" } else { "denied" }.into()),
        "crosswall-pairing-state" => Some(state().await),
        "crosswall-pairing-cancel" => {
            cancel();
            Some("ok".into())
        }
        _ => None,
    }
}

/// `crosswall-support --request-support`: opens the waiting slot through the user's server and
/// brings up the window that shows the code. Prints no code. Exit 0 on success, 1 when refused.
pub fn request_from_cli() -> i32 {
    match crate::ipc::get_config("crosswall-pairing-start") {
        Ok(Some(answer)) if answer == "ok" => {
            // An open window already shows the code (it polls the server); never stack another.
            if !window_open() {
                if let Ok(exe) = std::env::current_exe() {
                    let _ = std::process::Command::new(exe)
                        .stdin(std::process::Stdio::null())
                        .spawn();
                }
            }
            println!("Support request started; the code is shown on this desktop.");
            0
        }
        _ => {
            eprintln!("Support request refused: no unlocked local desktop, or a request is in use.");
            1
        }
    }
}

/// Whether this user already runs the main window: this binary with no argument.
#[cfg(target_os = "linux")]
fn window_open() -> bool {
    use std::os::unix::fs::MetadataExt;
    let me = std::fs::read_link("/proc/self/exe").ok();
    let uid = unsafe { hbb_common::libc::getuid() };
    let own = std::process::id().to_string();
    std::fs::read_dir("/proc").into_iter().flatten().flatten().any(|entry| {
        let pid = entry.file_name();
        let pid = pid.to_string_lossy();
        let dir = entry.path();
        pid.bytes().all(|b| b.is_ascii_digit())
            && pid != own
            && std::fs::metadata(&dir).is_ok_and(|m| m.uid() == uid)
            && std::fs::read_link(dir.join("exe")).ok() == me
            && std::fs::read(dir.join("cmdline"))
                .is_ok_and(|c| c.split(|b| *b == 0).filter(|a| !a.is_empty()).count() == 1)
    })
}

#[cfg(not(target_os = "linux"))]
fn window_open() -> bool {
    false
}

/// For the GUI process: forwards a pairing name to the user's server.
pub fn gui(name: &str) -> String {
    crate::ipc::get_config(name).ok().flatten().unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn codes_are_six_random_digits() {
        let codes: Vec<String> = (0..64).map(|_| new_code()).collect();
        assert!(codes.iter().all(|c| c.len() == 6 && c.bytes().all(|b| b.is_ascii_digit())));
        let distinct: std::collections::HashSet<_> = codes.iter().collect();
        assert!(distinct.len() > 60);
        assert_eq!(display("482917"), "482 917");
    }

    #[test]
    fn only_the_code_for_this_challenge_matches() {
        let sent = hash2("482917", "salt", "challenge");
        assert!(matches("482917", &sent, "salt", "challenge"));
        assert!(matches("482917", &hash2("482 917", "salt", "challenge"), "salt", "challenge"));
        assert!(matches("482917", &hash2("482-917", "salt", "challenge"), "salt", "challenge"));
        // Another connection's challenge, another code, or another salt never match.
        assert!(!matches("482917", &sent, "salt", "other"));
        assert!(!matches("482918", &sent, "salt", "challenge"));
        assert!(!matches("482917", &sent, "pepper", "challenge"));
        assert!(!matches("482917", &[], "salt", "challenge"));
    }

    fn open(session: &str) {
        *SLOT.lock().unwrap() = Some(Slot {
            code: "482917".into(),
            session: session.into(),
            created: Instant::now(),
            wrong: 0,
            bound: None,
            paired: false,
        });
    }

    fn judge(slot: &mut Option<Slot>, conn: i32, sent: &[u8]) -> &'static str {
        // `check` without the desktop query: the session is taken as present.
        let usable = slot.as_ref().is_some_and(|s| live(s) && !s.paired && s.bound.map_or(true, |b| b == conn));
        if !usable {
            return "none";
        }
        let s = slot.as_mut().unwrap();
        s.bound = Some(conn);
        if sent.is_empty() {
            return "empty";
        }
        if matches(&s.code, sent, "salt", "c") {
            s.paired = true;
            wipe(&mut s.code);
            return "paired";
        }
        s.wrong += 1;
        if s.wrong >= MAX_WRONG {
            slot.take();
            return "exhausted";
        }
        "wrong"
    }

    // One test owns the global slot, so the steps run in order.
    #[test]
    fn a_request_is_spent_by_one_success_or_three_failures() {
        let good = hash2("482917", "salt", "c");
        let bad = hash2("000000", "salt", "c");
        open("s1");
        let mut slot = SLOT.lock().unwrap();
        assert_eq!(judge(&mut slot, 7, &[]), "empty");
        assert_eq!(judge(&mut slot, 8, &good), "none", "bound to the first connection");
        assert_eq!(judge(&mut slot, 7, &bad), "wrong");
        assert_eq!(judge(&mut slot, 7, &bad), "wrong");
        assert_eq!(judge(&mut slot, 7, &bad), "exhausted");
        assert_eq!(judge(&mut slot, 7, &good), "none", "a voided code never comes back");
        drop(slot);

        open("s1");
        let mut slot = SLOT.lock().unwrap();
        assert_eq!(judge(&mut slot, 9, &good), "paired");
        assert!(slot.as_ref().unwrap().code.is_empty(), "the code is wiped once used");
        assert_eq!(judge(&mut slot, 9, &good), "none", "used once");
        drop(slot);
        assert!(paired(9));
        end(9);
        assert!(!paired(9));
        assert!(SLOT.lock().unwrap().is_none());

        // A lapsed request is void.
        open("s1");
        let lapsed = Instant::now().checked_sub(TTL).expect("uptime over a minute");
        SLOT.lock().unwrap().as_mut().unwrap().created = lapsed;
        let mut slot = SLOT.lock().unwrap();
        assert_eq!(judge(&mut slot, 10, &good), "none");
        drop(slot);
        cancel();
    }
}
