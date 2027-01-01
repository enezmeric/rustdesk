//! What our own site gets to know about this computer and about who was connected to it: the two
//! bodies, their limits, what is kept until the site has it, when to try again. No Windows or network in here, so that all of it is
//! tested on any system; `report.rs` does the rest. The site refuses a body in which a single field
//! is missing, unknown or malformed (`site/src/kayit.js`).

use super::release::is_version;
use hbb_common::{
    rand,
    serde_json::{self, json, Value},
};
use sha2::{Digest, Sha256};
use std::{
    net::IpAddr,
    time::{Duration, Instant},
};

pub const DEVICE_URL: &str = "https://adadesk.kktc.co/kayit/cihaz";
pub const CONNECTION_URL: &str = "https://adadesk.kktc.co/kayit/oturum";

/// The site takes no longer body.
const MAX_BODY: usize = 2 * 1024;
const MAX_NAME: usize = 64;
const MAX_TEXT: usize = 96;
const MAX_MEMORY_MB: u64 = 1 << 26;
const MAX_SECONDS: u64 = 30 * 24 * 60 * 60;
/// Ids have 9 or 10 digits, unless the user has chosen another one.
const MAX_ID: usize = 32;
/// Of the connections that wait for the site, and for how many seconds.
const MAX_ENTRIES: usize = 200;
const MAX_AGE: i64 = 30 * 24 * 60 * 60;

const DEVICE_INTERVAL: Duration = Duration::from_secs(24 * 60 * 60);

/// Before the next try, longer after each failure in a row.
const PAUSES: [Duration; 5] = [
    Duration::from_secs(5),
    Duration::from_secs(30),
    Duration::from_secs(2 * 60),
    Duration::from_secs(10 * 60),
    Duration::from_secs(60 * 60),
];
/// The site may ask for the rest of the day.
const MAX_PAUSE: Duration = Duration::from_secs(24 * 60 * 60);
/// A new connection makes the next try come sooner, but not sooner than that after a failure.
const EARLY_PAUSE: Duration = Duration::from_secs(3 * 60);
/// While the site does not take anything from this computer.
pub const BLOCKED_PAUSE: Duration = Duration::from_secs(6 * 60 * 60);

/// Proves to the site that a number is always told by the same computer, also after Adadesk has been
/// installed again. Neither for the log nor for the user interface nor for our file. `None` if the
/// id is empty: everybody could make that one.
pub fn secret(machine_id: &str) -> Option<String> {
    if machine_id.trim().is_empty() {
        return None;
    }
    let digest = Sha256::digest(format!("adadesk-kayit-1:{machine_id}"));
    Some(format!("{digest:x}"))
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Device {
    pub id: String,
    pub is_installed: bool,
    pub name: String,
    pub system: String,
    pub processor: String,
    pub memory_mb: u64,
    /// "" if not known, as the other texts.
    pub mac: String,
    pub language: String,
}

impl Device {
    /// `None` without an id, or if it would be too long.
    pub fn body(&self, version: &str, secret: &str) -> Option<String> {
        let id = id(&self.id)?;
        let body = json!({
            "s": 1,
            "sir": secret,
            "kimlik": id,
            "surum": version,
            "kurulu": self.is_installed,
            "ad": clean(&self.name, MAX_NAME),
            "isletim": clean(&self.system, MAX_TEXT),
            "islemci": clean(&self.processor, MAX_TEXT),
            "bellek_mb": self.memory_mb.min(MAX_MEMORY_MB),
            "mac": self.mac,
            "dil": language(&self.language),
        });
        Some(body.to_string()).filter(|body| body.len() <= MAX_BODY)
    }

    /// Whether the site has to be told, which knows the device as it was `reported` so long ago.
    pub fn is_due(&self, reported: Option<(&Self, Duration)>) -> bool {
        !reported.is_some_and(|(device, age)| device == self && age < DEVICE_INTERVAL)
    }
}

/// Somebody is connected to this computer.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Connection {
    key: String,
    id: String,
    peer: String,
    peer_ip: String,
    is_relayed: bool,
    kind: &'static str,
    version: String,
}

const KINDS: [&str; 3] = ["ekran", "dosya", "diger"];

impl Connection {
    /// `peer` is what the other side calls itself, `kind` is `AuthConnType::as_str`. `None` if this
    /// computer has no id.
    pub fn new(
        own_id: &str,
        peer: &str,
        ip: &str,
        is_relayed: bool,
        kind: &str,
        version: &str,
    ) -> Option<Self> {
        Some(Self {
            key: format!("{:032x}", rand::random::<u128>()),
            id: id(own_id)?.to_owned(),
            // "id@server" from who uses another server. Whoever hides the id is still told.
            peer: peer
                .split('@')
                .next()
                .and_then(id)
                .unwrap_or_default()
                .to_owned(),
            // That of a relayed connection is only what the other side says.
            peer_ip: if is_relayed {
                String::new()
            } else {
                ip.to_owned()
            },
            is_relayed,
            kind: match kind {
                "remote" => KINDS[0],
                "file_transfer" => KINDS[1],
                _ => KINDS[2],
            },
            version: version.to_owned(),
        })
    }

