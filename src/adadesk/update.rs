//! The update of an installed Adadesk by its own service. The `--server` process does it: it runs
//! as SYSTEM, holds the incoming connections and answers the main window. Nothing that comes from a
//! process of the user is used here but "now"; the version file, its signature and the setup file
//! are fetched and checked by this process itself.

use super::release::{self, Release, FOLDER};
use crate::{
    platform::{get_current_process_session_id, is_cur_exe_the_installed, is_root},
    update_hash::sha256_reader_hex,
};
use hbb_common::{
    anyhow, bail,
    config::Config,
    get_time, log,
    rand::{self, Rng},
    serde_json::{json, Value},
    sysinfo::System,
    tls::TlsType,
    ResultType,
};
use reqwest::{
    blocking::Response,
    header::{LOCATION, USER_AGENT},
};
use std::{
    fs::{self, File, OpenOptions},
    io::{Read, Seek, SeekFrom, Write},
    os::windows::fs::{MetadataExt, OpenOptionsExt},
    path::{Path, PathBuf},
    sync::{
        mpsc::{channel, Receiver, RecvTimeoutError, Sender},
        Mutex, MutexGuard, OnceLock,
    },
    time::{Duration, Instant},
};
use winapi::um::{
    winbase::FILE_FLAG_OPEN_REPARSE_POINT,
    winnt::{FILE_ATTRIBUTE_REPARSE_POINT, FILE_SHARE_READ},
};

/// "N" switches the automatic updates off.
const OPTION: &str = "kendiliginden-guncelle";
/// "N" is the switch of organisations: no promotion, counting or updates. Who was connected is told
/// all the same, see `report.rs`.
const SITE_OPTION: &str = "kktc-kutu";
const ATTEMPT_FILE: &str = "durum.json";

const MINUTE: Duration = Duration::from_secs(60);
const HOUR: Duration = Duration::from_secs(60 * 60);
/// How often a downloaded version looks whether it may be installed, and a switched off service
/// whether it has been switched on.
const LOOK_INTERVAL: Duration = Duration::from_secs(10 * 60);
/// The same for a version the user has asked for while somebody was connected.
const CONNECTION_LOOK_INTERVAL: Duration = Duration::from_secs(5);
/// Between two requests of the main window.
const REQUEST_INTERVAL: Duration = MINUTE;
/// An error is shown for this long; a mere "not now" makes room for the button again sooner.
const ERROR_LIFETIME: Duration = LOOK_INTERVAL;
const REFUSAL_LIFETIME: Duration = Duration::from_secs(20);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(20);
const READ_TIMEOUT: Duration = Duration::from_secs(60);
const DOWNLOAD_TIMEOUT: Duration = Duration::from_secs(30 * 60);
/// The setup ends this process long before; if it is still alive then, it has failed.
const INSTALL_TIMEOUT: Duration = Duration::from_secs(3 * 60);
/// `LaunchProcessWin` copies the command into a buffer of MAX_PATH and aborts if it does not fit.
const MAX_COMMAND: usize = 259;

/// Written into the status, `flutter/lib/adadesk/updater.dart` reads them.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Stage {
    Idle,
    Checking,
    Downloading,
    Verifying,
    Waiting,
    Installing,
    Error,
}

impl Stage {
    fn name(self) -> &'static str {
        match self {
            Self::Idle => "idle",
            Self::Checking => "checking",
            Self::Downloading => "downloading",
            Self::Verifying => "verifying",
            Self::Waiting => "waiting",
            Self::Installing => "installing",
            Self::Error => "error",
        }
    }

    fn is_busy(self) -> bool {
        matches!(
            self,
            Self::Checking | Self::Downloading | Self::Verifying | Self::Installing
        )
    }
}

/// Why it did not work, for the main window and, in full, for the log.
#[derive(Debug)]
struct Failure {
    reason: &'static str,
    detail: String,
    /// There was no connection: worth another try before the next day.
    offline: bool,
    /// It was the site or the way there, which may be over soon: the same, but less often each time.
    is_passing: bool,
}

impl Failure {
    fn passing(self) -> Self {
        Self {
            is_passing: true,
            ..self
        }
    }
}

