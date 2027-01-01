//! What an installation and an update leave behind for the user to see: the shortcut that uninstalls,
//! the icons of the shell, the notice that the update is done. The rules are apart from Windows, so
//! that they are tested on any system.

#[cfg(windows)]
pub use self::shell::{after_start, is_uninstall_shortcut_turkish};

/// Without ".lnk". `is_turkish` is the language of the program when it is installed.
pub fn uninstall_shortcut(is_turkish: bool) -> String {
    let name = super::DISPLAY_NAME;
    if is_turkish {
        format!("{name}'i Kaldır")
    } else {
        format!("Uninstall {name}")
    }
}

/// Gives the shortcut in `dir` the name for this language. The one with the other name goes away, and
/// one that the user has deleted does not come back.
pub fn rename_uninstall_shortcut_cmd(dir: &str, is_turkish: bool) -> String {
    let old = uninstall_shortcut(!is_turkish);
    let new = uninstall_shortcut(is_turkish);
    format!(
        "if exist \"{dir}\\{old}.lnk\" if not exist \"{dir}\\{new}.lnk\" ren \"{dir}\\{old}.lnk\" \"{new}.lnk\"
if exist \"{dir}\\{old}.lnk\" del /f /q \"{dir}\\{old}.lnk\"
"
    )
}

/// Whether the program speaks Turkish: `language` is its option, where "" and "default" follow
/// Windows, whose language is `locale`. As `updateAdaLanguage` in flutter/lib/adadesk/app_state.dart.
pub fn is_turkish(language: &str, locale: &str) -> bool {
    let language = match language {
        "" | "default" => locale,
        language => language,
    };
    language
        .split(['-', '_', '.'])
        .next()
        .is_some_and(|language| language.eq_ignore_ascii_case("tr"))
}

/// The option of the language in the local config file of a user. Turkish until the user chooses, as
/// `super::init` has it.
pub fn language_in(config: &str) -> String {
    config
        .parse::<hbb_common::toml::Table>()
        .ok()
        .and_then(|config| Some(config.get("options")?.get("lang")?.as_str()?.to_owned()))
        .unwrap_or_else(|| "tr".to_owned())
}

#[cfg(windows)]
mod shell {
    use super::super::{update, version, DISPLAY_NAME};
    use crate::{
        client::translate,
        platform::{get_active_user_home, is_cur_exe_the_installed, is_root},
    };
    use hbb_common::{
        config::{Config, LocalConfig},
        log, ResultType,
    };
    use std::{
        fs::{self, File},
        io::{ErrorKind, Read},
    };
    use tauri_winrt_notification::{Duration, Sound, Toast};
    use windows::Win32::UI::Shell::{SHChangeNotify, SHCNE_ASSOCCHANGED, SHCNF_IDLIST};
    use winreg::{enums::HKEY_CURRENT_USER, RegKey};

    /// In the config folder of the user: the version that has last been started there.
    const STARTED_FILE: &str = "son-surum.txt";
    /// A local config file is a few KB.
    const MAX_CONFIG_BYTES: u64 = 256 * 1024;