    /// From what `value` has made, `None` if somebody has changed it into nonsense.
    fn parse(value: &Value) -> Option<Self> {
        let text = |key: &str| value.get(key)?.as_str();
        let (key, peer, peer_ip) = (text("oturum")?, text("karsi")?, text("karsi_ip")?);
        let is_key = key.len() == 32 && key.bytes().all(|b| b.is_ascii_hexdigit());
        let is_ip = peer_ip.is_empty() || peer_ip.parse::<IpAddr>().is_ok();
        if !is_key || !is_ip || !(peer.is_empty() || id(peer).is_some()) {
            return None;
        }
        Some(Self {
            key: key.to_owned(),
            id: id(text("kimlik")?)?.to_owned(),
            peer: peer.to_owned(),
            peer_ip: peer_ip.to_owned(),
            is_relayed: text("yol")? == "aktarma",
            kind: KINDS.into_iter().find(|kind| Some(*kind) == text("tur"))?,
            version: text("surum")
                .filter(|version| is_version(version))?
                .to_owned(),
        })
    }

    /// With `seconds` it is the end of the connection, otherwise the start.
    fn value(&self, seconds: Option<u64>) -> Value {
        let mut value = json!({
            "s": 1,
            "olay": if seconds.is_some() { "bitti" } else { "basla" },
            "oturum": self.key,
            "kimlik": self.id,
            "karsi": self.peer,
            "karsi_ip": self.peer_ip,
            "yol": if self.is_relayed { "aktarma" } else { "dogrudan" },
            "tur": self.kind,
            "surum": self.version,
        });
        if let Some(seconds) = seconds {
            value["sure_sn"] = json!(seconds.min(MAX_SECONDS));
        }
        value
    }
}

enum Clock {
    Running(Instant),
    Ended {
        seconds: u64,
        at: Instant,
    },
    /// From the file, where only the clock of the computer counts, in seconds since 1970.
    Read {
        seconds: u64,
        began: i64,
    },
}

/// When it was that the connection started or ended.
#[derive(Debug, Clone, PartialEq, Eq)]
enum Moment {
    Seen(Instant),
    Read(i64),
}

impl Moment {
    /// How many seconds ago. Never in the future, even if the clock has been set back meanwhile.
    fn age(&self, now: i64) -> u64 {
        let age = match self {
            Self::Seen(at) => at.elapsed().as_secs(),
            Self::Read(at) => now.saturating_sub(*at).max(0) as u64,
        };
        age.min(MAX_SECONDS)
    }
}

struct Entry {
    connection: Connection,
    clock: Clock,
    is_start_told: bool,
    /// The site does not want it. It only stays until the end, so that the end is not told either.
    is_refused: bool,
    tries: u32,
}

impl Entry {
    fn seconds(&self) -> u64 {
        match self.clock {
            Clock::Running(since) => since.elapsed().as_secs(),
            Clock::Ended { seconds, .. } | Clock::Read { seconds, .. } => seconds,
        }
    }

    /// In seconds since 1970. Always counted back from `now`, as the clock may have been set since.
    fn began(&self, now: i64) -> i64 {
        let age = match self.clock {
            Clock::Running(since) => since.elapsed().as_secs(),
            Clock::Ended { seconds, at } => at.elapsed().as_secs().saturating_add(seconds),
            Clock::Read { began, .. } => return began,
        };
        now.saturating_sub(age.min(i64::MAX as u64) as i64)
    }

    /// Of what is to be told: the start of a connection that goes on, otherwise the end.
    fn moment(&self) -> Moment {
        match self.clock {
            Clock::Running(since) => Moment::Seen(since),
            Clock::Ended { at, .. } => Moment::Seen(at),
            Clock::Read { seconds, began } => {
                Moment::Read(began.saturating_add(seconds.min(MAX_SECONDS) as i64))
            }
        }
    }

    fn is_running(&self) -> bool {
        matches!(self.clock, Clock::Running(_))
    }

    /// The end is enough if the site does not know the start yet.
    fn is_waiting(&self) -> bool {
        !self.is_refused && !(self.is_running() && self.is_start_told)
    }
}

/// What is to be sent next.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Message {
    connection: Connection,
    seconds: Option<u64>,
    moment: Moment,
}

impl Message {
    /// Of this computer, when it was connected.
    pub fn id(&self) -> &str {
        &self.connection.id
    }

    /// To be made anew for every try: it says how long ago it was.
    pub fn body(&self, secret: &str, now: i64) -> String {
        let mut value = self.connection.value(self.seconds);
        value["gecikme_sn"] = json!(self.moment.age(now));
        value["sir"] = json!(secret);
        value.to_string()
    }
}

