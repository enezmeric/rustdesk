//! Adadesk: every version is unpacked into the same folder. While another version runs from there its
//! files cannot be replaced, so this asks before a single file is touched; otherwise the old program
//! would start without a word, or a mixture of the two.

use super::bin_reader::BinaryReader;
use std::{
    path::{Path, PathBuf},
    time::{Duration, Instant},
};
use winapi::{
    shared::{
        minwindef::{BOOL, DWORD, LPARAM, TRUE},
        windef::HWND,
    },
    um::{
        handleapi::{CloseHandle, INVALID_HANDLE_VALUE},
        processthreadsapi::OpenProcess,
        tlhelp32::{
            CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W,
            TH32CS_SNAPPROCESS,
        },
        winbase::QueryFullProcessImageNameW,
        winnls::GetUserDefaultUILanguage,
        winnt::PROCESS_QUERY_LIMITED_INFORMATION,
        winuser::{
            EnumWindows, GetClassNameW, GetWindowTextW, GetWindowThreadProcessId, MessageBoxW,
            PostMessageW, IDYES, MB_ICONQUESTION, MB_ICONWARNING, MB_OK, MB_SETFOREGROUND,
            MB_YESNO, WM_CLOSE,
        },
    },
};

/// Of the main window, see `flutter/windows/runner`.
const WINDOW_CLASS: &str = "FLUTTER_RUNNER_WIN32_WINDOW";
/// The name as people see it. Up to 1.5.5.5 the title was "Adadesk", so its case is not compared.
const WINDOW_TITLE: &str = "AdaDesk";
const CLOSE_TIMEOUT: Duration = Duration::from_secs(10);

pub enum Answer {
    /// Nothing is in the way, or no longer.
    Unpack,
    /// The user wants to keep the program that is open.
    KeepOld,
    /// It could not be closed; the user has been told.
    Stop,
}

pub fn ask(reader: &BinaryReader, dir: &Path) -> Answer {
    if !is_in_the_way(reader, dir) {
        return Answer::Unpack;
    }
    let question = text(
        "AdaDesk'in başka bir sürümü açık. Kapatılıp bu sürüm açılsın mı?",
        "Another version of AdaDesk is open. Close it and open this version?",
    );
    if message_box(question, MB_YESNO | MB_ICONQUESTION) != IDYES {
        return Answer::KeepOld;
    }
    close_windows(&dir.join(&reader.exe));
    let start = Instant::now();
    while is_in_the_way(reader, dir) {
        if start.elapsed() > CLOSE_TIMEOUT {
            message_box(
                text(
                    "Kapatılamadı. AdaDesk'i kapatıp yeniden dene.",
                    "It could not be closed. Close AdaDesk and try again.",
                ),
                MB_OK | MB_ICONWARNING,
            );
            return Answer::Stop;
        }
        std::thread::sleep(Duration::from_millis(250));
    }
    Answer::Unpack
}

pub fn warn_unpack_failed() {
    message_box(
        text(
            "AdaDesk'in dosyaları yazılamadı. AdaDesk'i kapatıp yeniden dene.",
            "The files of AdaDesk could not be written. Close AdaDesk and try again.",
        ),
        MB_OK | MB_ICONWARNING,
    );
}

/// Whether a program file in `dir` is both in use and another one than ours.
fn is_in_the_way(reader: &BinaryReader, dir: &Path) -> bool {
    let mut is_running = None;
    reader.files.iter().any(|file| {
        let name = file.path.to_lowercase();
        (name.ends_with(".exe") || name.ends_with(".dll"))
            && match access(&dir.join(&file.path)) {
                Access::Free => false,
                Access::InUse => true,
                Access::Denied => *is_running.get_or_insert_with(|| is_program_running(dir)),
            }
            && !file.is_written(dir)
    })
}

enum Access {
    Free,
    InUse,
    /// Read-only or without the rights to it, which says nothing about a program being open.
    Denied,
}