/// Together with `Stage::Waiting`: the user has asked, and it goes on once nobody is connected.
const CONNECTED: &str = "connected";
/// The user has opened a session of their own since asking for the update, which would end it.
const SESSION: &str = "session";
const NETWORK: &str = "network";
const SIGNATURE: &str = "signature";
const NOTHING_NEW: &str = "none";
const FILE: &str = "file";
const DISK: &str = "disk";
const INSTALL: &str = "install";
const TOO_SOON: &str = "wait";
const SWITCHED_OFF: &str = "off";

fn failure(reason: &'static str, detail: impl std::fmt::Display) -> Failure {
    Failure {
        reason,
        detail: detail.to_string(),
        offline: false,
        is_passing: false,
    }
}

struct State {
    stage: Stage,
    since: Option<Instant>,
    percent: Option<u64>,
    version: String,
    error: &'static str,
    /// The user has pressed the button and this has not been dealt with yet.
    wanted: bool,
    /// There were sessions of the user's own already then, and the main window has asked about them.
    may_end_sessions: bool,
    last_request: Option<Instant>,
}

static STATE: Mutex<State> = Mutex::new(State {
    stage: Stage::Idle,
    since: None,
    percent: None,
    version: String::new(),
    error: "",
    wanted: false,
    may_end_sessions: false,
    last_request: None,
});
static REQUESTS: OnceLock<Sender<()>> = OnceLock::new();

fn state() -> MutexGuard<'static, State> {
    STATE
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

impl State {
    fn set(&mut self, stage: Stage) {
        self.stage = stage;
        self.since = Some(Instant::now());
        self.percent = None;
        self.error = "";
    }

    fn set_error(&mut self, reason: &'static str) {
        self.set(Stage::Error);
        self.error = reason;
        self.wanted = false;
    }

    fn wait_for_connection(&mut self) {
        self.set(Stage::Waiting);
        self.error = CONNECTED;
    }

    fn is_waiting_for_connection(&self) -> bool {
        self.stage == Stage::Waiting && self.error == CONNECTED
    }
}

/// Starts the updates, once, and only in the service of an installed Adadesk.
pub fn start() {
    if !crate::is_server() || !is_root() || !is_cur_exe_the_installed() {
        return;
    }
    let (sender, receiver) = channel();
    if REQUESTS.set(sender).is_err() {
        return;
    }
    if let Err(err) = std::thread::Builder::new()
        .name("adadesk-update".to_owned())
        .spawn(move || work(receiver))
    {
        log::error!("Adadesk update: failed to start: {err}");
    }
}

/// The answer to the main window: the status as JSON, "" where there are no updates. `request` is
/// `None`, or "now" when the button has been pressed.
pub fn answer(request: Option<&str>) -> String {
    let Some(sender) = REQUESTS.get() else {
        return String::new();
    };
    if request == Some("now") {
        ask(sender);
    }
    let mut state = state();
    let lifetime = match state.error {
        TOO_SOON | SWITCHED_OFF => REFUSAL_LIFETIME,
        _ => ERROR_LIFETIME,
    };
    if state.stage == Stage::Error && state.since.map_or(true, |t| t.elapsed() > lifetime) {
        state.set(Stage::Idle);
    }
    json!({
        "stage": state.stage.name(),
        "percent": state.percent,
        "version": state.version,
        "error": state.error,
    })
    .to_string()
}

fn ask(sender: &Sender<()>) {
    let mut state = state();
    if state.stage.is_busy() {
        // The running job goes on and then installs without waiting for a quiet moment.
        state.wanted = true;
        state.may_end_sessions = has_own_sessions();
        return;
    }
    if state.is_waiting_for_connection() {
        state.may_end_sessions = has_own_sessions();
        return;
    }
    let refusal = if is_site_off() {
        Some(SWITCHED_OFF)
    } else if state
        .last_request
        .is_some_and(|t| t.elapsed() < REQUEST_INTERVAL)
    {
        Some(TOO_SOON)
    } else {
        None
    };
    if let Some(reason) = refusal {
        log::info!("Adadesk update: request refused: {reason}");
        state.set_error(reason);
        return;
    }
    log::info!("Adadesk update: requested by the user");
    state.set(Stage::Checking);
    state.wanted = true;
    state.may_end_sessions = has_own_sessions();
    state.last_request = Some(Instant::now());
    if sender.send(()).is_err() {
        state.set_error(INSTALL);
    }
}