/// The connections that the site does not know completely yet. They are kept in a file, so that
/// nothing is lost without a network, or if Adadesk is closed or the computer switched off.
pub struct Journal {
    entries: Vec<Entry>,
    /// The ids for which the site takes nothing, until when they have to wait.
    blocked: Vec<(String, Instant)>,
}

impl Journal {
    pub const fn new() -> Self {
        Self {
            entries: Vec::new(),
            blocked: Vec::new(),
        }
    }

    /// The file of an earlier run, whose connections have ended since. Lines that are broken are
    /// left out.
    pub fn parse(text: &str, now: i64) -> Self {
        let entry = |line: &str| {
            let line: Value = serde_json::from_str(line).ok()?;
            let connection = line.get("kayit")?;
            Some(Entry {
                connection: Connection::parse(connection)?,
                clock: Clock::Read {
                    seconds: connection.get("sure_sn")?.as_u64()?,
                    began: line.get("an")?.as_i64()?,
                },
                is_start_told: line.get("basladi")?.as_bool()?,
                is_refused: false,
                tries: 0,
            })
        };
        let mut journal = Self::new();
        journal.entries = text.lines().filter_map(entry).collect();
        journal.trim(now);
        journal
    }

    /// One line for each. The duration of a connection that goes on is the one up to now.
    pub fn to_text(&self, now: i64) -> String {
        self.entries
            .iter()
            .filter(|entry| !entry.is_refused)
            .map(|entry| {
                let line = json!({
                    "an": entry.began(now),
                    "basladi": entry.is_start_told,
                    "kayit": entry.connection.value(Some(entry.seconds())),
                });
                format!("{line}\n")
            })
            .collect()
    }

    pub fn start(&mut self, connection: Connection, since: Instant) {
        self.push(connection, Clock::Running(since));
    }

    pub fn end(&mut self, connection: Connection, duration: Duration) {
        let clock = Clock::Ended {
            seconds: duration.as_secs(),
            at: Instant::now(),
        };
        match self.position(&connection) {
            Some(index) if self.entries[index].is_refused => {
                self.entries.remove(index);
            }
            Some(index) => {
                let entry = &mut self.entries[index];
                entry.clock = clock;
                entry.tries = 0;
            }
            None => self.push(connection, clock),
        }
    }

    fn push(&mut self, connection: Connection, clock: Clock) {
        self.entries.push(Entry {
            connection,
            clock,
            is_start_told: false,
            is_refused: false,
            tries: 0,
        });
    }

    fn position(&self, connection: &Connection) -> Option<usize> {
        self.entries
            .iter()
            .position(|entry| entry.connection.key == connection.key)
    }

    /// Gives up what is too old, and the oldest if there are too many, rather those that have ended.
    /// Returns how many.
    pub fn trim(&mut self, now: i64) -> usize {
        let before = self.entries.len();
        self.entries
            .retain(|entry| entry.is_running() || now.saturating_sub(entry.began(now)) <= MAX_AGE);
        while self.entries.len() > MAX_ENTRIES {
            let ended = self.entries.iter().position(|entry| !entry.is_running());
            self.entries.remove(ended.unwrap_or_default());
        }
        before - self.entries.len()
    }

    pub fn has_running(&self) -> bool {
        self.entries.iter().any(Entry::is_running)
    }

    /// The one that has failed least often, so that a single one cannot hold up the others.
    pub fn next(&self, now: Instant) -> Option<Message> {
        let entry = self
            .entries
            .iter()
            .filter(|entry| entry.is_waiting() && !self.is_blocked(&entry.connection.id, now))
            .min_by_key(|entry| entry.tries)?;
        Some(Message {
            connection: entry.connection.clone(),
            seconds: (!entry.is_running()).then(|| entry.seconds()),
            moment: entry.moment(),
        })
    }

    fn is_blocked(&self, id: &str, now: Instant) -> bool {
        self.blocked
            .iter()
            .any(|(blocked, until)| blocked == id && now < *until)
    }

    /// Nothing of this id is sent for a while.
    pub fn block(&mut self, id: &str, now: Instant) {
        self.unblock(id);
        self.blocked.push((id.to_owned(), now + BLOCKED_PAUSE));
    }

    pub fn unblock(&mut self, id: &str) {
        self.blocked.retain(|(blocked, _)| blocked != id);
    }

    /// After sending `message`. Only what the site has taken, or never will, goes away.
    pub fn finish(&mut self, message: &Message, outcome: Outcome) {
        let Some(index) = self.position(&message.connection) else {
            return;
        };
        let entry = &mut self.entries[index];
        match outcome {
            // It may have ended while the start was on its way.
            Outcome::Delivered if message.seconds.is_none() => entry.is_start_told = true,
            Outcome::Refused if entry.is_running() => entry.is_refused = true,
            Outcome::Delivered | Outcome::Refused => {
                self.entries.remove(index);
            }
            Outcome::Failed | Outcome::Blocked | Outcome::UnknownDevice => entry.tries += 1,
        }
    }
}

