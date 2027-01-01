//! Tells our own site which computer this is and who was connected to it for how long; what exactly
//! is in `record.rs`. A thread of the process that takes the incoming connections does it: the
//! `--server` of an installed Adadesk, otherwise the program itself. There is only one at a time, so
//! nothing is told twice. A connection only puts its record into a queue and never waits for it: one
//! thread keeps the records in a file, another one sends them, which may take long.
//! Nothing that is in a record gets into the log.

use super::{
    record::{self, Backoff, Connection, Device, Journal, Message, Outcome, Route},
    release, upgrade, version,
};
use crate::platform::is_cur_exe_the_installed;
use hbb_common::{
    anyhow, bail, config::Config, get_time, log, machine_uid, tls::TlsType, ResultType,
};
use reqwest::header::{CONTENT_TYPE, RETRY_AFTER, USER_AGENT};
use std::{
    fs::{self, File},
    io::{ErrorKind, Read},
    sync::{
        mpsc::{channel, sync_channel, Receiver, RecvTimeoutError, Sender},
        Mutex, MutexGuard, OnceLock,
    },
    time::{Duration, Instant},
};
use windows::Win32::{
    NetworkManagement::{
        IpHelper::{
            FreeMibTable, GetIfEntry2, GetIfTable2, GetIpForwardTable2, GetIpInterfaceEntry,
            InitializeIpInterfaceEntry, MIB_IF_ROW2, MIB_IF_TABLE2, MIB_IPFORWARD_ROW2,
            MIB_IPFORWARD_TABLE2, MIB_IPINTERFACE_ROW,
        },
        Ndis::IfOperStatusUp,
    },
    Networking::WinSock::AF_UNSPEC,
    System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX},
};
use winreg::{enums::HKEY_LOCAL_MACHINE, RegKey};

/// In the config folder of this process, see `Journal`.
const JOURNAL_FILE: &str = "bekleyen-kayitlar.txt";
/// More than it can get.
const MAX_JOURNAL_BYTES: u64 = 1024 * 1024;
/// How often it is written: what is missing at most of the duration after a power cut.
const SAVE_INTERVAL: Duration = Duration::from_secs(30);
/// The id comes from the server, which takes a moment when Adadesk is started for the first time.
const FIRST_LOOK: Duration = Duration::from_secs(20);
/// How often to look whether something about the device has changed.
const LOOK_INTERVAL: Duration = Duration::from_secs(10 * 60);
/// The longest sleep: what has been blocked is looked at again.
const MAX_SLEEP: Duration = Duration::from_secs(60 * 60);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(10);
const TIMEOUT: Duration = Duration::from_secs(15);
/// Windows may have to download the root certificate first.
const WINDOWS_TLS_TIMEOUT: Duration = Duration::from_secs(30);

enum Event {
    Started(Connection, Instant),
    Ended(Connection, Duration),
}

static EVENTS: OnceLock<Sender<Event>> = OnceLock::new();
static JOURNAL: Mutex<Journal> = Mutex::new(Journal::new());

fn journal() -> MutexGuard<'static, Journal> {
    JOURNAL
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner())
}

fn now() -> i64 {
    get_time() / 1000
}

/// Called, once or more, where the incoming connections are about to be taken.
pub fn start() {
    // Without a limit: a lost end would make a connection last for days. There are never more than
    // authorized connections while the file is written.
    let (sender, receiver) = channel();
    if EVENTS.set(sender).is_err() {
        return;
    }
    if let Err(err) = std::thread::Builder::new()
        .name("adadesk-record".to_owned())
        .spawn(move || keep(receiver))
    {
        log::error!("Adadesk record: failed to start: {err}");
    }
}

/// An incoming connection, from when it has been accepted until this is dropped.
pub struct Session {
    connection: Connection,
    since: Instant,
}

impl Session {
    /// See `Connection::new`.
    pub fn start(peer: &str, ip: &str, is_relayed: bool, kind: &str) -> Option<Self> {
        let connection = Connection::new(&Config::get_id(), peer, ip, is_relayed, kind, version())?;
        let since = Instant::now();
        queue(Event::Started(connection.clone(), since));
        Some(Self { connection, since })
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        queue(Event::Ended(self.connection.clone(), self.since.elapsed()));
    }
}

fn queue(event: Event) {
    let Some(events) = EVENTS.get() else {
        return;
    };
    if events.send(event).is_err() {
        log::warn!("Adadesk record: a connection is not told, nobody takes it");
    }
}

