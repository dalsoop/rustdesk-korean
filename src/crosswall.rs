//! Korean fork: Linux attended endpoint. The pinned key is the rendezvous server's: it secures
//! the TCP rendezvous stream when the server offers the exchange, while UDP rendezvous messages
//! are not authenticated by it. It never identifies an operator. Only the configured relay on a
//! secured stream, and a click in the active desktop, can admit one remote desktop.
use hbb_common::{config, log, tokio};
use sha2::{Digest, Sha256};
use std::{collections::HashMap, time::Duration};

pub const DISPLAY: &str = "Crosswall Support";
const HOST: &str = match option_env!("CROSSWALL_RD_HOST") {
    Some(host) => host,
    None => "",
};

#[inline]
pub fn enabled() -> bool {
    option_env!("RUSTDESK_BUILD_FLAVOR") == Some("crosswall")
}

#[cfg(target_os = "linux")]
pub fn binary_name() -> String {
    if enabled() {
        "crosswall-support".into()
    } else {
        crate::get_app_name().to_lowercase()
    }
}

fn valid_pin(key: &str, digest: &str) -> bool {
    crate::decode64(key)
        .is_ok_and(|bytes| bytes.len() == 32 && hex::encode(Sha256::digest(bytes)) == digest)
}

#[cfg(target_os = "linux")]
fn provisioned_key() -> Option<String> {
    use std::{
        fs,
        io::Read,
        os::unix::fs::{MetadataExt, OpenOptionsExt},
    };
    let dir = "/etc/crosswall-support";
    let parent = fs::symlink_metadata(dir).ok()?;
    if !parent.is_dir() || parent.uid() != 0 || parent.mode() & 0o022 != 0 {
        return None;
    }
    let file = fs::OpenOptions::new()
        .read(true)
        .custom_flags(hbb_common::libc::O_NOFOLLOW | hbb_common::libc::O_NONBLOCK)
        .open(format!("{dir}/server.pub"))
        .ok()?;
    let meta = file.metadata().ok()?;
    if !meta.is_file() || meta.uid() != 0 || meta.mode() & 0o022 != 0 || meta.len() > 128 {
        return None;
    }
    let mut value = String::new();
    file.take(129).read_to_string(&mut value).ok()?;
    let key = value.trim();
    valid_pin(key, option_env!("CROSSWALL_RD_SHA256")?).then(|| key.to_owned())
}

fn allowed_args(args: &[String]) -> bool {
    match args {
        [] => true,
        [flag] => matches!(
            flag.as_str(),
            "--service"
                | "--server"
                | "--tray"
                | "--cm"
                | "--get-id"
                | "--version"
                | "--build-date"
                | "--check-hwcodec-config"
                | "--wayland-display-probe"
                | "--request-support"
        ),
        [flag, session] => flag == "--server" && session.starts_with("--logind-session="),
        _ => false,
    }
}

// The server, manager and their helpers act for the desktop; started from a terminal or an
// `ssh -X` login they would offer a prompt nobody sees. Only the GUI, tray and queries run freely.
fn service_only(args: &[String]) -> bool {
    matches!(
        args.first().map(String::as_str),
        Some("--service" | "--server" | "--cm" | "--wayland-display-probe" | "--check-hwcodec-config")
    )
}

fn in_service_cgroup(cgroups: &str) -> bool {
    // Only root can place a process in the system slice; a user manager's unit of the same name
    // lives under user.slice.
    const UNIT: &str = "/system.slice/crosswall-support.service";
    cgroups.lines().any(|line| {
        let path = line.splitn(3, ':').nth(2).unwrap_or_default();
        path == UNIT || path.starts_with(&format!("{UNIT}/"))
    })
}

/// The pre-login grace for one pending request. Short, because the single slot is held meanwhile.
pub fn login_grace(default: Duration) -> Duration {
    if enabled() {
        Duration::from_secs(60).min(default)
    } else {
        default
    }
}

/// Resolves when an attended session's desktop is gone; never without one.
pub async fn lost(lost: &mut Option<tokio::sync::oneshot::Receiver<()>>) {
    match lost {
        Some(rx) => {
            let _ = rx.await;
        }
        None => std::future::pending().await,
    }
}

/// Stops the presence check when the connection ends normally.
pub struct Watchdog {
    task: tokio::task::JoinHandle<()>,
    closing: std::sync::Arc<std::sync::atomic::AtomicBool>,
}