fn id(id: &str) -> Option<&str> {
    let is_id = (1..=MAX_ID).contains(&id.len())
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-');
    is_id.then_some(id)
}

/// "" for anything but "tr" and the like.
fn language(language: &str) -> &str {
    let is_known =
        (2..=3).contains(&language.len()) && language.bytes().all(|b| b.is_ascii_lowercase());
    if is_known {
        language
    } else {
        ""
    }
}

/// On one line and no longer than `max`, counted as the site does it, in UTF-16.
fn clean(text: &str, max: usize) -> String {
    let words: Vec<&str> = text
        .split(|c: char| c.is_whitespace() || c.is_control())
        .filter(|word| !word.is_empty())
        .collect();
    let mut length = 0;
    let text: String = words
        .join(" ")
        .chars()
        .take_while(|c| {
            length += c.len_utf16();
            length <= max
        })
        .collect();
    text.trim_end().to_owned()
}

/// E.g. "Windows 11 Pro 26H2 (26300)". Windows 11 still calls itself 10 in `product`.
pub fn system_name(product: &str, release: &str, build: &str) -> String {
    let is_11 = build.parse::<u32>().is_ok_and(|build| build >= 22000);
    let product = if is_11 {
        product.replacen("Windows 10", "Windows 11", 1)
    } else {
        product.to_owned()
    };
    let build = if build.is_empty() {
        String::new()
    } else {
        format!("({build})")
    };
    clean(&format!("{product} {release} {build}"), MAX_TEXT)
}

/// A network adapter that leads to the internet.
#[derive(Debug, Clone)]
pub struct Route {
    /// Windows prefers the lowest.
    pub metric: u32,
    pub address: Vec<u8>,
    pub is_hardware: bool,
}

/// The address of the real adapter that is used for the internet, "" if there is none. A VPN has an
/// adapter of its own, which is passed over; the virtual switch of Hyper-V takes over the route and
/// the address of a real one, which is in `hardware`.
pub fn mac_address(mut routes: Vec<Route>, hardware: &[Vec<u8>]) -> String {
    routes.sort_by_key(|route| route.metric);
    routes
        .iter()
        .filter(|route| route.is_hardware || hardware.contains(&route.address))
        .find_map(|route| mac_text(&route.address))
        .unwrap_or_default()
}