fn is_site_off() -> bool {
    Config::get_option(SITE_OPTION) == "N"
}

fn is_automatic() -> bool {
    !is_site_off() && Config::get_option(OPTION) != "N"
}

/// Somebody is connected to this computer, or about to be.
fn is_connected() -> bool {
    !crate::Connection::alive_conns().is_empty()
}

/// The user of this computer is connected to another one.
fn has_own_sessions() -> bool {
    !crate::updater::has_no_controlling_conns()
}

fn work(requests: Receiver<()>) {
    if let Some(folder) = std::env::current_exe()
        .ok()
        .as_deref()
        .and_then(Path::parent)
    {
        super::replace::remove_old(folder);
    }
    remove_setups(|version| !release::is_newer(version, super::version()));
    report_failed_setup();
    let mut next_check = Instant::now() + random(2 * MINUTE, 10 * MINUTE);
    let mut ready: Option<Release> = None;
    let mut failures = 0;
    // The user has asked for the `ready` version, which waits for the end of a connection.
    let mut is_pending = false;
    loop {
        let mut wait = next_check.saturating_duration_since(Instant::now());
        if is_pending {
            wait = CONNECTION_LOOK_INTERVAL;
        } else if ready.is_some() {
            wait = wait.min(LOOK_INTERVAL);
        }
        let asked = match requests.recv_timeout(wait) {
            Ok(()) => true,
            Err(RecvTimeoutError::Timeout) => false,
            Err(RecvTimeoutError::Disconnected) => return,
        };
        if is_pending && is_connected() {
            continue;
        }
        let is_due = Instant::now() >= next_check;
        if !asked && !is_pending && !is_automatic() {
            if is_due {
                next_check = Instant::now() + LOOK_INTERVAL;
            }
            // Nothing is going to happen by itself any more, so the card must not promise it.
            let mut state = state();
            if state.stage == Stage::Waiting {
                state.set(Stage::Idle);
            }
            continue;
        }
        if asked || (is_due && !is_pending) {
            match prepare() {
                Ok(release) => {
                    ready = release;
                    failures = 0;
                    next_check = Instant::now() + random(22 * HOUR, 26 * HOUR);
                }
                Err(err) => {
                    let pause = if err.offline {
                        HOUR
                    } else if err.is_passing {
                        failures += 1;
                        HOUR * release::hours_after(failures) as u32
                    } else {
                        random(22 * HOUR, 26 * HOUR)
                    };
                    next_check = Instant::now() + pause;
                    end(Some(err));
                    continue;
                }
            }
        }
        let Some(release) = &ready else {
            end(None);
            continue;
        };
        let (wanted, may_end_sessions) = {
            let mut state = state();
            let wanted = std::mem::take(&mut state.wanted) | std::mem::take(&mut is_pending);
            state.set(if wanted {
                Stage::Installing
            } else {
                Stage::Waiting
            });
            (wanted, state.may_end_sessions)
        };
        if let Err(err) = install(release, wanted, may_end_sessions) {
            if err.reason == CONNECTED {
                log::info!("Adadesk update: {}, waiting for the end", err.detail);
                state().wait_for_connection();
                is_pending = true;
                continue;
            }
            if err.reason == FILE {
                ready = None;
                next_check = next_check.min(Instant::now() + HOUR);
            }
            if wanted {
                let mut state = state();
                state.wanted = true; // so that the main window gets to see it
                if err.reason == SESSION {
                    state.last_request = None; // the answer to the question is not a second try
                }
            }
            end(Some(err));
        }
    }
}

/// Ends a job without an installation. Only who has asked sees an error.
fn end(err: Option<Failure>) {
    let mut state = state();
    match err {
        Some(err) => {
            log::error!("Adadesk update: {}: {}", err.reason, err.detail);
            if state.wanted {
                state.set_error(err.reason);
            } else {
                state.set(Stage::Idle);
            }
        }
        None if state.wanted => state.set_error(NOTHING_NEW),
        None => state.set(Stage::Idle),
    }
}

fn random(from: Duration, to: Duration) -> Duration {
    Duration::from_secs(rand::thread_rng().gen_range(from.as_secs()..=to.as_secs()))
}