impl Watchdog {
    /// The connection loop took the loss and is closing; no fallback needed.
    pub fn closing(&self) {
        self.closing.store(true, std::sync::atomic::Ordering::Release);
    }
}

impl Drop for Watchdog {
    fn drop(&mut self) {
        self.task.abort();
    }
}

fn settings(host: &str, key: String) -> HashMap<String, String> {
    let mut map = HashMap::from([
        ("custom-rendezvous-server".into(), format!("{host}:21116")),
        ("relay-server".into(), format!("{host}:21117")),
        ("key".into(), key),
        ("api-server".into(), String::new()),
        ("whitelist".into(), String::new()),
        ("access-mode".into(), "custom".into()),
        ("approve-mode".into(), "click".into()),
        (
            "verification-method".into(),
            "use-temporary-password".into(),
        ),
        ("allow-drm-capture".into(), "Y".into()),
        ("enable-keyboard".into(), "Y".into()),
        ("force-always-relay".into(), "Y".into()),
    ]);
    for name in [
        "direct-server",
        "allow-websocket",
        "enable-lan-discovery",
        "allow-hide-cm",
        "allow-logon-screen-password",
        "allow-remote-config-modification",
        "allow-auto-update",
        "enable-file-transfer",
        "enable-clipboard",
        "enable-audio",
        "enable-camera",
        "enable-terminal",
        "enable-tunnel",
        "enable-remote-printer",
        "enable-remote-restart",
        "enable-record-session",
        "enable-block-input",
        "enable-privacy-mode",
        "enable-perm-change-in-accept-window",
        "enable-trusted-devices",
        "allow-auto-record-incoming",
        "allow-deep-link-password",
        "allow-deep-link-server-settings",
    ] {
        map.insert(name.into(), "N".into());
    }
    map
}

#[cfg(target_os = "linux")]
pub fn init() {
    if !enabled() {
        return;
    }
    let args = std::env::args().skip(1).collect::<Vec<_>>();
    if !allowed_args(&args) {
        eprintln!("Command unavailable in Crosswall Support");
        std::process::exit(2);
    }
    if service_only(&args)
        && !in_service_cgroup(&std::fs::read_to_string("/proc/self/cgroup").unwrap_or_default())
    {
        eprintln!("Crosswall Support runs this only under its system service");
        std::process::exit(2);
    }
    let Some(key) = provisioned_key() else {
        eprintln!("Crosswall Support requires a matching, administrator-provisioned server pin");
        std::process::exit(78);
    };
    *config::APP_NAME.write().unwrap() = "CrosswallSupport".into();
    *config::EXE_RENDEZVOUS_SERVER.write().unwrap() = format!("{HOST}:21116");
    config::OVERWRITE_SETTINGS
        .write()
        .unwrap()
        .extend(settings(HOST, key));
    config::OVERWRITE_LOCAL_SETTINGS.write().unwrap().extend(
        [
            "enable-check-update",
            "allow-remote-cm-modification",
            "enable-webrtc",
            "enable-tcp-punch",
            "enable-udp-punch",
            "enable-ipv6-punch",
            "allow-sync-clipboard-between-sessions",
        ]
        .map(|k| (k.into(), "N".into())),
    );
    config::BUILTIN_SETTINGS.write().unwrap().extend(
        [
            ("disable-change-permanent-password", "Y"),
            ("disable-change-id", "Y"),
            ("allow-logon-screen-password", "N"),
            ("allow-deep-link-password", "N"),
            ("allow-deep-link-server-settings", "N"),
            ("allow-remote-config-modification", "N"),
            ("register-device", "N"),
        ]
        .map(|(k, v)| (k.into(), v.into())),
    );
    if std::env::args().nth(1).as_deref() == Some("--service")
        && unsafe { hbb_common::libc::geteuid() } == 0
    {
        std::thread::spawn(publish_id);
    }
    config::HARD_SETTINGS.write().unwrap().extend(
        [
            ("conn-type", "incoming"),
            ("disable-settings", "Y"),
            ("disable-account", "Y"),
            ("disable-ab", "Y"),
            ("disable-tcp-listen", "Y"),
            ("disable-installation", "Y"),
        ]
        .map(|(k, v)| (k.into(), v.into())),
    );
    // The documented local trigger (docs/crosswall-support.md): no secret on the command line,
    // and the code appears only on this desktop.
    if args.first().map(String::as_str) == Some("--request-support") {
        std::process::exit(pairing::request_from_cli());
    }
}

