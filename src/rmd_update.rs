//! Automatic updates of the installed app. The computer takes a new installer only when a manifest signed with
//! the release key says so; the private key is on the publisher's own computer, never on the server. Without a
//! public key in the build, updates are off.

use hbb_common::{
    anyhow::{anyhow, bail},
    sodiumoxide::crypto::sign,
    ResultType,
};
use serde_derive::Deserialize;
use sha2::{Digest, Sha256};

/// Base64 of the 32 byte Ed25519 public key; written by `scripts/rmd-update-key.ps1`.
const PUBLIC_KEY: &str = include_str!("../res/rmd-update-public-key.txt");
/// Signed together with the manifest, so a signature made for something else is never accepted.
const SIGNATURE_CONTEXT: &[u8] = b"rmd-update-v1\n";
const PRODUCT: &str = "rmd_nexon";
const MAX_INSTALLER_BYTES: u64 = 300 * 1024 * 1024;

/// What `update.json` holds: the manifest as signed bytes and the signature over them, both base64.
#[derive(Deserialize)]
struct Envelope {
    manifest: String,
    signature: String,
}

#[derive(Deserialize)]
struct Manifest {
    product: String,
    version: String,
    file: String,
    sha256: String,
    size: u64,
    /// Not empty: only these device IDs take this release (try it on a few computers first).
    #[serde(default)]
    only_ids: Vec<String>,
}

#[derive(Debug)]
pub struct Release {
    pub version: String,
    pub file: String,
    sha256: String,
    size: u64,
}

fn public_key(encoded: &str) -> Option<sign::PublicKey> {
    sign::PublicKey::from_slice(&crate::decode64(encoded.trim()).ok()?)
}

fn plain_installer_name(name: &str) -> bool {
    name.ends_with(".msi")
        && !name.starts_with('.')
        && name.len() <= 100
        && name
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '_'))
}

/// An error for anything that is not correctly signed and well formed; None when there is nothing to install
/// for this computer.
pub fn read_manifest(
    envelope: &str,
    key: &sign::PublicKey,
    current_version: &str,
    my_id: &str,
) -> ResultType<Option<Release>> {
    let envelope: Envelope = serde_json::from_str(envelope)?;
    let manifest = crate::decode64(&envelope.manifest)?;
    // sodium's combined form: signature followed by the signed message.
    let mut signed = crate::decode64(&envelope.signature)?;
    if signed.len() != 64 {
        bail!("the signature has the wrong length");
    }
    signed.extend_from_slice(SIGNATURE_CONTEXT);
    signed.extend_from_slice(&manifest);
    sign::verify(&signed, key).map_err(|_| anyhow!("the update signature does not match"))?;

    let m: Manifest = serde_json::from_slice(&manifest)?;
    if m.product != PRODUCT {
        bail!("the update is for another product");
    }
    if !plain_installer_name(&m.file) || m.size == 0 || m.size > MAX_INSTALLER_BYTES {
        bail!("the update manifest has an unusable file name or size");
    }
    // Strictly newer: an older signed release cannot be offered again.
    if hbb_common::get_version_number(&m.version) <= hbb_common::get_version_number(current_version) {
        return Ok(None);
    }
    if !m.only_ids.is_empty() && !m.only_ids.iter().any(|id| id == my_id) {
        return Ok(None);
    }
    Ok(Some(Release {
        version: m.version,
        file: m.file,
        sha256: m.sha256.to_ascii_lowercase(),
        size: m.size,
    }))
}

/// The version of the last installation attempt, from the "<version>:<count>" note kept across the restart.
fn attempted_version(note: &str) -> Option<&str> {
    note.rsplit_once(':').map(|(version, _)| version)
}

/// Whether the installer shows its progress window. A computer someone works on shows it; a Windows Server
/// installs without showing anything. The setting `rmd-update-silent` ("Y" or "N") overrides that, and the
/// button in the settings always shows it, because someone is watching.
pub fn show_progress(silent_setting: &str, windows_server: bool, manual: bool) -> bool {
    manual
        || match silent_setting {
            "Y" => false,
            "N" => true,
            _ => !windows_server,
        }
}

