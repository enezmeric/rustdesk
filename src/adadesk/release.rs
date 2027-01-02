//! What decides whether a file from the internet may be installed as Adadesk: the signed version
//! file, versions, file names, redirects. No Windows, network or disk in here, so that all of it is
//! tested on any system; `update.rs` does the rest.

use hbb_common::{
    base64::{engine::general_purpose::STANDARD, Engine as _},
    serde_json::Value,
    sodiumoxide::{self, crypto::sign},
};
use std::cmp::Ordering;
use url::Url;

const HOST: &str = "adadesk.kktc.co";
pub const RELEASE_URL: &str = "https://adadesk.kktc.co/surum.json";
pub const SETUP_URL: &str = "https://adadesk.kktc.co/indir";
/// Ed25519, 32 bytes in base64, as in `flutter/lib/adadesk/update_signature.dart`.
pub const PUBLIC_KEY: &str = "OpNAvRCx9MsLsLtFd8iIcxWvWtZLk9+DHJyl1BOEqIU=";

pub const MAX_RELEASE_BYTES: u64 = 4 * 1024;
pub const MAX_SETUP_BYTES: u64 = 200 * 1024 * 1024;
pub const MAX_REDIRECTS: usize = 3;

/// Below the installed program, where only administrators may write: the setup file and what the
/// last attempt was.
pub const FOLDER: &str = "guncelleme";
/// There while an update has not replaced every file, see `replace`.
pub const PARTIAL_FILE: &str = "yarim.txt";

/// Seconds between two automatic attempts to install the same version.
pub const ATTEMPT_INTERVAL: i64 = 6 * 60 * 60;

/// The setup is done, or has given up, well within so many seconds after the attempt was saved.
const SETUP_TIME: i64 = 10 * 60;

/// Hours until the next check after `failures` in a row that may pass by themselves: a broken
/// download, a site in the middle of a release. Longer each time, since every try may fetch the
/// whole setup file again.
pub fn hours_after(failures: u32) -> u64 {
    match failures {
        0 | 1 => 1,
        2 => 2,
        3 => 4,
        4 => 8,
        5 => 16,
        _ => 24,
    }
}

const SETUP_PREFIX: &str = "adadesk-";
const SETUP_SUFFIX: &str = ".exe";

/// A version whose signature has been checked. There is no other way to make one.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Release {
    version: String,
    digest: String,
    size: Option<u64>,
}

impl Release {
    /// The answer of `RELEASE_URL`. Anything missing, broken or not signed by `public_key` is an
    /// error; fields unknown here are ignored.
    pub fn parse(body: &[u8], public_key: &str) -> Result<Self, &'static str> {
        if body.len() as u64 > MAX_RELEASE_BYTES {
            return Err("the version file is too long");
        }
        let root: Value =
            hbb_common::serde_json::from_slice(body).map_err(|_| "the version file is not JSON")?;
        if root.get("s").and_then(Value::as_u64) != Some(1) {
            return Err("unknown schema of the version file");
        }
        let text = |key: &str| root.get(key).and_then(Value::as_str).unwrap_or_default();
        let (version, digest) = (text("surum"), text("ozet"));
        if !is_version(version) {
            return Err("the version is missing or malformed");
        }
        if !is_digest(digest) {
            return Err("the digest is missing or malformed");
        }
        // The very text that `site/araclar/imza.mjs` signs.
        let message = format!("adadesk-surum-1\n{version}\n{digest}\n");
        if !is_signed(&message, text("imza"), public_key) {
            return Err("the signature does not fit");
        }
        Ok(Self {
            version: version.to_owned(),
            digest: digest.to_owned(),
            size: root
                .get("boyut")
                .and_then(Value::as_u64)
                .filter(|size| (1..=MAX_SETUP_BYTES).contains(size)),
        })
    }

    pub fn version(&self) -> &str {
        &self.version
    }

    /// SHA-256 of the setup file, lower case.
    pub fn digest(&self) -> &str {
        &self.digest
    }

    /// Not signed: only good for showing a percentage.
    pub fn size(&self) -> Option<u64> {
        self.size
    }

    /// Made of nothing but the checked version, which holds only digits and dots.
    pub fn setup_file_name(&self) -> String {
        format!("{SETUP_PREFIX}{}{SETUP_SUFFIX}", self.version)
    }

    pub fn is_newer_than(&self, version: &str) -> bool {
        is_newer(&self.version, version)
    }

    /// Whether the digest of a downloaded file is the signed one.
    pub fn has_digest(&self, actual: &str) -> bool {
        self.digest == actual
    }
}