/// Looks for a newer version and puts its setup file, checked, into our folder.
fn prepare() -> Result<Option<Release>, Failure> {
    state().set(Stage::Checking);
    let mut body = Vec::new();
    open_url(release::RELEASE_URL)?
        .take(release::MAX_RELEASE_BYTES + 1)
        .read_to_end(&mut body)
        .map_err(|err| failure(NETWORK, err).passing())?;
    let release =
        Release::parse(&body, release::PUBLIC_KEY).map_err(|err| failure(SIGNATURE, err))?;
    let current = super::version();
    if !release.is_newer_than(current) {
        log::info!(
            "Adadesk update: {} is published, {current} is running",
            release.version()
        );
        return Ok(None);
    }
    log::info!("Adadesk update: {} is available", release.version());
    state().version = release.version().to_owned();

    let folder = folder().map_err(|err| failure(DISK, err))?;
    let path = folder.join(release.setup_file_name());
    if path.exists() {
        state().set(Stage::Verifying);
        if open_verified(&path, &release).is_ok() {
            log::info!("Adadesk update: the file is already there");
            return Ok(Some(release));
        }
    }
    remove_setups(|_| true);
    state().set(Stage::Downloading);
    if let Err(err) = download(&path, &release) {
        remove_file(&path);
        return Err(err);
    }
    state().set(Stage::Verifying);
    // Between two releases the site may for a moment give the file of one and the digest of the other.
    open_verified(&path, &release).map_err(Failure::passing)?;
    log::info!(
        "Adadesk update: {} is downloaded and verified",
        path.display()
    );
    Ok(Some(release))
}

fn open_url(url: &str) -> Result<Response, Failure> {
    match follow(url, TlsType::Rustls) {
        // An older Windows may know a certificate that Rustls does not accept, and a proxy the
        // other way round. A fresh Windows stores the root certificate of our site only when its own
        // check, which is the second one, needs it. Neither of the two accepts a wrong certificate.
        Err(err) if err.offline => {
            log::info!("Adadesk update: {}; trying the TLS of Windows", err.detail);
            follow(url, TlsType::NativeTls)
        }
        result => result,
    }
}

/// Opens `url`, following redirects by hand: only to our own host, only with https.
fn follow(url: &str, tls_type: TlsType) -> Result<Response, Failure> {
    let client = crate::hbbs_http::create_http_client_without_redirects(
        tls_type,
        CONNECT_TIMEOUT,
        READ_TIMEOUT,
    );
    let mut url = url.to_owned();
    let mut followed = 0;
    loop {
        let response = client
            .get(&url)
            .header(
                USER_AGENT,
                format!("Adadesk/{} (guncelleme)", super::version()),
            )
            .send()
            .map_err(|err| Failure {
                offline: err.is_connect() || err.is_timeout(),
                // With the causes: the error itself does not say that it was the certificate.
                ..failure(NETWORK, format!("{:#}", anyhow::Error::from(err))).passing()
            })?;
        // Without a usable proxy setting the client is a default one, which follows by itself.
        if !release::is_same_url(&url, response.url()) {
            return Err(failure(NETWORK, "redirected without being asked"));
        }
        let status = response.status();
        if status.is_success() {
            return Ok(response);
        }
        if !status.is_redirection() {
            let err = failure(NETWORK, format!("{url} answered {status}"));
            return Err(if status.is_server_error() {
                err.passing()
            } else {
                err
            });
        }
        let location = response
            .headers()
            .get(LOCATION)
            .and_then(|location| location.to_str().ok())
            .ok_or_else(|| failure(NETWORK, "a redirect without an address"))?;
        url = release::redirect(&url, location, followed).map_err(|err| failure(NETWORK, err))?;
        followed += 1;
    }
}

fn download(path: &Path, release: &Release) -> Result<(), Failure> {
    let started = Instant::now();
    let mut response = open_url(release::SETUP_URL)?;
    let length = response.content_length();
    let is_too_long = |length: u64| length > release::MAX_SETUP_BYTES;
    if length.is_some_and(is_too_long) {
        return Err(failure(NETWORK, "the setup file is too long"));
    }
    let expected = length.or(release.size()).unwrap_or_default();
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(path)
        .map_err(|err| failure(DISK, err))?;
    let mut buffer = vec![0u8; 64 * 1024];
    let mut received = 0u64;
    loop {
        let count = response
            .read(&mut buffer)
            .map_err(|err| failure(NETWORK, err).passing())?;
        if count == 0 {
            break;
        }
        received += count as u64;
        if is_too_long(received) {
            return Err(failure(NETWORK, "the setup file is too long"));
        }
        if started.elapsed() > DOWNLOAD_TIMEOUT {
            return Err(failure(NETWORK, "the download takes too long"));
        }
        file.write_all(&buffer[..count])
            .map_err(|err| failure(DISK, err))?;
        if expected > 0 {
            state().percent = Some((received * 100 / expected).min(100));
        }
    }
    file.sync_all().map_err(|err| failure(DISK, err))
}

