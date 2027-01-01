//! What an installation and an update leave behind for the user to see: the shortcut that uninstalls,
//! the icons of the shell, the notice that the update is done. The rules are apart from Windows, so
//! that they are tested on any system.

#[cfg(windows)]
pub use self::shell::{after_start, forget_notice_id, is_uninstall_shortcut_turkish, language};

use super::release::{FOLDER, PARTIAL_FILE};

/// The icon of our notification, as the Flutter asset it is shipped as. Windows wants a picture file,
/// the one in the exe does not do.
const NOTICE_ICON: &str = "assets/adadesk/simge.png";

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
/// one that the user has deleted does not come back. If renaming fails, the old one stays.
pub fn rename_uninstall_shortcut_cmd(dir: &str, is_turkish: bool) -> String {
    let old = uninstall_shortcut(!is_turkish);
    let new = uninstall_shortcut(is_turkish);
    format!(
        "if exist \"{dir}\\{old}.lnk\" if not exist \"{dir}\\{new}.lnk\" ren \"{dir}\\{old}.lnk\" \"{new}.lnk\"
if exist \"{dir}\\{new}.lnk\" if exist \"{dir}\\{old}.lnk\" del /f /q \"{dir}\\{old}.lnk\"
"
    )
}

/// For the script of an update into `path`: before the files are copied, and after it but before
/// anything is started again. They leave `release::PARTIAL_FILE` there if some file could not be
/// replaced, and take away that of an earlier update, so that neither the service nor the tray takes a half new installation for a new one.
pub fn partial_update_cmds(path: &str) -> (String, String) {
    let folder = format!("{path}\\{FOLDER}");
    let file = format!("{folder}\\{PARTIAL_FILE}");
    (
        format!("if exist \"{file}\" del /f /q \"{file}\""),
        format!("if defined ADADESK_NOT_COPIED if exist \"{folder}\" type nul > \"{file}\""),
    )
}

/// Whether the program speaks Turkish: `language` is its option, where "" and "default" follow
/// Windows, whose language is `locale`. As `updateAdaLanguage` in flutter/lib/adadesk/app_state.dart.
/// `None` if it follows a `locale` that is not known.
pub fn is_turkish(language: &str, locale: Option<&str>) -> Option<bool> {
    let language = match language {
        "" | "default" => locale?,
        language => language,
    };
    let language = language.split(['-', '_', '.']).next()?;
    Some(language.eq_ignore_ascii_case("tr"))
}

