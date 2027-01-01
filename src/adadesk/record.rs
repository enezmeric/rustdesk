//! What our own site gets to know about this computer and about who was connected to it: the two
//! bodies, their limits, when to try again. No Windows or network in here, so that all of it is
//! tested on any system; `report.rs` does the rest. The site refuses a body in which a single field
//! is missing, unknown or malformed (`site/src/kayit.js`).

use hbb_common::{
    rand,
    serde_json::{self, json, Value},
};
use std::time::{Duration, Instant};

pub const DEVICE_URL: &str = "https://adadesk.kktc.co/kayit/cihaz";
pub const CONNECTION_URL: &str = "https://adadesk.kktc.co/kayit/oturum";

/// The site takes no longer body.
const MAX_BODY: usize = 2 * 1024;
const MAX_NAME: usize = 64;
const MAX_TEXT: usize = 96;
const MAX_MEMORY_MB: u64 = 1 << 26;
const MAX_SECONDS: u64 = 366 * 24 * 60 * 60;
const MAX_UNFINISHED: usize = 64;
/// Ids have 9 or 10 digits.
const MAX_ID: usize = 16;

const DEVICE_INTERVAL: Duration = Duration::from_secs(24 * 60 * 60);

/// Before the second and every further try to send a record.
pub const PAUSES: [Duration; 3] = [
    Duration::from_secs(5),
    Duration::from_secs(30),
    Duration::from_secs(2 * 60),
];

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
    pub fn body(&self, version: &str) -> Option<String> {
        let id = id(&self.id)?;
        let body = json!({
            "s": 1,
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
#[derive(Debug, Clone)]
pub struct Connection {
    key: String,
    id: String,
    peer: String,
    peer_ip: String,
    is_relayed: bool,
    kind: &'static str,
}

impl Connection {
    /// `peer` is what the other side calls itself, `kind` is `AuthConnType::as_str`. `None` if one of
    /// the two has no number.
    pub fn new(own_id: &str, peer: &str, ip: &str, is_relayed: bool, kind: &str) -> Option<Self> {
        Some(Self {
            key: format!("{:032x}", rand::random::<u128>()),
            id: id(own_id)?.to_owned(),
            // "id@server" from who uses another server.
            peer: id(peer.split('@').next()?)?.to_owned(),
            // That of a relayed connection is only what the other side says.
            peer_ip: if is_relayed {
                String::new()
            } else {
                ip.to_owned()
            },
            is_relayed,
            kind: match kind {
                "remote" => "ekran",
                "file_transfer" => "dosya",
                _ => "diger",
            },
        })
    }

    pub fn started(&self, version: &str) -> String {
        self.value("basla", version).to_string()
    }

    pub fn ended(&self, version: &str, duration: Duration) -> String {
        let mut value = self.value("bitti", version);
        value["sure_sn"] = json!(duration.as_secs().min(MAX_SECONDS));
        value.to_string()
    }

    fn value(&self, event: &str, version: &str) -> Value {
        json!({
            "s": 1,
            "olay": event,
            "oturum": self.key,
            "kimlik": self.id,
            "karsi": self.peer,
            "karsi_ip": self.peer_ip,
            "yol": if self.is_relayed { "aktarma" } else { "dogrudan" },
            "tur": self.kind,
            "surum": version,
        })
    }
}

/// The connections whose end the site does not know yet, as they are kept in a file: if Adadesk is
/// closed or the computer switched off meanwhile, the next start tells it.
#[derive(Default)]
pub struct Unfinished(Vec<(Connection, Instant, Option<Duration>)>);

impl Unfinished {
    pub fn is_empty(&self) -> bool {
        self.0.is_empty()
    }

    pub fn start(&mut self, connection: Connection, since: Instant) {
        self.0.push((connection, since, None));
    }

    /// It stays in here until `remove`.
    pub fn end(&mut self, connection: &Connection, duration: Duration) {
        for (known, _, ended) in &mut self.0 {
            if known.key == connection.key {
                *ended = Some(duration);
            }
        }
    }

    pub fn remove(&mut self, connection: &Connection) {
        self.0.retain(|(known, _, _)| known.key != connection.key);
    }

    /// One body of an end per line, with the duration up to now.
    pub fn to_text(&self, version: &str) -> String {
        let bodies: Vec<String> = self
            .0
            .iter()
            .map(|(connection, since, ended)| {
                connection.ended(version, ended.unwrap_or_else(|| since.elapsed()))
            })
            .collect();
        bodies.join("\n")
    }
}

/// The bodies in the file of an earlier run, without anything else that may be in there.
pub fn unfinished_in(text: &str) -> Vec<&str> {
    text.lines()
        .filter(|line| line.len() <= MAX_BODY)
        .filter(|line| {
            serde_json::from_str::<Value>(line).is_ok_and(|body| body["olay"] == "bitti")
        })
        .take(MAX_UNFINISHED)
        .collect()
}

fn id(id: &str) -> Option<&str> {
    ((1..=MAX_ID).contains(&id.len()) && id.bytes().all(|b| b.is_ascii_digit())).then_some(id)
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
    /// The same again would not be taken either.
    Refused,
}

/// What an answer of the site means. Redirects are not followed. 429 is the limit of a day or of a
/// minute, the site does not want to be asked again.
pub fn outcome(status: u16) -> Outcome {
    match status {
        204 => Outcome::Delivered,
        408 | 500..=599 => Outcome::Failed,
        _ => Outcome::Refused,
    }
}

/// Sends with a few tries, `wait` is called in between. Whatever comes of it, it is over then.
pub fn deliver(mut send: impl FnMut() -> Outcome, mut wait: impl FnMut(Duration)) -> Outcome {
    let mut outcome = send();
    for pause in PAUSES {
        if outcome != Outcome::Failed {
            break;
        }
        wait(pause);
        outcome = send();
    }
    outcome
}

#[cfg(test)]
mod tests {
    use super::{super::release, *};

    /// `kayitDogrula` of the site takes these, with a key for "KEY", and refuses them with one field
    /// more or less.
    const DEVICE: &str = r#"{"s":1,"kimlik":"123456789","surum":"1.7","kurulu":true,"ad":"masa-ustu","isletim":"Windows 11 Pro 26H2 (26300)","islemci":"Ornek CPU @ 3.20GHz","bellek_mb":16000,"mac":"AA:BB:CC:DD:EE:FF","dil":"tr"}"#;
    const ENDED: &str = r#"{"s":1,"olay":"bitti","oturum":"KEY","kimlik":"123456789","karsi":"987654321","karsi_ip":"203.0.113.7","yol":"dogrudan","tur":"ekran","surum":"1.7","sure_sn":61}"#;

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
    fn test_device_body() {
        assert_eq!(
            parse(device().body("1.7").unwrap()),
            parse(DEVICE.to_owned())
        );
        for id in ["", "12a", "1 2", "12345678901234567", "１２"] {
            let device = Device {
                id: id.to_owned(),
                ..device()
            };
            assert_eq!(device.body("1.7"), None, "{id}");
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
            .body("999.999.999.999")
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

    #[test]
    fn test_connection_bodies() {
        let connection =
            Connection::new("123456789", "987654321", "203.0.113.7", false, "remote").unwrap();
        let started = parse(connection.started("1.7"));
        let key = started["oturum"].as_str().unwrap();
        assert!(key.len() == 32 && key.bytes().all(|b| b.is_ascii_hexdigit()));
        let mut expected = parse(ENDED.replace("KEY", key));
        let ended = connection.ended("1.7", Duration::from_millis(61_900));
        assert_eq!(parse(ended), expected);
        expected["olay"] = json!("basla");
        expected.as_object_mut().unwrap().remove("sure_sn");
        assert_eq!(started, expected);

        let other = Connection::new("123456789", "1", "", false, "remote").unwrap();
        assert_ne!(other.key, connection.key);
        assert!(Connection::new("", "1", "", false, "remote").is_none());
    }

    #[test]
    fn test_connection_fields() {
        let body = |peer: &str, is_relayed, kind: &str| {
            let connection = Connection::new("1", peer, "203.0.113.7", is_relayed, kind);
            parse(connection.unwrap().started("1.7"))
        };
        let relayed = body("2", true, "remote");
        assert_eq!(relayed["yol"], "aktarma");
        assert_eq!(relayed["karsi_ip"], "");
        for (kind, expected) in [
            ("remote", "ekran"),
            ("file_transfer", "dosya"),
            ("port_forward", "diger"),
            ("view_camera", "diger"),
            ("terminal", "diger"),
        ] {
            assert_eq!(body("2", false, kind)["tur"], expected);
        }
        // The other side writes what it likes.
        let long = "1".repeat(100_000);
        let ip = "1111:2222:3333:4444:5555:6666:7777:8888";
        let most = Connection::new(&long[..16], &long[..16], ip, false, "remote").unwrap();
        assert!(most.ended("999.999.999.999", Duration::MAX).len() < MAX_BODY / 4);
        let ended: Value = parse(most.ended("1.7", Duration::MAX));
        assert_eq!(ended["sure_sn"], MAX_SECONDS);
        assert_eq!(
            body("987654321@example.com", false, "remote")["karsi"],
            "987654321"
        );
        for peer in ["\"},{", "", "abc", "@example.com", &long] {
            assert!(Connection::new("1", peer, "", false, "remote").is_none());
        }
    }

    #[test]
    fn test_unfinished() {
        let connection = |peer| Connection::new("1", peer, "", false, "remote").unwrap();
        let (a, b) = (connection("2"), connection("3"));
        let ago = |seconds| Instant::now().checked_sub(Duration::from_secs(seconds));
        let mut unfinished = Unfinished::default();
        unfinished.start(a.clone(), ago(50).unwrap());
        unfinished.start(b.clone(), ago(50).unwrap());
        unfinished.end(&a, Duration::from_secs(7));
        let text = unfinished.to_text("1.7");
        let bodies = unfinished_in(&text);
        assert_eq!(bodies.len(), 2);
        assert_eq!(bodies[0], a.ended("1.7", Duration::from_secs(7)));
        let body: Value = serde_json::from_str(bodies[1]).unwrap();
        assert_eq!(body["oturum"], b.key);
        assert!((50..60).contains(&body["sure_sn"].as_u64().unwrap()));
        unfinished.remove(&a);
        assert_eq!(unfinished_in(&unfinished.to_text("1.7")).len(), 1);
        unfinished.remove(&b);
        assert!(unfinished.is_empty() && unfinished.to_text("1.7").is_empty());

        // Cut off, something else, too long, too many.
        let started = a.started("1.7");
        let cut = &bodies[0][..50];
        let long = format!("{{\"olay\":\"bitti\",\"a\":\"{}\"}}", "a".repeat(MAX_BODY));
        for broken in ["", "\n\n", "[]", "bitti", &started, cut, &long] {
            assert!(unfinished_in(broken).is_empty(), "{broken}");
        }
        let many = format!("{}\n", bodies[0]).repeat(1000);
        assert_eq!(unfinished_in(&many).len(), MAX_UNFINISHED);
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
        for status in [408, 500, 503] {
            assert_eq!(outcome(status), Outcome::Failed, "{status}");
        }
        for status in [200, 301, 302, 400, 403, 404, 413, 415, 429] {
            assert_eq!(outcome(status), Outcome::Refused, "{status}");
        }
    }

    #[test]
    fn test_deliver() {
        for (answers, expected, tries) in [
            (vec![Outcome::Delivered], Outcome::Delivered, 1),
            (vec![Outcome::Refused], Outcome::Refused, 1),
            (
                vec![Outcome::Failed, Outcome::Delivered],
                Outcome::Delivered,
                2,
            ),
            (vec![Outcome::Failed; 9], Outcome::Failed, 4),
        ] {
            let mut sent = 0;
            let mut waited = vec![];
            let outcome = deliver(
                || {
                    sent += 1;
                    answers[sent - 1]
                },
                |pause| waited.push(pause),
            );
            assert_eq!((outcome, sent), (expected, tries));
            assert_eq!(waited, PAUSES[..tries - 1]);
        }
    }
}
