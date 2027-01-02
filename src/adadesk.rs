//! Adadesk: what makes this build Adadesk instead of RustDesk, apart from the constants in
//! `hbb_common::config` (app name, server, public key).

use base::config::keys;
use hbb_common::{config, log};
use std::collections::HashMap;

pub mod files;
#[cfg(windows)]
pub mod quit;
#[cfg(any(windows, test))]
pub mod record;
#[cfg(any(windows, test))]
pub mod release;
#[cfg(any(windows, test))]
pub mod replace;
#[cfg(windows)]
pub mod report;
#[cfg(windows)]
pub mod site;
#[cfg(windows)]
pub mod update;
#[cfg(any(windows, test))]
pub mod upgrade;

/// The name as people see it: texts, window titles, shortcuts, the list of programs. The same as
/// `kAdaDisplayName` in flutter/lib/adadesk/strings.dart. `crate::get_app_name()` stays "Adadesk":
/// the exe, the service, folders, registry keys and the pipe derive from it, and both the running and
/// the installed copies of earlier versions are found by it.
pub const DISPLAY_NAME: &str = "AdaDesk";

/// What the list of services and the task manager call the service. Its name stays "Adadesk".
/// `flutter/windows/runner/service_control.h` has the same.
pub const SERVICE_DISPLAY_NAME: &str = "AdaDesk Service";

/// RustDesk's releases must never replace Adadesk. A constant, not an option: an edited config
/// file cannot turn it on.
/// Our own updates are in `update.rs`.
pub const OFFICIAL_UPDATES: bool = false;

/// `custom.txt` is not read (see `init`), so an update must not look for a staged one either: that
/// folder can be written by every user, and a bad file in it would stop the updates.
pub const CUSTOM_CLIENT_FILE: bool = false;

/// The usbmmidd driver is one device shared by every program using it: unplugging or uninstalling
/// it here would take the virtual displays of an installed RustDesk with it.
pub const VIRTUAL_DISPLAY: bool = false;

/// The server is built in. RustDesk also takes one from the exe's file name and saves it when
/// installing; a renamed copy would then quietly use somebody else's server.
pub const SERVER_FROM_EXE_NAME: bool = false;

/// Opens the settings in the main window, see `handleUriLink` in flutter/lib/common.dart.
#[cfg(windows)]
pub fn settings_link() -> String {
    format!("{}settings", crate::get_uri_prefix())
}

/// The version of Adadesk, e.g. "1.6". `crate::VERSION` is that of RustDesk. It is written once,
/// in version.dart.
pub fn version() -> &'static str {
    include_str!("../flutter/lib/adadesk/version.dart")
        .split_once("kAdadeskVersion = '")
        .and_then(|(_, rest)| rest.split_once('\''))
        .map(|(version, _)| version)
        .unwrap_or(crate::VERSION)
}

/// Whether a newer copy that is not installed was started while the window of the installed one is
/// open. The runner would only bring that window to the front, and nothing would say that there is
/// an update.
#[cfg(windows)]
pub fn is_update_over_open_window() -> bool {
    use crate::platform;
    !config::is_disable_installation()
        && platform::is_installed()
        && !platform::is_cur_exe_the_installed()
        && crate::ui_interface::is_installed_lower_version()
        && platform::is_window_of_installed_open(DISPLAY_NAME)
}

/// In the config folder of the user once `migrate_view_style` has run.
const VIEW_MIGRATED_FILE: &str = "ada-view-migrated";

/// Up to 1.7.1 a computer connected to was saved with "original", RustDesk's default, which nobody
/// chose. Once, those are set to fill the window; what is chosen afterwards stays. A file marks it,
/// not an option: another process with an older copy of the options would save over it.
pub fn migrate_view_style() {
    let done = config::Config::path(VIEW_MIGRATED_FILE);
    if done.exists() {
        return;
    }
    for (id, modified, path) in config::PeerConfig::get_vec_id_modified_time_path(&None) {
        let mut peer = config::PeerConfig::load(&id);
        if peer.view_style != "original" {
            continue;
        }
        peer.view_style = "adaptive".to_owned();
        peer.store(&id);
        // The list of recent computers is in the order of these times.
        if let Err(err) = std::fs::File::options()
            .write(true)
            .open(&path)
            .and_then(|file| file.set_modified(modified))
        {
            log::warn!("Failed to keep the time of a saved computer: {err}");
        }
    }
    let saved = done
        .parent()
        .map_or(Ok(()), std::fs::create_dir_all)
        .and_then(|()| std::fs::write(&done, ""));
    if let Err(err) = saved {
        log::warn!("Failed to save that the view styles are migrated: {err}");
    }
}