/// Takes the records in and keeps them in the file.
fn keep(events: Receiver<Event>) {
    *journal() = Journal::parse(&read_journal(), now());
    let (wake, wakes) = sync_channel(1);
    if let Err(err) = std::thread::Builder::new()
        .name("adadesk-report".to_owned())
        .spawn(move || Reporter::new().work(wakes))
    {
        log::error!("Adadesk record: failed to start sending: {err}");
    }
    loop {
        let event = if journal().has_running() {
            events.recv_timeout(SAVE_INTERVAL)
        } else {
            events.recv().map_err(|_| RecvTimeoutError::Disconnected)
        };
        let mut journal = journal();
        let is_new = match event {
            Ok(Event::Started(connection, since)) => {
                journal.start(connection, since);
                true
            }
            Ok(Event::Ended(connection, duration)) => {
                journal.end(connection, duration);
                true
            }
            Err(RecvTimeoutError::Timeout) => false,
            Err(RecvTimeoutError::Disconnected) => return,
        };
        save(&mut journal);
        drop(journal);
        if is_new {
            // If it is full, the other thread is about to look anyway.
            wake.try_send(()).ok();
        }
    }
}

/// "" if there is none.
fn read_journal() -> String {
    let mut text = Vec::new();
    match File::open(Config::path(JOURNAL_FILE)) {
        Ok(file) => {
            if let Err(err) = file.take(MAX_JOURNAL_BYTES).read_to_end(&mut text) {
                log::warn!("Adadesk record: failed to read the file: {err}");
            }
        }
        Err(err) if err.kind() == ErrorKind::NotFound => {}
        Err(err) => log::warn!("Adadesk record: failed to open the file: {err}"),
    }
    String::from_utf8_lossy(&text).into_owned()
}

/// There is no file while nothing is waiting.
fn save(journal: &mut Journal) {
    let lost = journal.trim(now());
    if lost > 0 {
        log::warn!("Adadesk record: gave up {lost} connections, too old or too many");
    }
    let path = Config::path(JOURNAL_FILE);
    let text = journal.to_text(now());
    let result = if text.is_empty() {
        fs::remove_file(path)
    } else {
        // The old one stays whole if the computer is switched off meanwhile.
        let new = path.with_extension("yeni");
        fs::write(&new, text).and_then(|_| fs::rename(new, path))
    };
    match result {
        Err(err) if err.kind() != ErrorKind::NotFound => {
            log::warn!("Adadesk record: failed to save the file: {err}")
        }
        _ => {}
    }
}

/// Tells the site, one after the other.
struct Reporter {
    known: Option<Device>,
    reported: Option<(Device, Instant)>,
    next_look: Instant,
    backoff: Backoff,
}

impl Reporter {
    fn new() -> Self {
        let now = Instant::now();
        let next_look = now + FIRST_LOOK;
        Self {
            known: None,
            reported: None,
            next_look,
            // What is left of an earlier run comes after the device.
            backoff: Backoff::new(now, next_look),
        }
    }

    fn work(mut self, wakes: Receiver<()>) {
        loop {
            let now = Instant::now();
            let message = journal().next(now);
            let mut next = self.next_look.min(now + MAX_SLEEP);
            if message.is_some() {
                next = next.min(self.backoff.next());
            }
            match wakes.recv_timeout(next.saturating_duration_since(now)) {
                Ok(()) => self.backoff.wake(Instant::now()),
                Err(RecvTimeoutError::Timeout) if Instant::now() >= self.next_look => self.look(),
                Err(RecvTimeoutError::Timeout) => {
                    if let Some(message) = message {
                        if Instant::now() >= self.backoff.next() {
                            self.tell(&message);
                        }
                    }
                }
                Err(RecvTimeoutError::Disconnected) => return,
            }
        }
    }

    /// Whether there is something new about the device.
    fn look(&mut self) {
        let device = this_device(self.known.as_ref());
        let last = self
            .reported
            .as_ref()
            .map(|(device, time)| (device, time.elapsed()));
        let mut pause = LOOK_INTERVAL;
        if device.is_due(last) {
            let (outcome, retry_after) = self.tell_device(&device);
            pause = match outcome {
                Outcome::Blocked | Outcome::Refused => record::BLOCKED_PAUSE,
                Outcome::Delivered => LOOK_INTERVAL,
                _ => record::pause(1, retry_after).max(LOOK_INTERVAL),
            };
        }
        self.known = Some(device);
        self.next_look = Instant::now() + pause;
    }

    fn tell_device(&mut self, device: &Device) -> (Outcome, Option<Duration>) {
        let answer = send("device", record::DEVICE_URL, |secret| {
            device.body(version(), secret)
        });
        if answer.0 == Outcome::Delivered {
            self.reported = Some((device.clone(), Instant::now()));
            journal().unblock(&device.id);
        }
        answer
    }