#[path = "crosswall_pairing.rs"]
pub mod pairing;

fn valid_id(id: &str) -> bool {
    (6..=20).contains(&id.len()) && id.bytes().all(|b| b.is_ascii_digit())
}

// The device agent reads the support ID here and never runs this binary: `--get-id` answers
// for the caller's own uid. systemd owns the directory (RuntimeDirectory=, 0755 root) and
// removes it when the service stops. The ID is a routing hint, never an access grant.
#[cfg(target_os = "linux")]
fn publish_id() {
    use std::{
        fs,
        io::Write,
        os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt},
    };
    const DIR: &str = "/run/crosswall-support";
    let mut last = String::new();
    loop {
        // Never generate here: the ID belongs to the server that registers it.
        let id = config::Config::get_id_or(String::new());
        let dir_ok = fs::symlink_metadata(DIR)
            .is_ok_and(|m| m.is_dir() && m.uid() == 0 && m.mode() & 0o022 == 0);
        if id != last && valid_id(&id) && dir_ok {
            let tmp = format!("{DIR}/.id.tmp");
            let _ = fs::remove_file(&tmp);
            let written = fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .mode(0o644)
                .custom_flags(hbb_common::libc::O_NOFOLLOW)
                .open(&tmp)
                .and_then(|mut f| {
                    f.set_permissions(fs::Permissions::from_mode(0o644))?;
                    f.write_all(format!("{id}\n").as_bytes())?;
                    f.sync_all()
                })
                .and_then(|_| fs::rename(&tmp, format!("{DIR}/id")));
            match written {
                Ok(()) => last = id,
                Err(err) => log::warn!("Failed to publish the support ID: {err}"),
            }
        }
        std::thread::sleep(Duration::from_secs(5));
    }
}

pub fn relay_allowed(server: &str, secure: bool) -> bool {
    !enabled() || (secure && server == format!("{HOST}:21117"))
}

fn unlocked(props: &str, uid: u32) -> bool {
    let has = |field: &str| props.lines().any(|line| line == field);
    uid != 0
        && has(&format!("User={uid}"))
        && has("Active=yes")
        && has("Remote=no")
        && has("LockedHint=no")
        && has("Class=user")
        && (has("Type=wayland") || has("Type=x11"))
}

#[cfg(target_os = "linux")]
async fn desktop() -> Option<String> {
    async fn query(args: &[&str]) -> Option<String> {
        let out = tokio::process::Command::new("/usr/bin/loginctl")
            .args(args)
            .env_clear()
            .kill_on_drop(true)
            .output()
            .await
            .ok()?;
        if !out.status.success() {
            return None;
        }
        String::from_utf8(out.stdout).ok()
    }
    let sid = query(&["show-seat", "seat0", "-p", "ActiveSession", "--value"]).await?;
    let sid = sid.trim();
    if sid.is_empty() || !sid.bytes().all(|b| b.is_ascii_alphanumeric()) {
        return None;
    }
    let props = query(&[
        "show-session",
        sid,
        "-p",
        "User",
        "-p",
        "Active",
        "-p",
        "Remote",
        "-p",
        "LockedHint",
        "-p",
        "Class",
        "-p",
        "Type",
    ])
    .await?;
    let uid = unsafe { hbb_common::libc::geteuid() };
    unlocked(&props, uid).then(|| sid.to_owned())
}

// The guard covers the pending prompt too: a current controller must not be able to
// approve another connection. No reconnect grace, unattended mode or ticket fallback.
pub struct Attended {
    _slot: tokio::sync::SemaphorePermit<'static>,
    session: String,
}

impl Attended {
    pub async fn reserve() -> Option<Self> {
        static SLOT: tokio::sync::Semaphore = tokio::sync::Semaphore::const_new(1);
        let slot = SLOT.try_acquire().ok()?;
        Some(Self {
            _slot: slot,
            session: Self::active().await?,
        })
    }

    async fn active() -> Option<String> {
        #[cfg(target_os = "linux")]
        return tokio::time::timeout(Duration::from_secs(1), desktop())
            .await
            .ok()
            .flatten();
        #[cfg(not(target_os = "linux"))]
        None
    }

