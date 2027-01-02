//! Ending the program from the menu of the tray icon.
//!
//! "Quit" asks the service, which needs no administrator, to end the process that takes connections
//! and not to start it again. The service only remembers that (`run_service`): nothing is saved, so
//! the switch in the settings stays as it is, and the computer can be connected to again as soon as
//! the program is opened, the user signs out or the computer starts.

use super::{release, DISPLAY_NAME};
use crate::{
    client::translate,
    ipc::{self, Data},
    platform::{self, get_session_id_of_process},
};
use hbb_common::{bail, log, sleep, sysinfo::System, tokio, ResultType};
use std::{
    ptr::null_mut,
    time::{Duration, Instant},
};
use winapi::{
    shared::minwindef::DWORD,
    um::winuser::{
        MessageBoxW, IDYES, MB_DEFBUTTON2, MB_ICONERROR, MB_ICONQUESTION, MB_OK, MB_SETFOREGROUND,
        MB_TOPMOST, MB_YESNO,
    },
};

/// More than the service takes at most to end the server.
const ANSWER_TIMEOUT: u64 = 15_000;
/// How long the server may take until it answers after the service has started it.
const SERVER_START: Duration = Duration::from_secs(10);

/// Ends everything but the tray icon, which the caller removes if it gets `true`. `false` if the user
/// has changed their mind, or if the service did not do it.
pub fn quit() -> bool {
    if is_connected() && !ask(&translate("quit_connected_tip".to_owned())) {
        return false;
    }
    if platform::is_self_service_running() {
        if let Err(err) = request_hosting(false) {
            log::error!("The service did not end the server: {err}");
            message(
                &translate("quit_failed_tip".to_owned()),
                MB_OK | MB_ICONERROR,
            );
            return false;
        }
    }
    // The service has done it as well. This is for when there is none.
    if let Some(session_id) = platform::get_current_process_session_id() {
        end_windows(session_id);
    }
    true
}

/// Whether anybody is connected to this computer, or this one to another.
#[tokio::main(flavor = "current_thread")]
async fn is_connected() -> bool {
    async fn query() -> ResultType<(bool, bool)> {
        let mut stream = ipc::connect(1000, "").await?;
        stream.send(&Data::AdadeskConnected(None)).await?;
        match stream.next_timeout(1000).await? {
            Some(Data::AdadeskConnected(Some(connected))) => Ok(connected),
            _ => bail!("no answer"),
        }
    }
    match query().await {
        // The server does not get to know that the windows of the sessions were ended from outside.
        Ok((incoming, outgoing)) => {
            incoming || (outgoing && platform::is_window_of_installed_open(DISPLAY_NAME))
        }
        Err(err) => {
            log::info!("Nobody takes connections: {err}");
            false
        }
    }
}

#[tokio::main(flavor = "current_thread")]
async fn request_hosting(wanted: bool) -> ResultType<()> {
    set_hosting(wanted).await
}

/// Whether the service keeps the server running. It answers when that is done.
async fn set_hosting(wanted: bool) -> ResultType<()> {
    let mut stream = ipc::connect(1000, crate::POSTFIX_SERVICE).await?;
    stream.send(&Data::AdadeskHosting(wanted)).await?;
    match stream.next_timeout(ANSWER_TIMEOUT).await? {
        Some(Data::AdadeskHosting(done)) if done == wanted => Ok(()),
        _ => bail!("no answer"),
    }
}

/// Undoes `quit` when the program is opened again. `true` once the server answers, so that the main
/// window does not take the connections itself.
pub async fn resume() -> bool {
    if !platform::is_self_service_running() || !platform::is_cur_exe_the_installed() {
        return false;
    }
    if let Err(err) = set_hosting(true).await {
        log::warn!("The service was not asked for the server: {err}");
        return false;
    }
    let started = Instant::now();
    while started.elapsed() < SERVER_START {
        if ipc::connect(1000, "").await.is_ok() {
            return true;
        }
        sleep(0.2).await;
    }
    false
}

/// The tray icon is there again: after signing in, or with the window.
#[tokio::main(flavor = "current_thread")]
pub async fn resume_from_tray() {
    resume().await;
}

/// Ends the main window with its sessions and the connection manager in a session of Windows. Not the
/// tray icon, nor an installation or an update.
pub fn end_windows(session_id: DWORD) {
    let Ok(exe) = std::env::current_exe() else {
        return;
    };
    let exe = exe.to_string_lossy().to_lowercase();
    for (pid, process) in System::new_all().processes() {
        let id = pid.as_u32();
        if get_session_id_of_process(id) == Some(session_id)
            && release::ends_with_quit(process.cmd())
            && platform::get_process_executable_path(id)
                .is_ok_and(|path| path.to_string_lossy().to_lowercase() == exe)
        {
            log::info!("Ending the process {id}, ok: {}", process.kill());
        }
    }
}

/// Whether anything still runs in a session of Windows: nothing does once the user has signed out.
pub fn is_session_alive(session_id: DWORD) -> bool {
    platform::process_ids()
        .into_iter()
        .any(|id| get_session_id_of_process(id) == Some(session_id))
}

fn ask(text: &str) -> bool {
    message(text, MB_YESNO | MB_ICONQUESTION | MB_DEFBUTTON2) == IDYES
}

fn message(text: &str, kind: u32) -> i32 {
    let text = platform::wide_string(text);
    let title = platform::wide_string(DISPLAY_NAME);
    unsafe {
        MessageBoxW(
            null_mut(),
            text.as_ptr(),
            title.as_ptr(),
            kind | MB_SETFOREGROUND | MB_TOPMOST,
        )
    }
}