fn access(path: &Path) -> Access {
    const ERROR_ACCESS_DENIED: i32 = 5;
    // ERROR_SHARING_VIOLATION, which a running program gives, ERROR_LOCK_VIOLATION,
    // ERROR_USER_MAPPED_FILE
    const IN_USE: [i32; 3] = [32, 33, 1224];
    // Opened only, neither created nor changed.
    match std::fs::OpenOptions::new().write(true).open(path) {
        Ok(_) => Access::Free,
        Err(err) => match err.raw_os_error() {
            Some(ERROR_ACCESS_DENIED) => Access::Denied,
            Some(code) if IN_USE.contains(&code) => Access::InUse,
            _ => Access::Free,
        },
    }
}

/// Whether any process runs from `dir`.
fn is_program_running(dir: &Path) -> bool {
    let Ok(dir) = dir.canonicalize() else {
        return false;
    };
    unsafe {
        let snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if snapshot == INVALID_HANDLE_VALUE {
            return false;
        }
        let mut entry: PROCESSENTRY32W = std::mem::zeroed();
        entry.dwSize = std::mem::size_of::<PROCESSENTRY32W>() as DWORD;
        let mut more = Process32FirstW(snapshot, &mut entry);
        let mut is_running = false;
        while more != 0 && !is_running {
            is_running = program_of(entry.th32ProcessID)
                .and_then(|path| path.canonicalize().ok())
                .is_some_and(|path| path.starts_with(&dir));
            more = Process32NextW(snapshot, &mut entry);
        }
        CloseHandle(snapshot);
        is_running
    }
}

/// Asks the main windows of `exe` to close, as their own close button does.
fn close_windows(exe: &Path) {
    let Ok(exe) = exe.canonicalize() else {
        return;
    };
    unsafe {
        EnumWindows(Some(close_window), &exe as *const PathBuf as LPARAM);
    }
}

unsafe extern "system" fn close_window(window: HWND, exe: LPARAM) -> BOOL {
    let exe = &*(exe as *const PathBuf);
    let mut name = [0u16; 64];
    let length = GetClassNameW(window, name.as_mut_ptr(), name.len() as i32);
    if from_wide(&name, length) != WINDOW_CLASS {
        return TRUE;
    }
    let length = GetWindowTextW(window, name.as_mut_ptr(), name.len() as i32);
    if !from_wide(&name, length).eq_ignore_ascii_case(WINDOW_TITLE) {
        return TRUE;
    }
    let mut pid: DWORD = 0;
    GetWindowThreadProcessId(window, &mut pid);
    if program_of(pid)
        .and_then(|path| path.canonicalize().ok())
        .as_ref()
        == Some(exe)
    {
        PostMessageW(window, WM_CLOSE, 0, 0);
    }
    TRUE
}

fn program_of(pid: DWORD) -> Option<PathBuf> {
    let mut path = [0u16; 1024];
    let mut length = path.len() as DWORD;
    unsafe {
        let process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
        if process.is_null() {
            return None;
        }
        let ok = QueryFullProcessImageNameW(process, 0, path.as_mut_ptr(), &mut length);
        CloseHandle(process);
        if ok == 0 {
            return None;
        }
    }
    Some(PathBuf::from(from_wide(&path, length as i32)))
}

fn from_wide(buffer: &[u16], length: i32) -> String {
    let length = (length.max(0) as usize).min(buffer.len());
    String::from_utf16_lossy(&buffer[..length])
}

fn message_box(text: &str, flags: u32) -> i32 {
    let wide = |text: &str| text.encode_utf16().chain(Some(0)).collect::<Vec<u16>>();
    let (text, title) = (wide(text), wide(WINDOW_TITLE));
    unsafe {
        MessageBoxW(
            std::ptr::null_mut(),
            text.as_ptr(),
            title.as_ptr(),
            flags | MB_SETFOREGROUND,
        )
    }
}

/// Turkish where Windows is Turkish, English everywhere else.
fn text(turkish: &'static str, english: &'static str) -> &'static str {
    // The lower ten bits of a LANGID are the language.
    const LANG_TURKISH: u16 = 0x1f;
    if unsafe { GetUserDefaultUILanguage() } & 0x3ff == LANG_TURKISH {
        turkish
    } else {
        english
    }
}