/// Locks the file against writing, renaming and deleting, then compares what is in it with the
/// signed digest. As long as the answer lives, the path leads to the very bytes that were checked.
/// A file that does not fit is deleted.
fn open_verified(path: &Path, release: &Release) -> Result<File, Failure> {
    let mut file = open_locked(path).map_err(|err| failure(FILE, err))?;
    let actual = file
        .seek(SeekFrom::Start(0))
        .and_then(|_| sha256_reader_hex(&mut file))
        .map_err(|err| failure(FILE, err))?;
    if !release.has_digest(&actual) {
        drop(file);
        remove_file(path);
        return Err(failure(
            FILE,
            format!(
                "{} has the digest {actual} instead of {}, deleted",
                path.display(),
                release.digest()
            ),
        ));
    }
    Ok(file)
}

fn open_locked(path: &Path) -> ResultType<File> {
    let file = OpenOptions::new()
        .read(true)
        .share_mode(FILE_SHARE_READ)
        .custom_flags(FILE_FLAG_OPEN_REPARSE_POINT)
        .open(path)?;
    let metadata = file.metadata()?;
    if !metadata.is_file() || is_reparse_point(&metadata) {
        bail!("{} is not a regular file", path.display());
    }
    Ok(file)
}

fn is_reparse_point(metadata: &fs::Metadata) -> bool {
    metadata.file_attributes() & FILE_ATTRIBUTE_REPARSE_POINT != 0
}

/// Starts the setup with `--update`. Unless the user `wanted` it, only while nobody would notice.
/// Returns without an error when it is not the time yet; on success this process is ended.
fn install(release: &Release, wanted: bool, may_end_sessions: bool) -> Result<(), Failure> {
    let folder = folder().map_err(|err| failure(DISK, err))?;
    if !wanted && !is_quiet_moment(&folder, release) {
        return Ok(());
    }
    let path = folder.join(release.setup_file_name());
    let file = open_verified(&path, release)?;
    // Checking takes a moment, so look again.
    if wanted {
        if is_connected() {
            return Err(failure(CONNECTED, "somebody is connected"));
        }
        // The download may have taken half an hour since the button was pressed.
        if !may_end_sessions && has_own_sessions() {
            return Err(failure(SESSION, "the user has opened a session meanwhile"));
        }
    } else if !is_quiet_moment(&folder, release) {
        return Ok(());
    }
    if let Err(err) = save_attempt(&folder, release, wanted) {
        // Without it a failing setup would be started again and again.
        if !wanted {
            return Err(failure(DISK, err));
        }
        log::warn!("Adadesk update: failed to save the attempt: {err}");
    }
    state().set(Stage::Installing);
    log::info!(
        "Adadesk update: installing {}, {}",
        release.version(),
        if wanted {
            "as requested"
        } else {
            "automatically"
        }
    );
    launch(&path).map_err(|err| failure(INSTALL, err))?;
    drop(file);
    std::thread::sleep(INSTALL_TIMEOUT);
    Err(failure(INSTALL, "the setup has not replaced this version"))
}

fn launch(path: &Path) -> ResultType<()> {
    let Some(path) = path.to_str().filter(|path| !path.contains('"')) else {
        bail!("unusable path {}", path.display());
    };
    let command = format!("\"{path}\" --update");
    if command.encode_utf16().count() > MAX_COMMAND {
        bail!("the path is too long: {path}");
    }
    let Some(session_id) = get_current_process_session_id() else {
        bail!("no session");
    };
    let process = crate::platform::launch_privileged_process(session_id, &command)?;
    if process.is_null() {
        bail!("the setup could not be started");
    }
    unsafe { winapi::um::handleapi::CloseHandle(process) };
    Ok(())
}