    /// The active local desktop session of this process's user, if one is eligible now.
    pub async fn active_session() -> Option<String> {
        Self::active().await
    }

    pub async fn present(&self) -> bool {
        Self::active().await.as_ref() == Some(&self.session)
    }

    /// Checks presence every 500 ms on its own task. On loss it tells the connection to close; if
    /// the connection loop has not taken that a second later (stalled in a send), it ends this
    /// server process at once, which the service restarts without any grant. `_exit`, not `exit`:
    /// exit-time destructors in a busy multi-threaded process can abort.
    pub fn watch(&self) -> (Watchdog, tokio::sync::oneshot::Receiver<()>) {
        let session = self.session.clone();
        let (tx, rx) = tokio::sync::oneshot::channel();
        let closing = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
        let taken = closing.clone();
        let task = tokio::spawn(async move {
            let mut tick = tokio::time::interval(Duration::from_millis(500));
            loop {
                tick.tick().await;
                if Self::active().await.as_ref() != Some(&session) {
                    break;
                }
            }
            let _ = tx.send(());
            tokio::time::sleep(Duration::from_secs(1)).await;
            if !taken.load(std::sync::atomic::Ordering::Acquire) {
                log::warn!("Attended support ended but the connection loop is stalled; exiting");
                unsafe { hbb_common::libc::_exit(0) };
            }
        });
        (Watchdog { task, closing }, rx)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn attended_only() {
        let options = settings("support.invalid", "example".into());
        assert_eq!(options["approve-mode"], "click");
        assert_eq!(options["verification-method"], "use-temporary-password");
        assert_eq!(options["relay-server"], "support.invalid:21117");
        assert_eq!(options["allow-drm-capture"], "Y");
        for k in [
            "direct-server",
            "allow-logon-screen-password",
            "enable-terminal",
            "enable-tunnel",
            "enable-clipboard",
            "enable-file-transfer",
            "allow-remote-config-modification",
        ] {
            assert_eq!(options[k], "N");
        }
        assert!(allowed_args(&["--get-id".into()]));
        assert!(allowed_args(&["--request-support".into()]));
        assert!(!service_only(&["--request-support".into()]));
        for flag in [
            "--password",
            "--config",
            "--option",
            "--connect",
            "--import-config",
            "--update",
        ] {
            assert!(!allowed_args(&[flag.into(), "value".into()]));
        }
    }

    #[test]
    fn helpers_run_only_in_the_service_cgroup() {
        let service = "0::/system.slice/crosswall-support.service\n";
        assert!(in_service_cgroup(service));
        assert!(in_service_cgroup("0::/system.slice/crosswall-support.service/sub\n"));
        for other in [
            "0::/user.slice/user-1000.slice/session-3.scope\n",
            "0::/system.slice/rustdesk.service\n",
            "0::/system.slice/crosswall-support.service.bak\n",
            "0::/user.slice/user-1000.slice/user@1000.service/app.slice/crosswall-support.service\n",
            "",
        ] {
            assert!(!in_service_cgroup(other), "{other}");
        }
        for flag in ["--service", "--server", "--cm", "--wayland-display-probe"] {
            assert!(service_only(&[flag.into()]));
        }
        for flag in ["--tray", "--get-id", "--version"] {
            assert!(!service_only(&[flag.into()]));
        }
        assert!(!service_only(&[]));
    }

    #[test]
    fn published_id_is_digits_only() {
        assert!(valid_id("123456789"));
        for id in ["", "12345", "123456789012345678901", "12345678a", "123 456 789", "123456789\n"] {
            assert!(!valid_id(id));
        }
    }

    #[test]
    fn pin_is_exact() {
        let key = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
        assert!(valid_pin(key, &hex::encode(Sha256::digest([0; 32]))));
        assert!(!valid_pin(key, &hex::encode(Sha256::digest([1; 32]))));
        assert!(!valid_pin("", &hex::encode(Sha256::digest([]))));
    }

    #[test]
    fn only_an_unlocked_local_user_desktop() {
        let props = "User=1000\nActive=yes\nRemote=no\nLockedHint=no\nClass=user\nType=wayland\n";
        assert!(unlocked(props, 1000));
        assert!(!unlocked(props, 1001));
        for field in props.lines() {
            assert!(!unlocked(&props.replace(field, ""), 1000));
        }
    }
}