/// Arguments after the installer path. Neither mode may let the MSI start the app or the tray icon: that would
/// run them with the rights of the service.
fn installer_arguments(visible: bool) -> [&'static str; 4] {
    [
        if visible { "/passive" } else { "/qn" },
        "/norestart",
        "LAUNCH_TRAY_APP=N",
        "LAUNCH_APP_AFTER_INSTALL=N",
    ]
}

/// A window is only reopened right after the installation that closed it.
const REOPEN_WITHIN_SECONDS: u64 = 10 * 60;

/// "<unix time>:<session>,<session>" for the windows that are open now; empty when there are none.
fn reopen_note(now: u64, sessions: &[u32]) -> String {
    if sessions.is_empty() {
        return String::new();
    }
    let list: Vec<String> = sessions.iter().map(u32::to_string).collect();
    format!("{now}:{}", list.join(","))
}

fn reopen_sessions(note: &str, now: u64) -> Vec<u32> {
    let Some((since, list)) = note.split_once(':') else {
        return Vec::new();
    };
    match since.parse::<u64>() {
        Ok(since) if now >= since && now - since <= REOPEN_WITHIN_SECONDS => {
            list.split(',').filter_map(|s| s.parse().ok()).collect()
        }
        _ => Vec::new(),
    }
}

pub fn check_installer(release: &Release, bytes: &[u8]) -> ResultType<()> {
    if bytes.len() as u64 != release.size {
        bail!("the downloaded installer has the wrong size");
    }
    let digest: String = Sha256::digest(bytes)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect();
    if digest != release.sha256 {
        bail!("the downloaded installer does not match the signed checksum");
    }
    Ok(())
}

#[cfg(target_os = "windows")]
mod run {
    use super::*;
    use crate::hbbs_http::create_http_client_with_url;
    use hbb_common::{config::Config, log};
    use std::{
        os::windows::process::CommandExt,
        path::PathBuf,
        process::Command,
        sync::{Mutex, TryLockError},
    };

    const BASE_URL: &str = "https://rmd.nexonsolutions.be/mgmt/downloads/";
    /// "N" switches updates off on this computer.
    const OPTION_ENABLED: &str = "enable-rmd-auto-update";
    const OPTION_SILENT: &str = "rmd-update-silent";
    const OPTION_ATTEMPT: &str = "rmd-update-attempt";
    /// Which main windows were on screen when the installation started.
    const OPTION_REOPEN: &str = "rmd-update-reopen";
    /// An installation that keeps failing is not repeated forever.
    const MAX_ATTEMPTS: u32 = 3;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    /// One check at a time: the timer and the button in the settings share the installer file.
    static CHECKING: Mutex<()> = Mutex::new(());

