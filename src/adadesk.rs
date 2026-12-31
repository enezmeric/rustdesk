//! Adadesk: what makes this build Adadesk instead of RustDesk, apart from the constants in
//! `hbb_common::config` (app name, server, public key).

use base::config::keys;
use hbb_common::config;
use std::collections::HashMap;

/// RustDesk's releases must never replace Adadesk. A constant, not an option: an edited config
/// file cannot turn it on.
pub const OFFICIAL_UPDATES: bool = false;

/// The usbmmidd driver is one device shared by every program using it: unplugging or uninstalling
/// it here would take the virtual displays of an installed RustDesk with it.
pub const VIRTUAL_DISPLAY: bool = false;

/// The server is built in. RustDesk also takes one from the exe's file name and saves it when
/// installing; a renamed copy would then quietly use somebody else's server.
pub const SERVER_FROM_EXE_NAME: bool = false;

/// Fills the built-in settings. Called instead of reading `custom.txt`, possibly twice in a process.
pub fn init() {
    // Defaults, the user can change them.
    insert(
        &config::DEFAULT_LOCAL_SETTINGS,
        &[(config::keys::OPTION_LANGUAGE, "tr")],
    );
    insert(
        &config::DEFAULT_SETTINGS,
        &[(keys::OPTION_APPROVE_MODE, "click")],
    );

    // Forced. These only make the settings tell the truth, see `OFFICIAL_UPDATES`.
    insert(
        &config::OVERWRITE_SETTINGS,
        &[(keys::OPTION_ALLOW_AUTO_UPDATE, "N")],
    );
    insert(
        &config::OVERWRITE_LOCAL_SETTINGS,
        &[
            (keys::OPTION_ENABLE_CHECK_UPDATE, "N"),
            (keys::OPTION_DISABLE_GROUP_PANEL, "Y"),
        ],
    );

    // There is no API server: no login, address book or device group, and with `register-device`
    // off `get_api_server()` is always empty.
    insert(
        &config::HARD_SETTINGS,
        &[("disable-account", "Y"), ("disable-ab", "Y")],
    );
    insert(
        &config::BUILTIN_SETTINGS,
        &[
            (config::keys::OPTION_REGISTER_DEVICE, "N"),
            // The printer driver is shared with RustDesk, see `remote_printer::ENABLED`.
            (keys::OPTION_HIDE_REMOTE_PRINTER_SETTINGS, "Y"),
            // The server is built in.
            (keys::OPTION_HIDE_SERVER_SETTINGS, "Y"),
            // Our server has no WebSocket ports open.
            (keys::OPTION_HIDE_WEBSOCKET_SETTINGS, "Y"),
            // The about page names RustDesk; its "powered by" link is not used.
            (keys::OPTION_HIDE_POWERED_BY_ME, "Y"),
        ],
    );
}

fn insert(settings: &std::sync::RwLock<HashMap<String, String>>, values: &[(&str, &str)]) {
    let mut settings = settings.write().unwrap();
    for (k, v) in values {
        settings.insert(k.to_string(), v.to_string());
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_init() {
        init();
        init();
        assert_eq!(config::LocalConfig::get_option("enable-check-update"), "N");
        assert!(!config::Config::get_bool_option("allow-auto-update"));
        assert!(config::Config::no_register_device());
        assert!(config::is_disable_ab() && config::is_disable_account());
        // Even with an API server set by hand.
        assert_eq!(
            crate::get_api_server("https://example.com".to_owned(), "".to_owned()),
            ""
        );
        assert!(crate::common::do_check_software_update().is_err());
    }
}