/// Two to four numbers of up to three digits, as the notice in the main window takes them.
pub fn is_version(version: &str) -> bool {
    let mut parts = 0;
    version.split('.').all(|part| {
        parts += 1;
        (1..=3).contains(&part.len()) && part.bytes().all(|b| b.is_ascii_digit())
    }) && (2..=4).contains(&parts)
}

/// Number by number; missing ones are zero. `None` if one of the two is no version.
fn compare(a: &str, b: &str) -> Option<Ordering> {
    let parts = |version: &str| {
        is_version(version).then(|| {
            let mut numbers = [0u32; 4];
            for (number, part) in numbers.iter_mut().zip(version.split('.')) {
                *number = part.parse().unwrap_or_default();
            }
            numbers
        })
    };
    Some(parts(a)?.cmp(&parts(b)?))
}

pub fn is_newer(version: &str, than: &str) -> bool {
    compare(version, than) == Some(Ordering::Greater)
}

/// The version in the name of a setup file, `None` for every other name.
pub fn version_in_file_name(name: &str) -> Option<&str> {
    name.strip_prefix(SETUP_PREFIX)?
        .strip_suffix(SETUP_SUFFIX)
        .filter(|version| is_version(version))
}

fn is_digest(digest: &str) -> bool {
    digest.len() == 64
        && digest
            .bytes()
            .all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
}

fn is_signed(message: &str, signature: &str, public_key: &str) -> bool {
    if sodiumoxide::init().is_err() {
        return false;
    }
    let (Ok(signature), Ok(key)) = (STANDARD.decode(signature), STANDARD.decode(public_key)) else {
        return false;
    };
    let (Ok(signature), Some(key)) = (
        sign::Signature::from_bytes(&signature),
        sign::PublicKey::from_slice(&key),
    ) else {
        return false;
    };
    sign::verify_detached(&signature, message.as_bytes(), &key)
}

/// The address a redirect of `current` leads to, if it may be followed: https and our own host
/// only. `followed` counts the redirects before this one.
pub fn redirect(current: &str, location: &str, followed: usize) -> Result<String, &'static str> {
    if followed >= MAX_REDIRECTS {
        return Err("too many redirects");
    }
    let next = Url::parse(current)
        .and_then(|url| url.join(location))
        .map_err(|_| "the redirect is malformed")?;
    if !is_our_url(&next) {
        return Err("the redirect leads elsewhere");
    }
    Ok(next.into())
}

fn is_our_url(url: &Url) -> bool {
    url.scheme() == "https"
        && url.host_str() == Some(HOST)
        && url.port().is_none()
        && url.username().is_empty()
        && url.password().is_none()
}

/// Whether `url` leads to our own site, encrypted.
pub fn is_our_address(url: &str) -> bool {
    Url::parse(url).is_ok_and(|url| is_our_url(&url))
}

/// Whether both are the same address: an HTTP client that followed a redirect by itself would have
/// ended at another one.
pub fn is_same_url(a: &str, b: &Url) -> bool {
    Url::parse(a).is_ok_and(|a| a == *b)
}

/// Whether `version` may be installed without being asked for, after the `last` attempt (version
/// and time in seconds).
pub fn may_attempt(last: Option<(&str, i64)>, version: &str, now: i64) -> bool {
    match last {
        Some((tried, time)) if tried == version => {
            // A time in the future comes from a clock that has been set back since.
            time > now || now - time >= ATTEMPT_INTERVAL
        }
        _ => true,
    }
}