    fn tell(&mut self, message: &Message) {
        let send = || {
            send("connection", record::CONNECTION_URL, |secret| {
                Some(message.body(secret, now()))
            })
        };
        let mut answer = send();
        if answer.0 == Outcome::UnknownDevice {
            // The number may have been changed since the connection.
            let device = Device {
                id: message.id().to_owned(),
                ..this_device(self.known.as_ref())
            };
            answer = self.tell_device(&device);
            match answer.0 {
                Outcome::Delivered => answer = send(),
                // That is about the device, the connection is kept.
                Outcome::Refused => answer.0 = Outcome::Blocked,
                _ => {}
            }
        }
        let (outcome, retry_after) = answer;
        let now = Instant::now();
        {
            let mut journal = journal();
            journal.finish(message, outcome);
            if outcome == Outcome::Blocked {
                journal.block(message.id(), now);
            }
            save(&mut journal);
        }
        match outcome {
            Outcome::Delivered | Outcome::Refused => self.backoff.succeed(now),
            // The others of this id wait already.
            Outcome::Blocked if retry_after.is_none() => self.backoff.succeed(now),
            _ => self.backoff.fail(now, retry_after),
        }
    }
}

/// Stays the same when Adadesk is installed again. `None` while Windows does not tell it: another
/// one would not be taken by the site later.
fn secret() -> Option<&'static str> {
    static SECRET: OnceLock<String> = OnceLock::new();
    if SECRET.get().is_none() {
        match machine_uid::get() {
            Ok(id) => match record::secret(&id) {
                Some(secret) => {
                    SECRET.set(secret).ok();
                }
                None => log::warn!("Adadesk record: the id of the computer is empty"),
            },
            Err(err) => log::warn!("Adadesk record: the computer has no id: {err}"),
        }
    }
    SECRET.get().map(String::as_str)
}

/// One try, with how long the site wants to be left alone. Like the updates: first Rustls, and if
/// that gets no connection, the TLS of Windows, which fetches a root certificate that a fresh
/// Windows has not stored yet. Neither of the two accepts a wrong certificate. The site takes the
/// same record twice for one.
fn send(
    name: &str,
    url: &str,
    body: impl Fn(&str) -> Option<String>,
) -> (Outcome, Option<Duration>) {
    // Made for each of the two, the first one may take a while.
    let body = || secret().and_then(&body);
    let Some(first) = body() else {
        return (Outcome::Failed, None);
    };
    let answer = match post(url, &first, TlsType::Rustls, TIMEOUT) {
        Err(err) if is_offline(&err) => {
            log::info!(
                "Adadesk record: {}; trying the TLS of Windows",
                reason(&err)
            );
            let second = body().unwrap_or(first);
            post(url, &second, TlsType::NativeTls, WINDOWS_TLS_TIMEOUT)
        }
        result => result,
    };
    match answer {
        Ok((status, retry_after)) => {
            let outcome = record::outcome(status);
            log::info!("Adadesk record: {name}: the site answered {status}, {outcome:?}");
            (outcome, retry_after)
        }
        Err(err) => {
            log::warn!("Adadesk record: {name}: {}", reason(&err));
            (Outcome::Failed, None)
        }
    }
}

fn post(
    url: &str,
    body: &str,
    tls_type: TlsType,
    timeout: Duration,
) -> ResultType<(u16, Option<Duration>)> {
    let client = crate::hbbs_http::create_http_client_without_redirects_strict(
        tls_type,
        CONNECT_TIMEOUT,
        timeout,
    )?;
    let response = client
        .post(url)
        .header(USER_AGENT, format!("Adadesk/{} (kayit)", version()))
        .header(CONTENT_TYPE, "application/json")
        .body(body.to_owned())
        .send()?;
    if !release::is_same_url(url, response.url()) {
        bail!("redirected without being asked");
    }
    let retry_after = response
        .headers()
        .get(RETRY_AFTER)
        .and_then(|seconds| seconds.to_str().ok()?.parse().ok())
        .map(Duration::from_secs);
    Ok((response.status().as_u16(), retry_after))
}

fn is_offline(err: &anyhow::Error) -> bool {
    err.downcast_ref::<reqwest::Error>()
        .is_some_and(|err| err.is_connect() || err.is_timeout())
}

/// The innermost cause says what it was, such as the certificate.
fn reason(err: &anyhow::Error) -> String {
    err.root_cause().to_string()
}