/// Fills the built-in settings. Called instead of reading `custom.txt`, possibly twice in a process.
pub fn init() {
    // Defaults, the user can change them. The language is Turkish whatever that of Windows is;
    // "Default" in the settings is a choice as well and follows Windows.
    insert(
        &config::DEFAULT_LOCAL_SETTINGS,
        &[(config::keys::OPTION_LANGUAGE, "tr")],
    );
    insert(
        &config::DEFAULT_SETTINGS,
        &[(keys::OPTION_APPROVE_MODE, "click")],
    );
    // The other screen fills the window, its proportions kept; RustDesk shows it at its own size,
    // a small one in the middle of black. Computers connected to before keep what is saved for them.
    insert(
        &config::DEFAULT_DISPLAY_SETTINGS,
        &[(keys::OPTION_VIEW_STYLE, "adaptive")],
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

    // Both need a STUN server, and only our own may be asked (`DEFAULT_ICE_SERVERS` in
    // `hbb_common::webrtc`). While there is none they stay off and their switches are hidden.
    if hbb_common::webrtc::WebRTCStream::default_stun_servers().is_empty() {
        insert(
            &config::OVERWRITE_LOCAL_SETTINGS,
            &[
                (keys::OPTION_ENABLE_WEBRTC, "N"),
                (keys::OPTION_ENABLE_IPV6_PUNCH, "N"),
            ],
        );
    }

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
            // The about page has its own legal line; the "powered by" link is not used.
            (keys::OPTION_HIDE_POWERED_BY_ME, "Y"),
            // For people who know what they are for; not for ours. The names are those of
            // flutter/lib/consts.dart, the last one hides RDP as well.
            ("hide-view-camera-menu", "Y"),
            ("hide-terminal-menu", "Y"),
            ("hide-tcp-tunneling-menu", "Y"),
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
    /// In the main window `std::process::exit` can hang, see `platform::windows::end_this_process`.
    #[test]
    fn test_main_window_ends() {
        let windows = include_str!("platform/windows.rs").replace("\r\n", "\n");
        for name in ["uninstall_service(show_new_window", "install_service("] {
            let (_, rest) = windows.split_once(&format!("\npub fn {name}")).unwrap();
            let body = rest.split_once("\n}\n").unwrap().0;
            assert!(body.ends_with("    end_this_process(0);"), "{name}");
        }
        // The usual end, when the window is closed.
        let runner = include_str!("../flutter/windows/runner/main.cpp").replace("\r\n", "\n");
        assert!(runner.ends_with("\n  end_process();\n  return EXIT_SUCCESS;\n}\n"));
        let name = "adadesk_end_process";
        assert!(runner.contains(&format!("\"{name}\"")));
        assert!(include_str!("flutter.rs").contains(&format!("extern \"C\" fn {name}(")));
    }

    use super::*;

    #[test]
    fn test_version() {
        assert!(release::is_version(version()), "{}", version());
    }

    #[test]
    fn test_display_name() {
        assert!(include_str!("../flutter/lib/adadesk/strings.dart")
            .contains(&format!("const String kAdaDisplayName = '{DISPLAY_NAME}';")));
        // Windows and its file system take the two for the same name.
        assert!(DISPLAY_NAME.eq_ignore_ascii_case(&crate::get_app_name()));
    }

    #[test]
    fn test_service_display_name() {
        assert_eq!(SERVICE_DISPLAY_NAME, format!("{DISPLAY_NAME} Service"));
        assert!(include_str!("../flutter/windows/runner/service_control.h")
            .contains(&format!("L\"{SERVICE_DISPLAY_NAME}\";")));
    }

    #[test]
    fn test_init() {
        init();
        init();
        assert_eq!(config::LocalConfig::get_option("enable-check-update"), "N");
        // Turkish until the user chooses, whatever Windows speaks; then the choice.
        let lang = || config::LocalConfig::get_option("lang");
        let cancel = || crate::lang::translate_locale("Cancel".to_owned(), "de-DE");
        config::LocalConfig::set_option("lang".to_owned(), "".to_owned());
        assert_eq!((lang(), cancel()), ("tr".to_owned(), "İptal".to_owned()));
        config::LocalConfig::set_option("lang".to_owned(), "en".to_owned());
        assert_eq!((lang(), cancel()), ("en".to_owned(), "Cancel".to_owned()));
        config::LocalConfig::set_option("lang".to_owned(), "default".to_owned());
        assert_eq!((lang(), cancel()), ("".to_owned(), "Abbrechen".to_owned()));
        config::LocalConfig::set_option("lang".to_owned(), "tr".to_owned());
        assert_eq!(lang(), "tr");
        assert!(!config::Config::get_bool_option("allow-auto-update"));
        assert!(config::Config::no_register_device());
        assert!(config::is_disable_ab() && config::is_disable_account());
        // Even with an API server set by hand.
        assert_eq!(
            crate::get_api_server("https://example.com".to_owned(), "".to_owned()),
            ""
        );
        assert!(crate::common::do_check_software_update().is_err());
        // Nobody else's STUN server, also when switched on by hand.
        for key in [keys::OPTION_ENABLE_WEBRTC, keys::OPTION_ENABLE_IPV6_PUNCH] {
            config::LocalConfig::set_option(key.to_owned(), "Y".to_owned());
            assert_eq!(config::LocalConfig::get_option(key), "N");
        }
        assert!(!crate::get_webrtc_enabled() && !crate::get_ipv6_punch_enabled());
        // The picture fits the window until the user chooses otherwise.
        let view = || config::UserDefaultConfig::load().get(keys::OPTION_VIEW_STYLE);
        let choose = |style: &str| {
            config::UserDefaultConfig::load()
                .set(keys::OPTION_VIEW_STYLE.to_owned(), style.to_owned())
        };
        choose("");
        assert_eq!(view(), "adaptive");
        choose("original");
        assert_eq!(view(), "original");
        choose("adaptive");
        assert_eq!(view(), "adaptive");
    }
}
