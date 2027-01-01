//! Tells our own site which computer this is and who was connected to it for how long; what exactly
//! is in `record.rs`. A thread of the process that takes the incoming connections does it: the
//! `--server` of an installed Adadesk, otherwise the program itself. There is only one at a time, so
//! nothing is told twice. A connection only puts its record into a queue and never waits for it.
//! Nothing that is in a record gets into the log.

use super::{
    record::{self, Connection, Device, Outcome, Route, Unfinished},
    release, update, upgrade, version,
};
use crate::platform::is_cur_exe_the_installed;
use hbb_common::{anyhow, bail, config::Config, log, tls::TlsType, ResultType};
use reqwest::header::{CONTENT_TYPE, USER_AGENT};
use std::{
    fs::{self, File},
    io::{ErrorKind, Read},
    sync::{
        mpsc::{sync_channel, Receiver, RecvTimeoutError, SyncSender},
        OnceLock,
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

/// What does not fit any more is lost, which takes an hour without the site and many connections.
const QUEUE: usize = 64;
/// In the config folder of this process, see `Unfinished`.
const UNFINISHED_FILE: &str = "acik-oturumlar.txt";
const MAX_UNFINISHED_BYTES: u64 = 256 * 1024;
/// How often it is written: what is missing at most of the duration after a power cut.
const SAVE_INTERVAL: Duration = Duration::from_secs(30);
/// The id comes from the server, which takes a moment when Adadesk is started for the first time.
const FIRST_LOOK: Duration = Duration::from_secs(20);
/// How often to look whether something about the device has changed.
const LOOK_INTERVAL: Duration = Duration::from_secs(10 * 60);
/// After the site has refused the device.
const REFUSED_INTERVAL: Duration = Duration::from_secs(6 * 60 * 60);
const CONNECT_TIMEOUT: Duration = Duration::from_secs(10);
const TIMEOUT: Duration = Duration::from_secs(15);
/// Windows may have to download the root certificate first.
const WINDOWS_TLS_TIMEOUT: Duration = Duration::from_secs(30);

enum Event {
    Started(Connection, Instant),
    Ended(Connection, Duration),
}

static EVENTS: OnceLock<SyncSender<Event>> = OnceLock::new();

/// Called, once or more, where the incoming connections are about to be taken.
pub fn start() {
    let (sender, receiver) = sync_channel(QUEUE);
    if EVENTS.set(sender).is_err() {
        return;
    }
    if let Err(err) = std::thread::Builder::new()
        .name("adadesk-record".to_owned())
        .spawn(move || work(receiver))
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
        let connection = Connection::new(&Config::get_id(), peer, ip, is_relayed, kind)?;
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
    if events.try_send(event).is_err() {
        log::warn!("Adadesk record: a connection is not told, too many are waiting");
    }
}

fn work(events: Receiver<Event>) {
    for body in record::unfinished_in(&read_unfinished()) {
        tell("end of an earlier connection", body);
    }
    let mut unfinished = Unfinished::default();
    save_unfinished(&unfinished);
    let mut next_look = Instant::now() + FIRST_LOOK;
    let mut known: Option<Device> = None;
    let mut reported: Option<(Device, Instant)> = None;
    loop {
        let mut wait = next_look.saturating_duration_since(Instant::now());
        if !unfinished.is_empty() {
            wait = wait.min(SAVE_INTERVAL);
        }
        match events.recv_timeout(wait) {
            Ok(Event::Started(connection, since)) => {
                let body = connection.started(version());
                unfinished.start(connection, since);
                save_unfinished(&unfinished);
                tell("start of a connection", &body);
            }
            Ok(Event::Ended(connection, duration)) => {
                unfinished.end(&connection, duration);
                save_unfinished(&unfinished);
                let body = connection.ended(version(), duration);
                tell("end of a connection", &body);
                unfinished.remove(&connection);
                save_unfinished(&unfinished);
            }
            Err(RecvTimeoutError::Timeout) => {
                if !unfinished.is_empty() {
                    save_unfinished(&unfinished);
                }
                if Instant::now() < next_look {
                    continue;
                }
                let device = this_device(known.as_ref());
                let last = reported
                    .as_ref()
                    .map(|(device, time)| (device, time.elapsed()));
                let mut pause = LOOK_INTERVAL;
                if device.is_due(last) {
                    match device
                        .body(version())
                        .map(|body| send("device", record::DEVICE_URL, &body))
                    {
                        Some(Outcome::Delivered) => {
                            reported = Some((device.clone(), Instant::now()))
                        }
                        Some(Outcome::Refused) => pause = REFUSED_INTERVAL,
                        Some(Outcome::Failed) | None => {}
                    }
                }
                known = Some(device);
                next_look = Instant::now() + pause;
            }
            Err(RecvTimeoutError::Disconnected) => return,
        }
    }
}

/// With a few tries.
fn tell(name: &str, body: &str) {
    let outcome = record::deliver(
        || send(name, record::CONNECTION_URL, body),
        std::thread::sleep,
    );
    if outcome != Outcome::Delivered {
        log::warn!("Adadesk record: gave up on the {name}");
    }
}

/// "" if there is none.
fn read_unfinished() -> String {
    let mut text = String::new();
    match File::open(Config::path(UNFINISHED_FILE)) {
        Ok(file) => {
            if let Err(err) = file.take(MAX_UNFINISHED_BYTES).read_to_string(&mut text) {
                log::warn!("Adadesk record: failed to read the unfinished connections: {err}");
            }
        }
        Err(err) if err.kind() == ErrorKind::NotFound => {}
        Err(err) => {
            log::warn!("Adadesk record: failed to open the unfinished connections: {err}")
        }
    }
    text
}

/// There is no file while nobody is connected.
fn save_unfinished(unfinished: &Unfinished) {
    let path = Config::path(UNFINISHED_FILE);
    let result = if unfinished.is_empty() {
        fs::remove_file(path)
    } else {
        fs::write(path, unfinished.to_text(version()))
    };
    match result {
        Err(err) if err.kind() != ErrorKind::NotFound => {
            log::warn!("Adadesk record: failed to save the unfinished connections: {err}")
        }
        _ => {}
    }
}

/// One try. Like the updates: first Rustls, and if that gets no connection, the TLS of Windows,
/// which fetches a root certificate that a fresh Windows has not stored yet. Neither of the two
/// accepts a wrong certificate. The site takes the same record twice for one.
fn send(name: &str, url: &str, body: &str) -> Outcome {
    if update::is_site_off() {
        return Outcome::Refused;
    }
    let status = match post(url, body, TlsType::Rustls, TIMEOUT) {
        Err(err) if is_offline(&err) => {
            log::info!(
                "Adadesk record: {}; trying the TLS of Windows",
                reason(&err)
            );
            post(url, body, TlsType::NativeTls, WINDOWS_TLS_TIMEOUT)
        }
        result => result,
    };
    match status {
        Ok(status) => {
            log::info!("Adadesk record: {name}: the site answered {status}");
            record::outcome(status)
        }
        Err(err) => {
            log::warn!("Adadesk record: {name}: {}", reason(&err));
            Outcome::Failed
        }
    }
}

fn post(url: &str, body: &str, tls_type: TlsType, timeout: Duration) -> ResultType<u16> {
    let client = crate::hbbs_http::create_http_client_without_redirects_strict(
        tls_type,
        CONNECT_TIMEOUT.min(timeout),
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
    Ok(response.status().as_u16())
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