/// What cannot be seen right now, without a network or with nobody logged in, stays as it was
/// `before`: that is no change worth telling.
fn this_device(before: Option<&Device>) -> Device {
    let or_before = |new: String, old: fn(&Device) -> &String| match before {
        Some(before) if new.is_empty() => old(before).clone(),
        _ => new,
    };
    let windows = |name| registry(r"SOFTWARE\Microsoft\Windows NT\CurrentVersion", name);
    Device {
        id: Config::get_id(),
        is_installed: is_cur_exe_the_installed(),
        name: crate::whoami_hostname(),
        system: record::system_name(
            &windows("ProductName"),
            &windows("DisplayVersion"),
            &windows("CurrentBuildNumber"),
        ),
        processor: registry(
            r"HARDWARE\DESCRIPTION\System\CentralProcessor\0",
            "ProcessorNameString",
        ),
        memory_mb: memory_mb(),
        mac: or_before(mac_address(), |device| &device.mac),
        language: or_before(upgrade::language().unwrap_or_default(), |device| {
            &device.language
        }),
    }
}

/// "" if it is not there.
fn registry(key: &str, name: &str) -> String {
    RegKey::predef(HKEY_LOCAL_MACHINE)
        .open_subkey(key)
        .and_then(|key| key.get_value(name))
        .unwrap_or_default()
}

fn memory_mb() -> u64 {
    let mut status = MEMORYSTATUSEX {
        dwLength: std::mem::size_of::<MEMORYSTATUSEX>() as u32,
        ..Default::default()
    };
    match unsafe { GlobalMemoryStatusEx(&mut status) } {
        Ok(()) => status.ullTotalPhys / (1024 * 1024),
        Err(err) => {
            log::warn!("Adadesk record: the size of the memory is not known: {err}");
            0
        }
    }
}

fn mac_address() -> String {
    let routes: Vec<Route> = default_routes().iter().filter_map(route).collect();
    if routes.is_empty() {
        return String::new();
    }
    record::mac_address(routes, &hardware_addresses())
}

/// The ways to the internet that Windows knows, IPv4 and IPv6. Nothing is sent for it.
fn default_routes() -> Vec<MIB_IPFORWARD_ROW2> {
    let mut table: *mut MIB_IPFORWARD_TABLE2 = std::ptr::null_mut();
    if unsafe { GetIpForwardTable2(AF_UNSPEC, &mut table) }.is_err() || table.is_null() {
        return Vec::new();
    }
    // `Table` is declared with one row, `NumEntries` follow one another there.
    unsafe {
        let first = std::ptr::addr_of!((*table).Table).cast::<MIB_IPFORWARD_ROW2>();
        let rows = std::slice::from_raw_parts(first, (*table).NumEntries as usize)
            .iter()
            .filter(|row| row.DestinationPrefix.PrefixLength == 0)
            .copied()
            .collect();
        FreeMibTable(table.cast());
        rows
    }
}

/// `None` if its adapter is not connected.
fn route(row: &MIB_IPFORWARD_ROW2) -> Option<Route> {
    let mut adapter = MIB_IF_ROW2 {
        InterfaceLuid: row.InterfaceLuid,
        ..Default::default()
    };
    if unsafe { GetIfEntry2(&mut adapter) }.is_err() || adapter.OperStatus != IfOperStatusUp {
        return None;
    }
    // Windows adds up the two to compare the routes.
    let mut interface = MIB_IPINTERFACE_ROW::default();
    let interface_metric = unsafe {
        InitializeIpInterfaceEntry(&mut interface);
        interface.Family = row.DestinationPrefix.Prefix.si_family;
        interface.InterfaceLuid = row.InterfaceLuid;
        if GetIpInterfaceEntry(&mut interface).is_err() {
            return None;
        }
        interface.Metric
    };
    Some(Route {
        metric: row.Metric.saturating_add(interface_metric),
        address: address(&adapter),
        is_hardware: is_hardware(&adapter),
    })
}

fn hardware_addresses() -> Vec<Vec<u8>> {
    let mut table: *mut MIB_IF_TABLE2 = std::ptr::null_mut();
    if unsafe { GetIfTable2(&mut table) }.is_err() || table.is_null() {
        return Vec::new();
    }
    unsafe {
        let first = std::ptr::addr_of!((*table).Table).cast::<MIB_IF_ROW2>();
        let addresses = std::slice::from_raw_parts(first, (*table).NumEntries as usize)
            .iter()
            .filter(|adapter| is_hardware(adapter))
            .map(address)
            .collect();
        FreeMibTable(table.cast());
        addresses
    }
}

fn address(adapter: &MIB_IF_ROW2) -> Vec<u8> {
    adapter
        .PhysicalAddress
        .iter()
        .take(adapter.PhysicalAddressLength as usize)
        .copied()
        .collect()
}

/// The first bit is `HardwareInterface`.
fn is_hardware(adapter: &MIB_IF_ROW2) -> bool {
    adapter.InterfaceAndOperStatusFlags._bitfield & 1 != 0
}
