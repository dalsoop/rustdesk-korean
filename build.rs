#[cfg(windows)]
fn build_windows() {
    let file = "src/platform/windows.cc";
    let file2 = "src/platform/windows_delete_test_cert.cc";
    let mut build = cc::Build::new();
    if !cfg!(feature = "flutter") {
        build.cpp(true).std("c++17").define("RUSTDESK_SCITER", None);
        println!("cargo:rerun-if-changed=flutter/windows/runner/service_control.h");
    }
    build.file(file).file(file2).compile("windows");
    println!("cargo:rustc-link-lib=WtsApi32");
    println!("cargo:rerun-if-changed={}", file);
    println!("cargo:rerun-if-changed={}", file2);
}

#[cfg(target_os = "macos")]
fn build_mac() {
    let file = "src/platform/macos.mm";
    let mut b = cc::Build::new();
    if let Ok(os_version::OsVersion::MacOS(v)) = os_version::detect() {
        let v = v.version;
        if v.contains("10.14") {
            b.flag("-DNO_InputMonitoringAuthStatus=1");
        }
    }
    b.flag("-std=c++17").file(file).compile("macos");
    println!("cargo:rerun-if-changed={}", file);
}

#[cfg(all(windows, feature = "inline"))]
fn build_manifest() {
    use std::io::Write;
    if std::env::var("PROFILE").unwrap() == "release" {
        let mut res = winres::WindowsResource::new();
        res.set_icon("res/icon.ico")
            .set_language(winapi::um::winnt::MAKELANGID(
                winapi::um::winnt::LANG_ENGLISH,
                winapi::um::winnt::SUBLANG_ENGLISH_US,
            ))
            .set_manifest_file("res/manifest.xml");
        match res.compile() {
            Err(e) => {
                write!(std::io::stderr(), "{}", e).unwrap();
                std::process::exit(1);
            }
            Ok(_) => {}
        }
    }
}

// bionic only exports getifaddrs()/freeifaddrs() from API 24, while the jniLibs
// are built against the API 21 sysroot (flutter/ndk_*.sh). webrtc-util calls
// them, so without this the android link fails on undefined symbols.
fn build_android_ifaddrs() {
    let file = "src/platform/android_ifaddrs.c";
    cc::Build::new().file(file).compile("android_ifaddrs");
    println!("cargo:rerun-if-changed={}", file);
}

fn install_android_deps() {
    let target_os = std::env::var("CARGO_CFG_TARGET_OS").unwrap();
    if target_os != "android" {
        return;
    }
    let mut target_arch = std::env::var("CARGO_CFG_TARGET_ARCH").unwrap();
    if target_arch == "x86_64" {
        target_arch = "x64".to_owned();
    } else if target_arch == "x86" {
        target_arch = "x86".to_owned();
    } else if target_arch == "aarch64" {
        target_arch = "arm64".to_owned();
    } else {
        target_arch = "arm".to_owned();
    }
    let target = format!("{}-android", target_arch);
    let vcpkg_root = std::env::var("VCPKG_ROOT").unwrap();
    let mut path: std::path::PathBuf = vcpkg_root.into();
    if let Ok(vcpkg_root) = std::env::var("VCPKG_INSTALLED_ROOT") {
        path = vcpkg_root.into();
    } else {
        path.push("installed");
    }
    path.push(target);
    println!(
        "cargo:rustc-link-search={}",
        path.join("lib").to_str().unwrap()
    );
    println!("cargo:rustc-link-lib=ndk_compat");
    println!("cargo:rustc-link-lib=c++");
    println!("cargo:rustc-link-lib=OpenSLES");
}

#[path = "src/fork_update.rs"]
mod fork_update;

// Korean fork: the fork release number for update checks comes from the
// flutter/pubspec.yaml build number, the one place each release bumps.
fn emit_ko_release() {
    let pubspec = "flutter/pubspec.yaml";
    let ko = std::fs::read_to_string(pubspec)
        .ok()
        .and_then(|s| fork_update::ko_release_from_pubspec(&s));
    if let Some(ko) = ko {
        println!("cargo:rustc-env=RUSTDESK_KO_RELEASE={}", ko);
    }
    println!("cargo:rerun-if-changed={}", pubspec);
    println!("cargo:rerun-if-changed=src/fork_update.rs");
}

// Korean fork: `RUSTDESK_FLAVOR=public` builds the "RustDesk Public" app, see src/public_flavor.rs.
fn emit_flavor() {
    let flavor = std::env::var("RUSTDESK_FLAVOR").unwrap_or_default();
    if flavor == "crosswall" {
        assert_eq!(std::env::var("CARGO_CFG_TARGET_OS").as_deref(), Ok("linux"));
        assert_eq!(std::env::var("CARGO_CFG_TARGET_ARCH").as_deref(), Ok("x86_64"));
        assert!(std::env::var_os("CARGO_FEATURE_FLUTTER").is_some());
        assert!(std::env::var_os("CARGO_FEATURE_DRM").is_some());
        let host = std::env::var("CROSSWALL_RD_HOST").unwrap_or_default();
        let pin = std::env::var("CROSSWALL_RD_SHA256").unwrap_or_default();
        assert!(host.contains('.') && host.split('.').all(|part| !part.is_empty()
            && part.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')));
        assert!(pin.len() == 64 && pin.bytes().all(|b| b.is_ascii_hexdigit()));
    }
    println!("cargo:rerun-if-env-changed=CROSSWALL_RD_HOST");
    println!("cargo:rerun-if-env-changed=CROSSWALL_RD_SHA256");
    println!("cargo:rustc-env=RUSTDESK_BUILD_FLAVOR={}", flavor);
    println!("cargo:rerun-if-env-changed=RUSTDESK_FLAVOR");
}

// Korean fork: with SOURCE_DATE_EPOCH set (reproducible builds, res/crosswall/recipe) the build date
// written by gen_version is that time in UTC, not this machine's clock, so a rebuild is identical.
fn emit_reproducible_build_date() {
    println!("cargo:rerun-if-env-changed=SOURCE_DATE_EPOCH");
    let Ok(epoch) = std::env::var("SOURCE_DATE_EPOCH") else {
        return;
    };
    let date = epoch
        .trim()
        .parse()
        .ok()
        .and_then(|secs| hbb_common::chrono::DateTime::from_timestamp(secs, 0))
        .expect("SOURCE_DATE_EPOCH must be seconds since 1970");
    let path = "./src/version.rs";
    let stamp = date.format("%Y-%m-%d %H:%M");
    let version: String = std::fs::read_to_string(path)
        .unwrap()
        .lines()
        .map(|line| {
            if line.starts_with("pub const BUILD_DATE: &str = ") {
                format!("pub const BUILD_DATE: &str = \"{stamp}\";\n")
            } else {
                format!("{line}\n")
            }
        })
        .collect();
    std::fs::write(path, version).unwrap();
}

fn main() {
    hbb_common::gen_version();
    emit_reproducible_build_date();
    emit_ko_release();
    emit_flavor();
    install_android_deps();
    #[cfg(all(windows, feature = "inline"))]
    build_manifest();
    #[cfg(windows)]
    build_windows();
    let target_os = std::env::var("CARGO_CFG_TARGET_OS").unwrap();
    if target_os == "macos" {
        #[cfg(target_os = "macos")]
        build_mac();
        println!("cargo:rustc-link-lib=framework=ApplicationServices");
    }
    if target_os == "android" {
        build_android_ifaddrs();
    }
    println!("cargo:rerun-if-changed=build.rs");
}