    /// Looks for a newer signed release and installs it. `manual` is the button in the settings: it also works
    /// when automatic updates are off or earlier attempts failed. It never relaxes the signature, the version or
    /// the device list, and never cuts off a connection.
    ///
    /// Returns what happened, for the settings page: "installing:<version>", "latest", "busy", "running",
    /// "disabled" or "unavailable".
    pub fn check_and_install(idle: fn() -> bool, manual: bool) -> ResultType<String> {
        let done = |status: &str| Ok(status.to_owned());
        let _checking = match CHECKING.try_lock() {
            Ok(guard) => guard,
            Err(TryLockError::Poisoned(e)) => e.into_inner(),
            Err(TryLockError::WouldBlock) => return done("running"),
        };
        if !manual
            && !hbb_common::config::option2bool(OPTION_ENABLED, &Config::get_option(OPTION_ENABLED))
        {
            return done("disabled");
        }
        let Some(key) = public_key(PUBLIC_KEY) else {
            log::debug!("RMD update: this build has no release key");
            return done("unavailable");
        };
        if !crate::platform::rmd_is_msi_installed() {
            return done("unavailable");
        }
        if !idle() {
            return done("busy");
        }
        let manifest_url = format!("{BASE_URL}update.json");
        let response = create_http_client_with_url(&manifest_url)
            .get(&manifest_url)
            .send()?;
        if response.status().as_u16() == 404 {
            return done("latest");
        }
        if !response.status().is_success() {
            bail!("RMD update: manifest HTTP {}", response.status());
        }
        let Some(release) = read_manifest(&response.text()?, &key, crate::VERSION, &Config::get_id())?
        else {
            return done("latest");
        };
        let attempts = attempts_for(&release.version);
        if attempts >= MAX_ATTEMPTS && !manual {
            log::warn!("RMD update: giving up on version {}", release.version);
            return done("disabled");
        }

        let url = format!("{BASE_URL}{}", release.file);
        let response = create_http_client_with_url(&url)
            .get(&url)
            .timeout(std::time::Duration::from_secs(600))
            .send()?;
        if !response.status().is_success() {
            bail!("RMD update: installer HTTP {}", response.status());
        }
        let bytes = response.bytes()?;
        check_installer(&release, &bytes)?;

        // Under Program Files only administrators can write, so the checked file cannot be swapped.
        let dir = PathBuf::from(std::env::var("ProgramFiles")?).join("rmd_nexon_update");
        std::fs::create_dir_all(&dir)?;
        let installer = dir.join(format!("rmd_nexon-{}.msi", release.version.replace(|c: char| !c.is_ascii_digit() && c != '.', "")));
        std::fs::write(&installer, &bytes)?;

        // Never cut off a running session; the next check tries again.
        if !idle() {
            return done("busy");
        }
        Config::set_option(
            OPTION_ATTEMPT.to_owned(),
            format!("{}:{}", release.version, attempts + 1),
        );
        Config::set_option(
            OPTION_REOPEN.to_owned(),
            reopen_note(
                unix_time(),
                &crate::platform::rmd_visible_main_window_sessions(),
            ),
        );
        let msiexec = PathBuf::from(std::env::var("SystemRoot")?).join("System32\\msiexec.exe");
        log::info!("RMD update: installing version {}", release.version);
        Command::new(msiexec)
            .arg("/i")
            .arg(&installer)
            .args(installer_arguments(show_progress(
                &Config::get_option(OPTION_SILENT),
                crate::platform::rmd_is_windows_server(),
                manual,
            )))
            .arg("/l*v")
            .arg(dir.join("install.log"))
            .current_dir(&dir)
            .creation_flags(CREATE_NO_WINDOW)
            .spawn()?;
        Ok(format!("installing:{}", release.version))
    }

    /// Run when the service starts. A silent update closes the icon next to the clock and does not bring it
    /// back; this starts it again as the signed-in user. After a failed attempt the note stays, so the number
    /// of attempts keeps counting.
    pub fn restore_tray_after_update() {
        let note = Config::get_option(OPTION_ATTEMPT);
        let Some(version) = attempted_version(&note) else {
            return;
        };
        if version == crate::VERSION {
            Config::set_option(OPTION_ATTEMPT.to_owned(), String::new());
        }
        if Config::get_option("stop-service") == "Y" {
            return;
        }
        // A second icon exits by itself, so there is no need to look for a running one first.
        if let Err(e) = crate::platform::run_as_user(vec!["--tray"]) {
            log::warn!("RMD update: the tray icon was not started: {}", e);
        }
    }

    /// Run when the service starts: opens the main window again where the update closed it. Nothing appears on
    /// a computer where the window was not on screen.
    pub fn restore_window_after_update() {
        let note = Config::get_option(OPTION_REOPEN);
        if note.is_empty() {
            return;
        }
        Config::set_option(OPTION_REOPEN.to_owned(), String::new());
        let sessions = reopen_sessions(&note, unix_time());
        if sessions.is_empty() {
            return;
        }
        let Ok(exe) = std::env::current_exe() else {
            return;
        };
        // The icon next to the clock starts first.
        std::thread::sleep(std::time::Duration::from_secs(2));
        for session in sessions {
            if let Err(e) = crate::platform::run_exe_in_session(
                &exe.to_string_lossy(),
                Vec::new(),
                session,
                true,
            ) {
                log::warn!("RMD update: the window was not reopened: {}", e);
            }
        }
    }

    fn unix_time() -> u64 {
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |d| d.as_secs())
    }

    fn attempts_for(version: &str) -> u32 {
        match Config::get_option(OPTION_ATTEMPT).rsplit_once(':') {
            Some((v, n)) if v == version => n.parse().unwrap_or(0),
            _ => 0,
        }
    }
}

#[cfg(target_os = "windows")]
pub use run::{check_and_install, restore_tray_after_update, restore_window_after_update};

