/// Adadesk: our version, "1.6"; `version` in Cargo.toml is that of RustDesk.
#[cfg(windows)]
const VERSION_FILE: &str = "../../flutter/lib/adadesk/version.dart";

#[cfg(windows)]
fn adadesk_version() -> String {
    let file = std::fs::read_to_string(VERSION_FILE).expect("version.dart");
    file.split_once("kAdadeskVersion = '")
        .and_then(|(_, rest)| rest.split_once('\''))
        .map(|(version, _)| version.to_owned())
        .expect("the version of Adadesk was not found")
}

fn main() {
    #[cfg(windows)]
    {
        use std::io::Write;
        for file in [
            VERSION_FILE,
            "build.rs",
            "Cargo.toml",
            "../../res/icon.ico",
            "../../res/manifest.xml",
        ] {
            println!("cargo:rerun-if-changed={file}");
        }
        let version = adadesk_version();
        // Four numbers of 16 bits each, missing ones are zero: "1.6" is 1.6.0.0.
        let number = version
            .split('.')
            .chain(["0", "0"])
            .take(4)
            .fold(0u64, |number, part| {
                (number << 16) | u64::from(part.parse::<u16>().expect("version number"))
            });
        let mut res = winres::WindowsResource::new();
        res.set("FileVersion", &version)
            .set("ProductVersion", &version)
            .set_version_info(winres::VersionInfo::FILEVERSION, number)
            .set_version_info(winres::VersionInfo::PRODUCTVERSION, number)
            .set_icon("../../res/icon.ico")
            .set_language(winapi::um::winnt::MAKELANGID(
                winapi::um::winnt::LANG_ENGLISH,
                winapi::um::winnt::SUBLANG_ENGLISH_US,
            ))
            .set_manifest_file("../../res/manifest.xml");
        match res.compile() {
            Err(e) => {
                write!(std::io::stderr(), "{}", e).unwrap();
                std::process::exit(1);
            }
            Ok(_) => {}
        }
    }
}