    /// For the tray of the installed program, which runs as the user and is started again at the end
    /// of every installation and update. Once per version and user it tells the shell that icons have
    /// changed: the shortcuts lead to the same path as before, so Windows would go on showing the old
    /// icon from its cache. After an update by the service it also says that it is done.
    pub fn after_start() {
        if is_root() || !is_cur_exe_the_installed() {
            return;
        }
        let file = Config::path(STARTED_FILE);
        if fs::read_to_string(&file).is_ok_and(|started| started.trim() == version()) {
            return;
        }
        if let Some(Err(err)) = file.parent().map(fs::create_dir_all) {
            log::warn!("Failed to create the config folder: {err}");
        }
        if let Err(err) = fs::write(&file, version()) {
            log::warn!("Failed to save the started version: {err}");
        }
        log::info!("First start of {}, refreshing the icons", version());
        unsafe { SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, None, None) };
        if update::has_just_updated() {
            if let Err(err) = show_updated() {
                log::warn!("Failed to show that the update is done: {err}");
            }
        }
    }

    /// Windows writes the name and the icon registered for the id above a notification.
    fn show_updated() -> ResultType<()> {
        let id = crate::get_app_name();
        let (key, _) = RegKey::predef(HKEY_CURRENT_USER)
            .create_subkey(format!("Software\\Classes\\AppUserModelId\\{id}"))?;
        key.set_value("DisplayName", &DISPLAY_NAME)?;
        let exe = std::env::current_exe()?;
        let icon = exe
            .parent()
            .map(|folder| folder.join(r"data\flutter_assets\assets\icon.png"))
            .filter(|icon| icon.exists());
        if let Some(icon) = icon {
            key.set_value("IconUri", &icon.as_os_str())?;
        }
        Toast::new(&id)
            .title(&translate("Updated successfully!".to_owned()))
            .text1(&format!("{DISPLAY_NAME} {}", version()))
            .sound(Some(Sound::Default))
            .duration(Duration::Short)
            .show()?;
        Ok(())
    }

    /// The language for `uninstall_shortcut`. `None` when it is not known, because nobody is logged in
    /// while the service updates.
    pub fn is_uninstall_shortcut_turkish() -> Option<bool> {
        let language = if is_root() {
            user_language()?
        } else {
            LocalConfig::get_option("lang")
        };
        let locale = sys_locale::get_locale().unwrap_or_default();
        Some(super::is_turkish(&language, &locale))
    }

    /// The service updates as SYSTEM, whose own config knows nothing of the user's choice. From the
    /// file of the user only this is taken: Turkish or not.
    fn user_language() -> Option<String> {
        let name = crate::get_app_name();
        let file = get_active_user_home()?
            .join(r"AppData\Roaming")
            .join(&name)
            .join("config")
            .join(format!("{name}_local.toml"));
        let mut config = String::new();
        match File::open(&file)
            .and_then(|file| file.take(MAX_CONFIG_BYTES).read_to_string(&mut config))
        {
            Ok(_) => {}
            Err(err) if err.kind() == ErrorKind::NotFound => {}
            Err(err) => {
                log::warn!("Failed to read the language of the user: {err}");
                return None;
            }
        }
        Some(super::language_in(&config))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_uninstall_shortcut() {
        assert_eq!(uninstall_shortcut(true), "AdaDesk'i Kaldır");
        assert_eq!(uninstall_shortcut(false), "Uninstall AdaDesk");
        // They stand in quotes in a batch file, and Windows takes them for a file name.
        for name in [uninstall_shortcut(true), uninstall_shortcut(false)] {
            assert!(!name.contains(['"', '%', '\\', '/', ':', '*', '?', '<', '>', '|']));
        }
    }

    #[test]
    fn test_rename_uninstall_shortcut() {
        assert_eq!(
            rename_uninstall_shortcut_cmd("C:\\M", true),
            "if exist \"C:\\M\\Uninstall AdaDesk.lnk\" if not exist \"C:\\M\\AdaDesk'i Kaldır.lnk\" ren \"C:\\M\\Uninstall AdaDesk.lnk\" \"AdaDesk'i Kaldır.lnk\"
if exist \"C:\\M\\Uninstall AdaDesk.lnk\" del /f /q \"C:\\M\\Uninstall AdaDesk.lnk\"
"
        );
        let english = rename_uninstall_shortcut_cmd("C:\\M", false);
        assert!(english.contains("ren \"C:\\M\\AdaDesk'i Kaldır.lnk\" \"Uninstall AdaDesk.lnk\""));
        // Whatever the language, the name that stays is never deleted.
        assert!(english.ends_with("del /f /q \"C:\\M\\AdaDesk'i Kaldır.lnk\"\n"));
        assert!(!english.contains("del /f /q \"C:\\M\\Uninstall"));
    }

    #[test]
    fn test_is_turkish() {
        for (language, locale, expected) in [
            ("tr", "en-US", true),
            ("en", "tr-TR", false),
            ("de", "tr-TR", false),
            ("", "tr-TR", true),
            ("", "en-US", false),
            ("default", "tr", true),
            ("default", "de-DE", false),
            ("", "", false),
            ("", "trv-TW", false),
        ] {
            assert_eq!(
                is_turkish(language, locale),
                expected,
                "{language} {locale}"
            );
        }
    }

    #[test]
    fn test_language_in() {
        assert_eq!(
            language_in("remote_id = '1'\n[options]\nlang = 'en'\n"),
            "en"
        );
        // "Default" in the settings is saved like this.
        assert_eq!(language_in("[options]\nlang = ''\n"), "");
        for untouched in [
            "",
            "[options]\n",
            "[ui_flutter]\nlang = 'en'\n",
            "[opt",
            "options = 1",
        ] {
            assert_eq!(language_in(untouched), "tr", "{untouched}");
        }
    }
}