/// E.g. "tr" for "tr-TR". `language` and `locale` as in `is_turkish`.
pub fn primary_language(language: &str, locale: &str) -> String {
    let language = match language {
        "" | "default" => locale,
        language => language,
    };
    language
        .split(['-', '_', '.'])
        .next()
        .unwrap_or_default()
        .to_ascii_lowercase()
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
    use super::{
        super::{update, version, DISPLAY_NAME},
        NOTICE_ICON,
    };
    use crate::{
        client::translate,
        platform::{get_active_user_home, is_cur_exe_the_installed, is_root},
    };
    use hbb_common::{
        bail,
        config::{Config, LocalConfig},
        log, ResultType,
    };
    use std::{
        fs::{self, File, OpenOptions},
        io::{ErrorKind, Read},
        os::windows::{fs::OpenOptionsExt, io::AsRawHandle},
        path::Path,
        sync::{
            atomic::{AtomicBool, Ordering},
            mpsc::channel,
        },
        time::{Duration, Instant},
    };
    use tauri_winrt_notification::{Duration as ToastDuration, Sound, Toast};
    use windows::Win32::{
        Foundation::HANDLE,
        Storage::FileSystem::{GetFileType, FILE_TYPE_DISK, SECURITY_IDENTIFICATION},
        UI::Shell::{SHChangeNotify, SHCNE_ASSOCCHANGED, SHCNF_IDLIST},
    };
    use winreg::{enums::HKEY_CURRENT_USER, RegKey};

    /// In the config folder of the user: the version that has last been started there.
    const STARTED_FILE: &str = "son-surum.txt";
    /// A local config file is a few KB.
    const MAX_CONFIG_BYTES: u64 = 256 * 1024;
    /// For reading it: the user can make that take forever, and an update must not wait for it.
    const CONFIG_TIMEOUT: Duration = Duration::from_secs(2);
    /// Before a notification that has failed is tried once more.
    const NOTICE_PAUSE: Duration = Duration::from_secs(3);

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
        // Well before the notification: Windows may not know an id that is brand new.
        if let Err(err) = register_notice_id() {
            log::warn!("Failed to register the id of the notifications: {err}");
        }
        log::info!("First start of {}, refreshing the icons", version());
        unsafe { SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, None, None) };
        if update::has_just_updated() {
            let shown = show_updated().or_else(|err| {
                log::warn!("Failed to show that the update is done, trying again: {err}");
                std::thread::sleep(NOTICE_PAUSE);
                show_updated()
            });
            if let Err(err) = shown {
                log::warn!("Failed to show that the update is done: {err}");
            }
        }
    }

    fn notice_id_key() -> String {
        format!(
            "Software\\Classes\\AppUserModelId\\{}",
            crate::get_app_name()
        )
    }

    /// Takes away what `register_notice_id` has written, for who uninstalls. Other users of the
    /// computer keep theirs.
    pub fn forget_notice_id() {
        match RegKey::predef(HKEY_CURRENT_USER).delete_subkey_all(notice_id_key()) {
            Err(err) if err.kind() != ErrorKind::NotFound => {
                log::warn!("Failed to remove the id of the notifications: {err}")
            }
            _ => {}
        }
    }

    /// Windows writes the name and the icon registered for the id above a notification.
    fn register_notice_id() -> ResultType<()> {
        let (key, _) = RegKey::predef(HKEY_CURRENT_USER).create_subkey(notice_id_key())?;
        key.set_value("DisplayName", &DISPLAY_NAME)?;
        let exe = std::env::current_exe()?;
        let icon = exe
            .parent()
            .map(|folder| {
                folder
                    .join(r"data\flutter_assets")
                    .join(NOTICE_ICON.replace('/', r"\"))
            })
            .filter(|icon| icon.exists());
        if let Some(icon) = icon {
            key.set_value("IconUri", &icon.as_os_str())?;
        }
        Ok(())
    }

    fn show_updated() -> ResultType<()> {
        Toast::new(&crate::get_app_name())
            .title(&translate("Updated successfully!".to_owned()))
            .text1(&format!("{DISPLAY_NAME} {}", version()))
            .sound(Some(Sound::Default))
            .duration(ToastDuration::Short)
            .show()?;
        Ok(())
    }

    /// The language for `uninstall_shortcut`. `None` when it is not known: while the service updates,
    /// nobody is logged in, or the program follows the Windows of the user, whose language SYSTEM does
    /// not see. Takes up to `CONFIG_TIMEOUT`.
    pub fn is_uninstall_shortcut_turkish() -> Option<bool> {
        if !is_root() {
            let locale = sys_locale::get_locale().unwrap_or_default();
            return super::is_turkish(&LocalConfig::get_option("lang"), Some(&locale));
        }
        super::is_turkish(&user_language_in_time()?, None)
    }

    /// The language of the program, such as "tr", for `report`. The service does not see that of the
    /// user's Windows and takes the one of the computer instead. `None` while nobody is logged in.
    /// Takes up to `CONFIG_TIMEOUT`, and after a file that hangs it is not read again.
    pub fn language() -> Option<String> {
        static HANGS: AtomicBool = AtomicBool::new(false);
        let language = if !is_root() {
            LocalConfig::get_option("lang")
        } else if HANGS.load(Ordering::Relaxed) {
            return None;
        } else {
            let started = Instant::now();
            let language = user_language_in_time();
            HANGS.store(started.elapsed() >= CONFIG_TIMEOUT, Ordering::Relaxed);
            language?
        };
        let locale = sys_locale::get_locale().unwrap_or_default();
        Some(super::primary_language(&language, &locale))
    }

    fn user_language_in_time() -> Option<String> {
        // A thread that hangs is left behind, it ends with this process.
        let (sender, receiver) = channel();
        std::thread::spawn(move || sender.send(user_language()).ok());
        receiver.recv_timeout(CONFIG_TIMEOUT).unwrap_or_else(|_| {
            log::warn!("The language of the user could not be read in time");
            None
        })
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
        match read_config(&file) {
            Ok(config) => Some(super::language_in(&config)),
            Err(err) => {
                log::warn!("Failed to read the language of the user: {err}");
                None
            }
        }
    }

    /// "" if there is none. The user decides where the path leads: a pipe there must neither get to
    /// act as SYSTEM nor be read.
    fn read_config(path: &Path) -> ResultType<String> {
        let file: File = match OpenOptions::new()
            .read(true)
            .security_qos_flags(SECURITY_IDENTIFICATION.0)
            .open(path)
        {
            Ok(file) => file,
            Err(err) if err.kind() == ErrorKind::NotFound => return Ok(String::new()),
            Err(err) => return Err(err.into()),
        };
        if unsafe { GetFileType(HANDLE(file.as_raw_handle())) } != FILE_TYPE_DISK {
            bail!("not a file on a disk");
        }
        let mut config = String::new();
        file.take(MAX_CONFIG_BYTES).read_to_string(&mut config)?;
        Ok(config)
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
if exist \"C:\\M\\AdaDesk'i Kaldır.lnk\" if exist \"C:\\M\\Uninstall AdaDesk.lnk\" del /f /q \"C:\\M\\Uninstall AdaDesk.lnk\"
"
        );
        let english = rename_uninstall_shortcut_cmd("C:\\M", false);
        assert!(english.contains("ren \"C:\\M\\AdaDesk'i Kaldır.lnk\" \"Uninstall AdaDesk.lnk\""));
        // Whatever the language, the name that stays is never deleted.
        assert!(english.ends_with("del /f /q \"C:\\M\\AdaDesk'i Kaldır.lnk\"\n"));
        assert!(!english.contains("del /f /q \"C:\\M\\Uninstall"));
    }

    #[test]
    fn test_partial_update() {
        let (before, after) = partial_update_cmds("C:\\P (x86)\\A");
        assert_eq!(
            before,
            r#"if exist "C:\P (x86)\A\guncelleme\yarim.txt" del /f /q "C:\P (x86)\A\guncelleme\yarim.txt""#
        );
        assert_eq!(
            after,
            r#"if defined ADADESK_NOT_COPIED if exist "C:\P (x86)\A\guncelleme" type nul > "C:\P (x86)\A\guncelleme\yarim.txt""#
        );
    }

    /// Without the file Windows would show the notification with no icon, and nobody would be told.
    #[test]
    fn test_notice_icon() {
        assert_eq!(NOTICE_ICON, "assets/adadesk/simge.png");
        let icon = include_bytes!("../../flutter/assets/adadesk/simge.png");
        assert!(icon.starts_with(b"\x89PNG\r\n\x1a\n"));
        // The whole folder is shipped.
        let pubspec = include_str!("../../flutter/pubspec.yaml");
        assert!(pubspec.lines().any(|line| line == "    - assets/adadesk/"));
    }

    #[test]
    fn test_is_turkish() {
        for (language, locale, expected) in [
            ("tr", Some("en-US"), Some(true)),
            ("en", Some("tr-TR"), Some(false)),
            ("de", Some("tr-TR"), Some(false)),
            ("", Some("tr-TR"), Some(true)),
            ("", Some("en-US"), Some(false)),
            ("default", Some("tr"), Some(true)),
            ("default", Some("de-DE"), Some(false)),
            ("", Some(""), Some(false)),
            ("", Some("trv-TW"), Some(false)),
            // SYSTEM does not know the language of the user's Windows.
            ("tr", None, Some(true)),
            ("en", None, Some(false)),
            ("", None, None),
            ("default", None, None),
        ] {
            assert_eq!(
                is_turkish(language, locale),
                expected,
                "{language} {locale:?}"
            );
        }
    }

    #[test]
    fn test_primary_language() {
        for (language, locale, expected) in [
            ("tr", "en-US", "tr"),
            ("zh-cn", "tr-TR", "zh"),
            ("", "tr-TR", "tr"),
            ("default", "de_DE.UTF-8", "de"),
            ("", "", ""),
        ] {
            assert_eq!(primary_language(language, locale), expected);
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
