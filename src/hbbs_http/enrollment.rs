//! Enrollment of a computer installed with the installer of one customer: register this device (ID, uuid and a
//! new permanent password) with the management API (`POST /api/devices/enroll`) while the option
//! `enrollment-token` holds an installation code.

use std::{
    sync::Mutex,
    time::{Duration, Instant},
};

use hbb_common::{
    config::{self, keys, Config},
    log,
};
use serde_json::{json, Value};

use super::create_http_client_with_url;

/// Length and characters of an installation code, the same as in the portal.
const INSTALL_CODE_LENGTH: usize = 26;
const INSTALL_CODE_MARKER: &str = "-code-";
/// A refused or unreachable portal is asked again after this long, not at every heartbeat.
const RETRY_AFTER: Duration = Duration::from_secs(60);

static LAST_ATTEMPT: Mutex<Option<Instant>> = Mutex::new(None);

/// The portal puts the code in the name of the installer, e.g. `rmdnexon-setup-code-ABC….msi`.
pub fn install_code_from_file_name(path: &str) -> Option<String> {
    let name = path.rsplit(|c| c == '\\' || c == '/').next()?.to_ascii_lowercase();
    let start = name.rfind(INSTALL_CODE_MARKER)? + INSTALL_CODE_MARKER.len();
    let code: String = name[start..]
        .chars()
        .take_while(|c| c.is_ascii_alphanumeric())
        .collect::<String>()
        .to_ascii_uppercase();
    let allowed = |c: char| matches!(c, 'A'..='H' | 'J'..='N' | 'P'..='Z' | '2'..='9');
    (code.len() == INSTALL_CODE_LENGTH && code.chars().all(allowed)).then_some(code)
}

/// Run by the installer: hands the code to the service, which may still be starting.
#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub fn enroll_from_installer(installer_path: &str) {
    let Some(code) = install_code_from_file_name(installer_path) else {
        log::info!("RMD enrollment: no installation code in the installer name");
        return;
    };
    for _ in 0..90 {
        match crate::ipc::rmd_set_option_in_service(keys::OPTION_ENROLLMENT_TOKEN, &code) {
            Ok(()) => {
                log::info!("RMD enrollment: installation code handed to the service");
                return;
            }
            Err(e) => log::debug!("RMD enrollment: service not ready: {}", e),
        }
        std::thread::sleep(Duration::from_secs(1));
    }
    log::error!("RMD enrollment: the service did not accept the installation code");
}

#[cfg(not(any(target_os = "ios")))]
fn apply_rustdesk_config_from_enroll_response_body(body: &str) {
    let v: Value = match serde_json::from_str(body) {
        Ok(x) => x,
        Err(_) => return,
    };
    let Some(cfg) = v.get("rustdeskConfig").and_then(|x| x.as_object()) else {
        return;
    };
    if let Some(s) = cfg.get("rendezvousHost").and_then(|x| x.as_str()) {
        let t = s.trim();
        if !t.is_empty() {
            Config::set_option(keys::OPTION_CUSTOM_RENDEZVOUS_SERVER.to_string(), t.to_string());
        }
    }
    if let Some(s) = cfg.get("relayHost").and_then(|x| x.as_str()) {
        let t = s.trim();
        if !t.is_empty() {
            Config::set_option(keys::OPTION_RELAY_SERVER.to_string(), t.to_string());
        }
    }
    if let Some(s) = cfg.get("apiServer").and_then(|x| x.as_str()) {
        let t = s.trim();
        if !t.is_empty() {
            Config::set_option(keys::OPTION_API_SERVER.to_string(), t.to_string());
        }
    }
    if let Some(s) = cfg.get("publicKey").and_then(|x| x.as_str()) {
        let t = s.trim();
        if !t.is_empty() {
            Config::set_option(keys::OPTION_KEY.to_string(), t.to_string());
        }
    }
}

#[cfg(not(any(target_os = "ios")))]
fn fleet_enrollment_base_url() -> String {
    let fleet = Config::get_option(keys::OPTION_FLEET_API_BASE);
    let base = if fleet.trim().is_empty() {
        crate::common::get_api_server(
            Config::get_option(keys::OPTION_API_SERVER),
            Config::get_option(keys::OPTION_CUSTOM_RENDEZVOUS_SERVER),
        )
    } else {
        fleet
    };
    base.trim_end_matches('/').to_string()
}

#[cfg(not(any(target_os = "ios")))]
pub fn maybe_enroll_after_heartbeat() {
    let token = Config::get_option(keys::OPTION_ENROLLMENT_TOKEN);
    if token.trim().is_empty() {
        return;
    }
    if config::Config::is_disable_change_permanent_password() {
        log::warn!("RMD enrollment: changing the permanent password is disabled in this build");
        return;
    }
    {
        let mut last = LAST_ATTEMPT.lock().unwrap();
        if last.map_or(false, |at| at.elapsed() < RETRY_AFTER) {
            return;
        }
        *last = Some(Instant::now());
    }
    let base = fleet_enrollment_base_url();
    if base.is_empty() || crate::common::is_public(&base) {
        return;
    }
    let url = format!("{}/api/devices/enroll", base);
    let id = Config::get_id();
    // A new password for every enrollment; it is only set here after the portal has stored it.
    let password = Config::get_auto_password(32);
    let mut body = json!({
        "id": id,
        "uuid": crate::encode64(hbb_common::get_uuid()),
        "permanentPasswordPlain": password,
        "os": std::env::consts::OS,
        "hostname": crate::whoami_hostname(),
    });
    crate::hbbs_http::sync::attach_device_secret(&mut body);
    let client = create_http_client_with_url(&url);
    let req = client
        .post(&url)
        .header("X-Enrollment-Token", token.trim())
        .json(&body);
    let resp = match req.send() {
        Ok(r) => r,
        Err(e) => {
            log::warn!("RMD enrollment request failed: {}", e);
            return;
        }
    };
    let status = resp.status();
    let txt = match resp.text() {
        Ok(t) => t,
        Err(e) => {
            log::warn!("RMD enrollment read body: {}", e);
            return;
        }
    };
    if !status.is_success() {
        log::warn!("RMD enrollment HTTP {}: {}", status, txt);
        return;
    }
    Config::set_permanent_password(&password);
    apply_rustdesk_config_from_enroll_response_body(&txt);
    let mut opts = Config::get_options();
    opts.remove(keys::OPTION_ENROLLMENT_TOKEN);
    Config::set_options(opts);
    log::info!("RMD enrollment completed for device {}", id);
}

#[cfg(any(target_os = "ios"))]
pub fn maybe_enroll_after_heartbeat() {}

#[cfg(test)]
mod tests {
    use super::install_code_from_file_name as code;

    const CODE: &str = "ABCDEFGHJKLMNPQRSTUVWXYZ23";

    #[test]
    fn reads_the_code_from_the_installer_name() {
        let path = format!("C:\\Users\\a\\Downloads\\rmdnexon-setup-code-{CODE}.msi");
        assert_eq!(code(&path).as_deref(), Some(CODE));
        assert_eq!(code(&format!("setup-code-{} (1).msi", CODE.to_lowercase())).as_deref(), Some(CODE));
    }

    #[test]
    fn ignores_names_without_a_complete_code() {
        assert_eq!(code("rmdnexon-setup-x64.msi"), None);
        assert_eq!(code("setup-code-ABC.msi"), None);
        assert_eq!(code(&format!("setup-code-{}0.msi", &CODE[1..])), None);
        assert_eq!(code(&format!("C:\\x-code-{CODE}\\setup.msi")), None);
    }
}