/// Nobody is connected in either direction, no window of Adadesk is open in any session, and this
/// version has not just been tried.
fn is_quiet_moment(folder: &Path, release: &Release) -> bool {
    if !crate::updater::has_no_active_conns() || is_window_open() {
        return false;
    }
    let last = last_attempt(folder);
    let last = last.as_ref().map(Attempt::version_and_time);
    release::may_attempt(last, release.version(), get_time() / 1000)
}

/// Whether this version has just been installed by the service, with all its files. For the tray,
/// which may only read.
pub fn has_just_updated() -> bool {
    last_outcome().is_some_and(|(is_installed, _)| is_installed)
}

/// The setup has stopped the service that started it. If that one comes back instead of the new
/// version, or a mixture of both, who has pressed the button gets to know.
fn report_failed_setup() {
    if let Some((false, attempt)) = last_outcome() {
        log::error!(
            "Adadesk update: {} was not installed, or not all of it",
            attempt.version
        );
        if attempt.wanted {
            state().set_error(INSTALL);
        }
    }
}

fn last_outcome() -> Option<(bool, Attempt)> {
    let program = std::env::current_exe().ok()?.parent()?.to_owned();
    let folder = program.join(FOLDER);
    let attempt = last_attempt(&folder)?;
    let is_partial = super::replace::is_unfinished(&program);
    let now = get_time() / 1000;
    let last = Some(attempt.version_and_time());
    let is_installed = release::outcome(last, super::version(), now, is_partial)?;
    Some((is_installed, attempt))
}

fn is_window_open() -> bool {
    let name = format!("{}.exe", crate::get_app_name()).to_lowercase();
    System::new_all()
        .processes()
        .values()
        .any(|process| process.name().to_lowercase() == name && release::has_window(process.cmd()))
}

struct Attempt {
    version: String,
    time: i64,
    /// The user has asked for it. Not in the file of 1.6.
    wanted: bool,
}

impl Attempt {
    fn version_and_time(&self) -> (&str, i64) {
        (&self.version, self.time)
    }
}

fn last_attempt(folder: &Path) -> Option<Attempt> {
    let text = fs::read_to_string(folder.join(ATTEMPT_FILE)).ok()?;
    let last: Value = hbb_common::serde_json::from_str(&text).ok()?;
    Some(Attempt {
        version: last.get("surum")?.as_str()?.to_owned(),
        time: last.get("zaman")?.as_i64()?,
        wanted: last.get("istendi").and_then(Value::as_bool) == Some(true),
    })
}

fn save_attempt(folder: &Path, release: &Release, wanted: bool) -> std::io::Result<()> {
    let attempt =
        json!({"surum": release.version(), "zaman": get_time() / 1000, "istendi": wanted});
    fs::write(folder.join(ATTEMPT_FILE), attempt.to_string())
}

/// Our folder below the installed program, where only administrators may write. Created if needed.
fn folder() -> ResultType<PathBuf> {
    let exe = std::env::current_exe()?;
    let Some(folder) = exe.parent().map(|parent| parent.join(FOLDER)) else {
        bail!("no folder for {}", exe.display());
    };
    if !folder.exists() {
        fs::create_dir(&folder)?;
    }
    let metadata = fs::symlink_metadata(&folder)?;
    if !metadata.is_dir() || is_reparse_point(&metadata) {
        bail!("{} is not a regular folder", folder.display());
    }
    Ok(folder)
}

/// Deletes the setup files in our folder whose version is `unwanted`.
fn remove_setups(unwanted: impl Fn(&str) -> bool) {
    let entries = match folder().and_then(|folder| Ok(fs::read_dir(folder)?)) {
        Ok(entries) => entries,
        Err(err) => {
            log::error!("Adadesk update: {err}");
            return;
        }
    };
    for entry in entries.flatten() {
        let name = entry.file_name();
        if name
            .to_str()
            .and_then(release::version_in_file_name)
            .is_some_and(|version| unwanted(version))
        {
            remove_file(&entry.path());
        }
    }
}

fn remove_file(path: &Path) {
    match fs::remove_file(path) {
        Ok(()) => log::info!("Adadesk update: {} deleted", path.display()),
        Err(err) if err.kind() == std::io::ErrorKind::NotFound => {}
        Err(err) => log::warn!("Adadesk update: {} not deleted: {err}", path.display()),
    }
}