#[cfg(test)]
mod tests {
    use super::*;

    // Made with `scripts/rmd-sign-update.js` and a key that exists only for this test.
    const VECTOR: &str = include_str!("../res/testdata/rmd-update-vector.json");
    const OTHER_ID: &str = "999999999";

    #[derive(Deserialize)]
    struct Vector {
        public_key: String,
        installer: String,
        for_everyone: serde_json::Value,
        for_one_id: serde_json::Value,
    }

    fn vector() -> (Vector, sign::PublicKey) {
        let v: Vector = serde_json::from_str(VECTOR).unwrap();
        let key = public_key(&v.public_key).unwrap();
        (v, key)
    }

    #[test]
    fn accepts_a_newer_signed_release_and_its_installer() {
        let (v, key) = vector();
        let release = read_manifest(&v.for_everyone.to_string(), &key, "1.4.7", OTHER_ID)
            .unwrap()
            .unwrap();
        assert_eq!(release.version, "9.0.1");
        assert_eq!(release.file, "rmdnexon-setup-9.0.1.msi");
        check_installer(&release, v.installer.as_bytes()).unwrap();
        let mut changed = v.installer.into_bytes();
        changed[0] ^= 1;
        assert!(check_installer(&release, &changed).is_err());
        changed.push(0);
        assert!(check_installer(&release, &changed).is_err());
    }

    #[test]
    fn refuses_equal_and_older_versions() {
        let (v, key) = vector();
        let envelope = v.for_everyone.to_string();
        for current in ["9.0.1", "9.0.2", "10.0.0"] {
            assert!(read_manifest(&envelope, &key, current, OTHER_ID).unwrap().is_none());
        }
    }

    #[test]
    fn limits_a_release_to_the_listed_computers() {
        let (v, key) = vector();
        let envelope = v.for_one_id.to_string();
        assert!(read_manifest(&envelope, &key, "1.4.7", OTHER_ID).unwrap().is_none());
        assert!(read_manifest(&envelope, &key, "1.4.7", "123456789").unwrap().is_some());
    }

    #[test]
    fn reads_the_version_of_the_last_attempt() {
        assert_eq!(attempted_version("1.4.12:1"), Some("1.4.12"));
        assert_eq!(attempted_version(""), None);
    }

    #[test]
    fn reopens_only_what_was_open_just_before_the_update() {
        assert_eq!(reopen_note(1000, &[]), "");
        let note = reopen_note(1000, &[1, 3]);
        assert_eq!(reopen_sessions(&note, 1030), vec![1, 3]);
        assert!(reopen_sessions(&note, 1000 + REOPEN_WITHIN_SECONDS + 1).is_empty());
        assert!(reopen_sessions(&note, 999).is_empty());
        assert!(reopen_sessions("", 1000).is_empty());
    }

    #[test]
    fn shows_progress_on_workstations_and_not_on_servers() {
        assert!(show_progress("", false, false));
        assert!(!show_progress("", true, false));
        assert!(show_progress("N", true, false));
        assert!(!show_progress("Y", false, false));
        assert!(show_progress("Y", true, true));
    }

    #[test]
    fn never_lets_the_installer_start_the_app() {
        for visible in [true, false] {
            let args = installer_arguments(visible);
            assert!(args.contains(&"LAUNCH_APP_AFTER_INSTALL=N"));
            assert!(args.contains(&"LAUNCH_TRAY_APP=N"));
            assert_eq!(args[0] == "/passive", visible);
        }
    }

    #[test]
    fn refuses_anything_not_signed_by_the_release_key() {
        let (v, key) = vector();
        let (other_key, _) = sign::gen_keypair();
        assert!(read_manifest(&v.for_everyone.to_string(), &other_key, "1.4.7", OTHER_ID).is_err());
        // The manifest of one release with the signature of another.
        let mut mixed = v.for_everyone.clone();
        mixed["manifest"] = v.for_one_id["manifest"].clone();
        assert!(read_manifest(&mixed.to_string(), &key, "1.4.7", OTHER_ID).is_err());
        assert!(read_manifest("{}", &key, "1.4.7", OTHER_ID).is_err());
        assert!(public_key("").is_none());
    }
}