/// How the `last` attempt (version and time in seconds) has ended, asked by the version `running` now:
/// `Some(true)` if it is the one that was installed, `Some(false)` if the older one is still there or
/// if it is mixed with the new one (`is_partial`): the version alone is only that of one file.
/// `None` if there was no attempt just now.
pub fn outcome(
    last: Option<(&str, i64)>,
    running: &str,
    now: i64,
    is_partial: bool,
) -> Option<bool> {
    let (tried, time) = last?;
    if !(0..=SETUP_TIME).contains(&(now - time)) {
        return None;
    }
    match compare(tried, running)? {
        Ordering::Equal => Some(!is_partial),
        Ordering::Greater => Some(false),
        Ordering::Less => None,
    }
}

/// Whether a process of the program has a window that an update would close under the user's hands:
/// everything but the known background ones. Without readable arguments it counts as one.
pub fn has_window(arguments: &[String]) -> bool {
    !matches!(
        arguments.get(1).map(|arg| arg.as_str()),
        Some(
            "--service"
                | "--server"
                | "--tray"
                | "--cm"
                | "--cm-no-ui"
                | "--update"
                | "--check-hwcodec-config"
        )
    )
}

/// Whether "Quit" in the menu of the tray icon ends a process: the windows and what belongs to a
/// session, but not the tray icon, the service and its server, nor an installation or an update.
pub fn ends_with_quit(arguments: &[String]) -> bool {
    match arguments.get(1).map(|arg| arg.as_str()) {
        None => !arguments.is_empty(),
        Some(arg) => {
            !arg.starts_with("--")
                || matches!(
                    arg,
                    "--connect"
                        | "--play"
                        | "--file-transfer"
                        | "--view-camera"
                        | "--port-forward"
                        | "--rdp"
                        | "--terminal"
                        | "--terminal-admin"
                        | "--cm"
                        | "--cm-no-ui"
                        | "--whiteboard"
                        | "--check-hwcodec-config"
                )
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const DIGEST: &str = "11fa7f5fd1a835df9f4c722e39ea491c14b6cd239d8889621af2a67701aa7857";
    /// The first release published with a signature; made with the real key.
    const REAL: (&str, &str, &str) = (
        "1.5.5.2",
        "418032a1f0e0abf1305f5c98a875784f5ce2f84b102fcf563f1ef430cb64079d",
        "kmvlUfl2WcvlpyZk77ZkofMiajf61AQnvp2DdfKuRgtL5QG7nG6Xi9W6l79jLFSBCltlCkQTiOK4aRQKm/zhCw==",
    );

    struct Signer(String, sign::SecretKey);

    impl Signer {
        fn new() -> Self {
            sodiumoxide::init().unwrap();
            let (public, secret) = sign::gen_keypair();
            Self(STANDARD.encode(public.0), secret)
        }

        fn sign(&self, text: &str) -> String {
            STANDARD.encode(sign::sign_detached(text.as_bytes(), &self.1).to_bytes())
        }

        fn release(&self, version: &str, digest: &str) -> String {
            let signature = self.sign(&format!("adadesk-surum-1\n{version}\n{digest}\n"));
            json(version, digest, &signature)
        }

        fn accepts(&self, body: &str) -> bool {
            Release::parse(body.as_bytes(), &self.0).is_ok()
        }
    }

    fn json(version: &str, digest: &str, signature: &str) -> String {
        format!(r#"{{"s":1,"surum":"{version}","ozet":"{digest}","imza":"{signature}"}}"#)
    }

    fn changed(text: &str, at: usize) -> String {
        let other = if text.as_bytes()[at] == b'1' {
            "2"
        } else {
            "1"
        };
        format!("{}{other}{}", &text[..at], &text[at + 1..])
    }

    #[test]
    fn test_real_signature() {
        let (version, digest, signature) = REAL;
        let release =
            Release::parse(json(version, digest, signature).as_bytes(), PUBLIC_KEY).unwrap();
        assert_eq!(release.version(), version);
        assert_eq!(release.digest(), digest);
        assert_eq!(release.size(), None);
        let accepts = |v: &str, d: &str, s: &str| {
            Release::parse(json(v, d, s).as_bytes(), PUBLIC_KEY).is_ok()
        };
        for at in (0..version.len()).step_by(2) {
            assert!(!accepts(&changed(version, at), digest, signature));
        }
        for at in 0..digest.len() {
            assert!(!accepts(version, &changed(digest, at), signature));
        }
        // The last character before the padding holds bits that must be zero.
        for at in 0..86 {
            assert!(!accepts(version, digest, &changed(signature, at)));
        }
    }

    #[test]
    fn test_signed_fields() {
        let signer = Signer::new();
        let good = signer.release("1.5.5.4", DIGEST);
        assert!(signer.accepts(&good));
        assert!(!Signer::new().accepts(&good));
        assert!(Release::parse(good.as_bytes(), PUBLIC_KEY).is_err());

        // Signatures for something else.
        for text in [
            format!("adadesk-surum-1\n1.5.5.4\n{DIGEST}"),
            format!("adadesk-surum-2\n1.5.5.4\n{DIGEST}\n"),
            format!("adadesk-surum-1\n1.5.5.5\n{DIGEST}\n"),
            format!("1.5.5.4\n{DIGEST}\n"),
            "adadesk-enaz-1\n1.5.5.4\n".to_owned(),
        ] {
            assert!(
                !signer.accepts(&json("1.5.5.4", DIGEST, &signer.sign(&text))),
                "{text}"
            );
        }

        // Broken base64 and wrong lengths.
        let signature = signer.sign(&format!("adadesk-surum-1\n1.5.5.4\n{DIGEST}\n"));
        assert!(signer.accepts(&json("1.5.5.4", DIGEST, &signature)));
        for signature in [
            String::new(),
            "x".to_owned(),
            "****".to_owned(),
            "=".repeat(88),
            signature[..86].to_owned(),
            format!("{signature} "),
            format!("{signature}AAAA"),
            STANDARD.encode([0u8; 63]),
            STANDARD.encode([0u8; 64]),
            STANDARD.encode([255u8; 64]),
            STANDARD.encode([0u8; 65]),
        ] {
            assert!(
                !signer.accepts(&json("1.5.5.4", DIGEST, &signature)),
                "{signature}"
            );
        }
        for key in ["", "x", "****", &STANDARD.encode([1u8; 31])] {
            assert!(Release::parse(good.as_bytes(), key).is_err(), "{key}");
        }
    }

    #[test]
    fn test_parse() {
        let signer = Signer::new();
        let good = signer.release("1.5.5.4", DIGEST);
        let with = |more: &str| good.replace("\"s\":1,", &format!("\"s\":1,{more},"));
        let size = |body: &str| Release::parse(body.as_bytes(), &signer.0).unwrap().size();
        assert_eq!(size(&with("\"boyut\":25861632")), Some(25861632));
        for odd in ["0", "-5", "\"5\"", "1.5", "null", "209715201"] {
            assert_eq!(size(&with(&format!("\"boyut\":{odd}"))), None, "{odd}");
        }
        assert!(signer.accepts(&with(r#""enAz":"1.5.5.3","enAzImza":"x","yeni":[1,{}]"#)));

        for body in [
            "",
            "{}",
            "[]",
            "null",
            "<!doctype html>",
            &good[1..],
            &good.replace("\"s\":1", "\"s\":2"),
            &good.replace("\"s\":1,", ""),
            &good.replace("\"1.5.5.4\"", "1.5"),
            &good.replace("ozet", "Ozet"),
            &good.replace("imza", "enAzImza"),
        ] {
            assert!(!signer.accepts(body), "{body}");
        }
        // Signed, but not of the agreed form.
        for version in [
            "1",
            "1.2.3.4.5",
            "1.5.5.4 ",
            "v1.5",
            "1..5",
            "../1.5",
            "1.5\\n",
            "1000.1",
        ] {
            assert!(
                !signer.accepts(&signer.release(version, DIGEST)),
                "{version}"
            );
        }
        for digest in [&DIGEST.to_uppercase(), &DIGEST[1..], &format!("{DIGEST}0")] {
            assert!(
                !signer.accepts(&signer.release("1.5.5.4", digest)),
                "{digest}"
            );
        }
        let limit = MAX_RELEASE_BYTES as usize;
        assert!(signer.accepts(&format!("{good:limit$}")));
        assert!(!signer.accepts(&format!("{good:0$}", limit + 1)));
    }

    #[test]
    fn test_versions() {
        for version in ["1.5", "1.5.5", "1.5.5.2", "0.0", "999.999.999.999"] {
            assert!(is_version(version), "{version}");
        }
        for version in [
            "", "1", ".", "1.", ".1", "1.-5", "1.+5", "1. 5", "1.x", "1.5\n", "١.٥",
        ] {
            assert!(!is_version(version), "{version}");
        }
        for (new, old) in [
            ("1.5.5.3", "1.5.5.2"),
            ("1.5.5.10", "1.5.5.9"),
            ("1.5.6", "1.5.5.99"),
            ("1.10", "1.9.9.9"),
            ("2.0", "1.999.999.999"),
            ("1.5.0.1", "1.5"),
            ("1.6", "1.5.5.3"),
            ("1.6", "1.5.5.2"),
            ("1.6.1", "1.6"),
            ("1.10", "1.9"),
        ] {
            assert!(is_newer(new, old) && !is_newer(old, new), "{new} {old}");
        }
        for (a, b) in [("1.5.5.3", "1.5.5.3"), ("1.5", "1.5.0.0"), ("1.05", "1.5")] {
            assert!(!is_newer(a, b) && !is_newer(b, a), "{a} {b}");
        }
        // What cannot be read is never newer, nor older.
        assert!(!is_newer("x", "1.5") && !is_newer("9.9", "x") && !is_newer("9.9", ""));
    }

    #[test]
    fn test_file_names() {
        let signer = Signer::new();
        let body = signer.release("1.5.5.4", DIGEST);
        let release = Release::parse(body.as_bytes(), &signer.0).unwrap();
        assert_eq!(release.setup_file_name(), "adadesk-1.5.5.4.exe");
        assert_eq!(
            version_in_file_name(&release.setup_file_name()),
            Some("1.5.5.4")
        );
        assert!(release.is_newer_than("1.5.5.3") && !release.is_newer_than("1.5.5.4"));
        assert!(release.has_digest(DIGEST));
        assert!(!release.has_digest(&changed(DIGEST, 5)) && !release.has_digest(""));
        for name in [
            "adadesk-.exe",
            "adadesk-1.5.5.4.msi",
            "adadesk-1.5.5.4-x86_64.exe",
            "adadesk-..\\1.5.exe",
            "adadesk.exe",
            "durum.json",
        ] {
            assert_eq!(version_in_file_name(name), None, "{name}");
        }
    }

    #[test]
    fn test_our_address() {
        for url in [
            RELEASE_URL,
            SETUP_URL,
            "https://adadesk.kktc.co/akis.json",
            "https://adadesk.kktc.co/vitrin/r/a.png",
        ] {
            assert!(is_our_address(url), "{url}");
        }
        for url in [
            "",
            "/akis.json",
            "http://adadesk.kktc.co/akis.json",
            "https://adadesk.kktc.co:8443/akis.json",
            "https://adadesk.kktc.co@example.com/akis.json",
            "https://a@adadesk.kktc.co/akis.json",
            "https://example.com/akis.json",
            "file:///C:/a",
        ] {
            assert!(!is_our_address(url), "{url}");
        }
    }

    #[test]
    fn test_redirects() {
        let to = |location: &str| redirect(SETUP_URL, location, 0);
        for (location, target) in [
            ("/dosya/a.exe", "https://adadesk.kktc.co/dosya/a.exe"),
            ("dosya/a.exe", "https://adadesk.kktc.co/dosya/a.exe"),
            ("https://ADADESK.kktc.co:443/a", "https://adadesk.kktc.co/a"),
            ("//adadesk.kktc.co/a", "https://adadesk.kktc.co/a"),
        ] {
            assert_eq!(to(location).as_deref(), Ok(target));
        }
        for location in [
            "http://adadesk.kktc.co/a",
            "https://kktc.co/a",
            "https://x.adadesk.kktc.co/a",
            "https://adadesk.kktc.co.example.com/a",
            "https://adadesk.kktc.co@example.com/a",
            "https://user@adadesk.kktc.co/a",
            "https://adadesk.kktc.co:8443/a",
            "//example.com/a",
            "\\\\example.com\\a",
            "file:///C:/a.exe",
            "https://",
        ] {
            assert!(to(location).is_err(), "{location}");
        }
        assert!(redirect(SETUP_URL, "/a", MAX_REDIRECTS - 1).is_ok());
        assert!(redirect(SETUP_URL, "/a", MAX_REDIRECTS).is_err());
        for url in [RELEASE_URL, SETUP_URL] {
            let parsed = Url::parse(url).unwrap();
            assert!(is_our_url(&parsed) && is_same_url(url, &parsed));
        }
        assert!(!is_same_url(RELEASE_URL, &Url::parse(SETUP_URL).unwrap()));
    }

    #[test]
    fn test_attempts() {
        let now = 1_800_000_000;
        assert!(may_attempt(None, "1.5.5.4", now));
        let last = |time| Some(("1.5.5.4", time));
        assert!(!may_attempt(last(now), "1.5.5.4", now));
        assert!(!may_attempt(
            last(now - ATTEMPT_INTERVAL + 1),
            "1.5.5.4",
            now
        ));
        assert!(may_attempt(last(now - ATTEMPT_INTERVAL), "1.5.5.4", now));
        assert!(may_attempt(last(now), "1.5.5.5", now));
        assert!(may_attempt(last(now + 60), "1.5.5.4", now));
    }

    #[test]
    fn test_outcome() {
        let now = 1_800_000_000;
        let after = |seconds| outcome(Some(("1.6.1", now - seconds)), "1.6.1", now, false);
        assert_eq!(after(0), Some(true));
        assert_eq!(after(SETUP_TIME), Some(true));
        assert_eq!(after(SETUP_TIME + 1), None);
        assert_eq!(after(-1), None);
        let of = |tried| outcome(Some((tried, now - 30)), "1.6.1", now, false);
        assert_eq!(of("1.7"), Some(false));
        // Installed by hand over a version that was tried.
        assert_eq!(of("1.6"), None);
        assert_eq!(of("x"), None);
        assert_eq!(outcome(None, "1.6.1", now, false), None);
        // The library is new, but some other file is not.
        let partial = |tried, time| outcome(Some((tried, time)), "1.6.1", now, true);
        assert_eq!(partial("1.6.1", now - 30), Some(false));
        assert_eq!(partial("1.7", now - 30), Some(false));
        assert_eq!(partial("1.6", now - 30), None);
        assert_eq!(partial("1.6.1", now - SETUP_TIME - 1), None);
        assert_eq!(outcome(None, "1.6.1", now, true), None);
    }

    #[test]
    fn test_pause_after_failures() {
        let hours: Vec<_> = (0..8).map(hours_after).collect();
        assert_eq!(hours, [1, 1, 2, 4, 8, 16, 24, 24]);
        assert_eq!(hours_after(u32::MAX), 24);
    }

    #[test]
    fn test_windows_of_the_program() {
        let has = |arguments: &[&str]| {
            has_window(&arguments.iter().map(|x| x.to_string()).collect::<Vec<_>>())
        };
        assert!(has(&["Adadesk.exe"]));
        assert!(has(&["Adadesk.exe", "--connect", "123"]));
        assert!(has(&["Adadesk.exe", "--install"]));
        assert!(has(&["Adadesk.exe", "adadesk://123"]));
        assert!(has(&[]));
        for background in ["--service", "--server", "--tray", "--cm", "--update"] {
            assert!(!has(&["Adadesk.exe", background]));
        }
    }

    #[test]
    fn test_what_quit_ends() {
        let ends = |arguments: &[&str]| {
            ends_with_quit(&arguments.iter().map(|x| x.to_string()).collect::<Vec<_>>())
        };
        assert!(ends(&["Adadesk.exe"]));
        assert!(ends(&["Adadesk.exe", "adadesk://settings"]));
        assert!(ends(&["Adadesk.exe", "--connect", "123"]));
        assert!(ends(&["Adadesk.exe", "--cm"]));
        // Not readable: nobody knows what it is.
        assert!(!ends(&[]));
        for other in [
            "--service",
            "--server",
            "--tray",
            "--update",
            "--install",
            "--silent-install",
            "--replace-files",
            "--uninstall",
        ] {
            assert!(!ends(&["Adadesk.exe", other]), "{other}");
        }
    }
}