fn mac_text(address: &[u8]) -> Option<String> {
    if address.len() != 6 || address.iter().all(|byte| *byte == 0) {
        return None;
    }
    let bytes: Vec<String> = address.iter().map(|byte| format!("{byte:02X}")).collect();
    Some(bytes.join(":"))
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Outcome {
    Delivered,
    /// It may work later: no connection, or the site has a problem.
    Failed,
    /// The number belongs to another computer, or something in front of the site is in the way. Both
    /// can be put right there, so it is kept and tried again after a long time.
    Blocked,
    /// The site wants to know the device first.
    UnknownDevice,
    /// The same again would never be taken.
    Refused,
}

/// What an answer of the site means. Redirects are not followed.
pub fn outcome(status: u16) -> Outcome {
    match status {
        204 => Outcome::Delivered,
        400 | 413 | 415 => Outcome::Refused,
        403 => Outcome::Blocked,
        409 => Outcome::UnknownDevice,
        _ => Outcome::Failed,
    }
}

/// How long to wait after so many `failures` in a row, at least as long as the site asks for.
pub fn pause(failures: u32, retry_after: Option<Duration>) -> Duration {
    let index = (failures.max(1) as usize - 1).min(PAUSES.len() - 1);
    PAUSES[index].max(retry_after.unwrap_or_default().min(MAX_PAUSE))
}

/// When the next connection may be told.
pub struct Backoff {
    next: Instant,
    /// Not sooner than that, whatever happens.
    earliest: Instant,
    failures: u32,
}

impl Backoff {
    pub fn new(now: Instant, next: Instant) -> Self {
        Self {
            next,
            earliest: now,
            failures: 0,
        }
    }

    pub fn next(&self) -> Instant {
        self.next
    }

    /// Somebody has connected or left, so there is a network and it may work again.
    pub fn wake(&mut self, now: Instant) {
        self.next = self.next.min(self.earliest.max(now));
    }

    pub fn succeed(&mut self, now: Instant) {
        *self = Self::new(now, now);
    }

    /// What the site asks for with `retry_after` cannot be shortened.
    pub fn fail(&mut self, now: Instant, retry_after: Option<Duration>) {
        self.failures = self.failures.saturating_add(1);
        self.next = now + pause(self.failures, retry_after);
        self.earliest = if retry_after.is_some() {
            self.next
        } else {
            now + EARLY_PAUSE
        };
    }
}

#[cfg(test)]
mod tests {
    use super::{super::release, *};

    /// `kayitDogrula` of the site takes these, with a key for "KEY" and a secret for
    /// "SECRET", and refuses them with one field
    /// more or less.
    const DEVICE: &str = r#"{"s":1,"sir":"SECRET","kimlik":"123456789","surum":"1.7","kurulu":true,"ad":"masa-ustu","isletim":"Windows 11 Pro 26H2 (26300)","islemci":"Ornek CPU @ 3.20GHz","bellek_mb":16000,"mac":"AA:BB:CC:DD:EE:FF","dil":"tr"}"#;
    const ENDED: &str = r#"{"s":1,"sir":"SECRET","olay":"bitti","oturum":"KEY","kimlik":"123456789","karsi":"987654321","karsi_ip":"203.0.113.7","yol":"dogrudan","tur":"ekran","surum":"1.7","sure_sn":61,"gecikme_sn":600}"#;

    fn device() -> Device {
        Device {
            id: "123456789".to_owned(),
            is_installed: true,
            name: "masa-ustu".to_owned(),
            system: "Windows 11 Pro 26H2 (26300)".to_owned(),
            processor: "Ornek CPU @ 3.20GHz".to_owned(),
            memory_mb: 16000,
            mac: "AA:BB:CC:DD:EE:FF".to_owned(),
            language: "tr".to_owned(),
        }
    }

    fn parse(body: String) -> Value {
        serde_json::from_str(&body).unwrap()
    }

    #[test]
    fn test_urls() {
        for url in [DEVICE_URL, CONNECTION_URL] {
            assert!(release::is_our_address(url), "{url}");
        }
    }

    #[test]
    fn test_secret() {
        for empty in ["", " ", "\r\n"] {
            assert_eq!(secret(empty), None);
        }
        assert_eq!(
            secret("00000000-0000-0000-0000-000000000000").unwrap(),
            "758093e01f5e89bfce01562a78b57ce95e789ed18764675a567d7defbe842c85"
        );
    }

    #[test]
    fn test_device_body() {
        let body = device().body("1.7", "SECRET").unwrap();
        assert_eq!(parse(body), parse(DEVICE.to_owned()));
        let with_id = |id: &str| {
            let device = Device {
                id: id.to_owned(),
                ..device()
            };
            device.body("1.7", "SECRET")
        };
        for id in ["Ofis-PC_1", &"a".repeat(32)] {
            assert_eq!(parse(with_id(id).unwrap())["kimlik"], id);
        }
        for id in ["", "1 2", "a@b", "\u{15f}ef", "\u{ff11}", &"1".repeat(33)] {
            assert_eq!(with_id(id), None, "{id}");
        }
    }

    #[test]
    fn test_device_limits() {
        // The worst case for the length: every character is escaped or has four bytes.
        for text in ["\"".repeat(500), "😀".repeat(500), "ş\n".repeat(500)] {
            let body = Device {
                name: text.clone(),
                system: text.clone(),
                processor: text.clone(),
                language: text.clone(),
                memory_mb: u64::MAX,
                ..device()
            }
            .body("999.999.999.999", &secret("1").unwrap())
            .unwrap();
            assert!(body.len() <= MAX_BODY);
            let body: Value = serde_json::from_str(&body).unwrap();
            for (key, max) in [("ad", 64), ("isletim", 96), ("islemci", 96)] {
                let text = body[key].as_str().unwrap();
                let length = text.encode_utf16().count();
                assert!(length <= max && length >= max - 1, "{key} {length}");
                assert!(!text.contains('\n'));
            }
            assert_eq!(body["dil"], "");
            assert_eq!(body["bellek_mb"], MAX_MEMORY_MB);
        }
    }

    #[test]
    fn test_clean() {
        assert_eq!(clean("  a \t b\0c\r\n", 64), "a b c");
        assert_eq!(clean("ab cd", 3), "ab");
        assert_eq!(clean("a😀b", 2), "a");
        assert_eq!(clean("", 5), "");
    }

    #[test]
    fn test_device_is_due() {
        let hour = Duration::from_secs(60 * 60);
        let device = device();
        assert!(device.is_due(None));
        assert!(!device.is_due(Some((&device, hour))));
        assert!(device.is_due(Some((&device, 24 * hour))));
        let moved = Device {
            mac: String::new(),
            ..device.clone()
        };
        assert!(moved.is_due(Some((&device, hour))));
    }

    fn connection(peer: &str) -> Connection {
        Connection::new("123456789", peer, "203.0.113.7", false, "remote", "1.7").unwrap()
    }

    fn message(connection: &Connection, seconds: Option<u64>) -> Message {
        Message {
            connection: connection.clone(),
            seconds,
            moment: Moment::Read(NOW - 600),
        }
    }

    fn told(message: Option<Message>) -> Option<(Connection, Option<u64>)> {
        message.map(|message| (message.connection, message.seconds))
    }

    #[test]
    fn test_connection_bodies() {
        let connection = connection("987654321");
        let key = &connection.key;
        assert!(key.len() == 32 && key.bytes().all(|b| b.is_ascii_hexdigit()));
        let mut expected = parse(ENDED.replace("KEY", key));
        let ended = message(&connection, Some(61)).body("SECRET", NOW);
        assert_eq!(parse(ended), expected);
        expected["olay"] = json!("basla");
        expected.as_object_mut().unwrap().remove("sure_sn");
        let started = message(&connection, None).body("SECRET", NOW);
        assert_eq!(parse(started), expected);

        assert_ne!(self::connection("1").key, connection.key);
        assert!(Connection::new("", "1", "", false, "remote", "1.7").is_none());
    }

    #[test]
    fn test_connection_fields() {
        let value = |peer: &str, is_relayed, kind: &str| {
            Connection::new("1", peer, "203.0.113.7", is_relayed, kind, "1.7")
                .unwrap()
                .value(None)
        };
        let relayed = value("2", true, "remote");
        assert_eq!(relayed["yol"], "aktarma");
        assert_eq!(relayed["karsi_ip"], "");
        for (kind, expected) in [
            ("remote", "ekran"),
            ("file_transfer", "dosya"),
            ("port_forward", "diger"),
            ("view_camera", "diger"),
            ("terminal", "diger"),
        ] {
            assert_eq!(value("2", false, kind)["tur"], expected);
        }
        // The other side writes what it likes, but it is always told.
        let long = "1".repeat(100_000);
        for (peer, expected) in [
            ("987654321@example.com", "987654321"),
            ("Ofis-PC_1", "Ofis-PC_1"),
            ("\"},{", ""),
            ("", ""),
            ("a b", ""),
            (&long, ""),
        ] {
            assert_eq!(value(peer, false, "remote")["karsi"], expected);
        }
        let ip = "1111:2222:3333:4444:5555:6666:7777:8888";
        let most = Connection::new(&long[..32], &long[..32], ip, false, "remote", "1.7").unwrap();
        let most = message(&most, Some(u64::MAX)).body(&secret("1").unwrap(), i64::MAX);
        assert!(most.len() < MAX_BODY / 4);
        let most = parse(most);
        assert_eq!(most["sure_sn"], MAX_SECONDS);
        assert_eq!(most["gecikme_sn"], MAX_SECONDS);
    }

    const NOW: i64 = 1_800_000_000;

    fn ago(seconds: u64) -> Instant {
        Instant::now()
            .checked_sub(Duration::from_secs(seconds))
            .unwrap()
    }

    #[test]
    fn test_journal() {
        let mut journal = Journal::new();
        assert!(journal.next(Instant::now()).is_none() && !journal.has_running());
        let a = connection("2");
        journal.start(a.clone(), ago(50));
        let start = journal.next(Instant::now()).unwrap();
        assert_eq!(told(Some(start.clone())), Some((a.clone(), None)));

        // Nothing goes away without an answer.
        for outcome in [Outcome::Failed, Outcome::Blocked, Outcome::UnknownDevice] {
            journal.finish(&start, outcome);
            assert_eq!(journal.next(Instant::now()).as_ref(), Some(&start));
        }
        journal.finish(&start, Outcome::Delivered);
        assert!(journal.next(Instant::now()).is_none() && journal.has_running());

        journal.end(a.clone(), Duration::from_secs(61));
        let end = journal.next(Instant::now()).unwrap();
        assert_eq!(told(Some(end.clone())), Some((a, Some(61))));
        journal.finish(&end, Outcome::Failed);
        assert!(!journal.to_text(NOW).is_empty());
        journal.finish(&end, Outcome::Delivered);
        assert!(journal.next(Instant::now()).is_none() && journal.to_text(NOW).is_empty());
        journal.finish(&end, Outcome::Delivered);
    }

    #[test]
    fn test_journal_order() {
        let mut journal = Journal::new();
        let (a, b) = (connection("2"), connection("3"));
        // The end comes while the start is on its way, or fails, or has never come in here.
        journal.start(a.clone(), ago(5));
        let start = journal.next(Instant::now()).unwrap();
        journal.end(a.clone(), Duration::from_secs(5));
        journal.finish(&start, Outcome::Delivered);
        assert_eq!(
            told(journal.next(Instant::now())),
            Some((a.clone(), Some(5)))
        );
        journal.end(b.clone(), Duration::from_secs(7));
        assert_eq!(
            told(journal.next(Instant::now())),
            Some((a.clone(), Some(5)))
        );
        // One that fails again and again does not hold up the other.
        journal.finish(&message(&a, Some(5)), Outcome::Failed);
        assert_eq!(
            told(journal.next(Instant::now())),
            Some((b.clone(), Some(7)))
        );
    }

    #[test]
    fn test_journal_refused() {
        let mut journal = Journal::new();
        let a = connection("2");
        journal.start(a.clone(), ago(5));
        journal.finish(&message(&a, None), Outcome::Refused);
        assert!(journal.next(Instant::now()).is_none() && journal.to_text(NOW).is_empty());
        journal.end(a.clone(), Duration::from_secs(5));
        assert!(journal.next(Instant::now()).is_none() && !journal.has_running());
        journal.end(a.clone(), Duration::from_secs(5));
        journal.finish(&message(&a, Some(5)), Outcome::Refused);
        assert!(journal.next(Instant::now()).is_none());
    }

    #[test]
    fn test_journal_file() {
        let mut journal = Journal::new();
        let (a, b) = (connection("2"), connection(""));
        journal.start(a.clone(), ago(50));
        journal.finish(&message(&a, None), Outcome::Delivered);
        journal.end(b.clone(), Duration::from_secs(7));
        let text = journal.to_text(NOW);
        assert!(!text.contains("sir"));
        // After a power cut: the connection goes on no longer.
        let journal = Journal::parse(&text, NOW + 60);
        assert!(!journal.has_running());
        assert_eq!(journal.entries.len(), 2);
        assert!(journal.entries[0].is_start_told && !journal.entries[1].is_start_told);
        let next = journal.next(Instant::now()).unwrap();
        assert_eq!(next.connection, a);
        assert!((50..60).contains(&next.seconds.unwrap()));
        assert_eq!(journal.entries[1].connection, b);
        assert_eq!(journal.entries[1].seconds(), 7);
        assert_eq!(
            journal.to_text(NOW),
            Journal::parse(&journal.to_text(NOW), NOW).to_text(NOW)
        );

        // Cut off, or changed by somebody.
        let line = text.lines().next().unwrap();
        assert_eq!(Journal::parse(line, NOW).entries.len(), 1);
        for broken in [
            "",
            "{}",
            "[]",
            &line[..line.len() / 2],
            &line.replace("ekran", "x"),
            &line.replace("203.0.113.7", "203.0.113.7:80"),
            &line.replace("123456789", "a b"),
            &line.replace("1.7", "1"),
            &line.replace(&a.key, "1"),
        ] {
            assert!(Journal::parse(broken, NOW).entries.is_empty(), "{broken}");
        }
    }

    #[test]
    fn test_journal_limits() {
        let mut journal = Journal::new();
        let running = connection("2");
        journal.start(running.clone(), ago(5));
        for peer in 0..MAX_ENTRIES + 5 {
            journal.end(connection(&peer.to_string()), Duration::ZERO);
        }
        assert_eq!(journal.trim(NOW), 6);
        // The running one stays, the oldest of the others are gone.
        assert_eq!(journal.entries[0].connection, running);
        assert_eq!(journal.entries[1].connection.peer, "6");
        let text = journal.to_text(NOW);
        assert!(text.len() < 256 * 1024);
        // What goes on was already there five seconds ago.
        let count = |now| Journal::parse(&text, now).entries.len();
        assert_eq!(count(NOW + MAX_AGE - 10), MAX_ENTRIES);
        assert_eq!(count(NOW + MAX_AGE - 2), MAX_ENTRIES - 1);
        assert_eq!(count(NOW + MAX_AGE + 1), 0);
    }

    #[test]
    fn test_delay() {
        let delay = |journal: &Journal, now| {
            let message = journal.next(Instant::now()).unwrap();
            let body = parse(message.body("SECRET", now));
            body["gecikme_sn"].as_u64().unwrap()
        };
        // In the same run the clock of the computer does not matter.
        let mut journal = Journal::new();
        let a = connection("2");
        journal.start(a.clone(), ago(600));
        for now in [0, NOW, i64::MAX] {
            assert!((600..610).contains(&delay(&journal, now)));
        }
        // Switched off while it went on: it ended when the file was last written.
        let text = journal.to_text(NOW);
        let read = Journal::parse(&text, NOW + 900);
        assert!((890..=900).contains(&delay(&read, NOW + 900)));
        assert!((950..=960).contains(&delay(&read, NOW + 960)));
        // The same after being written again by later runs.
        let again = Journal::parse(&read.to_text(NOW + 1000), NOW + 2000);
        assert!((1990..=2000).contains(&delay(&again, NOW + 2000)));
        // The clock was set back, or far ahead.
        assert_eq!(delay(&read, NOW - 5000), 0);
        assert_eq!(delay(&read, i64::MIN), 0);
        assert_eq!(delay(&read, i64::MAX), MAX_SECONDS);

        // The end counts from the end, not from the start.
        journal.end(a, Duration::from_secs(600));
        assert!(delay(&journal, NOW) < 10);
        let read = Journal::parse(&journal.to_text(NOW), NOW + 300);
        assert!((290..=300).contains(&delay(&read, NOW + 300)));
    }

    #[test]
    fn test_system_name() {
        for (product, release, build, expected) in [
            (
                "Windows 10 Pro",
                "26H2",
                "26300",
                "Windows 11 Pro 26H2 (26300)",
            ),
            (
                "Windows 10 Pro",
                "22H2",
                "19045",
                "Windows 10 Pro 22H2 (19045)",
            ),
            (
                "Windows Server 2025 Standard",
                "24H2",
                "26100",
                "Windows Server 2025 Standard 24H2 (26100)",
            ),
            (
                "Windows 7 Professional",
                "",
                "7601",
                "Windows 7 Professional (7601)",
            ),
            ("", "", "", ""),
        ] {
            assert_eq!(system_name(product, release, build), expected);
        }
    }

    #[test]
    fn test_mac_address() {
        let route = |metric, last, is_hardware| Route {
            metric,
            address: vec![0xaa, 0xbb, 0, 0, 0, last],
            is_hardware,
        };
        let cable = route(25, 1, true);
        let wireless = route(50, 2, true);
        let vpn = route(1, 3, false);
        let all = vec![wireless, cable.clone(), vpn.clone()];
        assert_eq!(mac_address(all, &[]), "AA:BB:00:00:00:01");
        assert_eq!(mac_address(vec![vpn], &[]), "");
        // The switch of Hyper-V has the address of the cable below it.
        let switch = Route {
            is_hardware: false,
            ..cable.clone()
        };
        assert_eq!(
            mac_address(vec![switch], &[cable.address]),
            "AA:BB:00:00:00:01"
        );
        for address in [vec![], vec![0; 6], vec![1; 8]] {
            let broken = Route {
                metric: 1,
                address,
                is_hardware: true,
            };
            assert_eq!(mac_address(vec![broken], &[]), "");
        }
        assert_eq!(mac_address(vec![], &[]), "");
    }

    #[test]
    fn test_outcome() {
        assert_eq!(outcome(204), Outcome::Delivered);
        assert_eq!(outcome(409), Outcome::UnknownDevice);
        assert_eq!(outcome(403), Outcome::Blocked);
        for status in [400, 413, 415] {
            assert_eq!(outcome(status), Outcome::Refused, "{status}");
        }
        for status in [200, 301, 302, 404, 408, 429, 500, 503] {
            assert_eq!(outcome(status), Outcome::Failed, "{status}");
        }
    }

    #[test]
    fn test_pause() {
        let seconds = |failures, retry_after: Option<u64>| {
            pause(failures, retry_after.map(Duration::from_secs)).as_secs()
        };
        let pauses: Vec<u64> = (0..8).map(|failures| seconds(failures, None)).collect();
        assert_eq!(pauses, [5, 5, 30, 120, 600, 3600, 3600, 3600]);
        assert_eq!(seconds(1, Some(60)), 60);
        assert_eq!(seconds(5, Some(60)), 3600);
        assert_eq!(seconds(1, Some(20 * 60 * 60)), 20 * 60 * 60);
        assert_eq!(seconds(1, Some(u64::MAX)), 24 * 60 * 60);
    }

    #[test]
    fn test_backoff() {
        let now = Instant::now();
        let after = |seconds| now + Duration::from_secs(seconds);
        let mut backoff = Backoff::new(now, after(20));
        backoff.wake(after(3));
        assert_eq!(backoff.next(), after(3));
        // Many connections while the site is in trouble: every three minutes at most.
        for _ in 0..5 {
            backoff.fail(now, None);
        }
        assert_eq!(backoff.next(), after(3600));
        for seconds in [1, 2, 100] {
            backoff.wake(after(seconds));
            assert_eq!(backoff.next(), after(180));
        }
        backoff.wake(after(200));
        assert_eq!(backoff.next(), after(180));
        // Never later because of a connection.
        backoff.succeed(now);
        backoff.fail(now, None);
        backoff.wake(after(1));
        assert_eq!(backoff.next(), after(5));
        // What the site asks for counts, whatever the status was.
        backoff.fail(now, Some(Duration::from_secs(3600)));
        backoff.wake(after(600));
        assert_eq!(backoff.next(), after(3600));
        backoff.succeed(after(3600));
        assert_eq!(backoff.next(), after(3600));
        backoff.fail(after(3600), None);
        assert_eq!(backoff.next(), after(3605));
    }

    #[test]
    fn test_journal_blocked() {
        let now = Instant::now();
        let mut journal = Journal::new();
        let (a, b) = (connection("2"), connection("3"));
        let old = Connection::new("old-id", "4", "", false, "remote", "1.7").unwrap();
        journal.end(a.clone(), Duration::from_secs(5));
        let first = journal.next(now).unwrap();
        journal.finish(&first, Outcome::Blocked);
        journal.block(first.id(), now);
        // Nothing is lost, and nothing more of this id is sent, but that of another one is.
        journal.end(b, Duration::from_secs(5));
        assert!(journal.next(now).is_none());
        assert_eq!(Journal::parse(&journal.to_text(NOW), NOW).entries.len(), 2);
        journal.end(old.clone(), Duration::from_secs(5));
        assert_eq!(told(journal.next(now)), Some((old.clone(), Some(5))));
        journal.finish(&message(&old, Some(5)), Outcome::Delivered);
        assert!(journal.next(now + BLOCKED_PAUSE).is_some());
        // The site has taken the device again.
        journal.unblock(first.id());
        assert!(journal.next(now).is_some());
        assert!(journal.blocked.is_empty());
    }
}
