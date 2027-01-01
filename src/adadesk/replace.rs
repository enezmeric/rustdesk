//! Puts the files of another version into the installation folder: all of them or none. An
//! installation that is half old and half new does not work, and nobody would see why.
//!
//! The new files are first copied beside the old ones, then the old ones are moved aside and the new
//! ones into their place. Moving takes no time, and Windows allows it even for an exe or dll in use,
//! which it does not let anybody overwrite. If one file fails, everything goes back.

use super::release::{FOLDER, PARTIAL_FILE};
use std::{
    fs::{self, File},
    io::{Error, ErrorKind, Read, Result},
    path::{Path, PathBuf},
    time::{Duration, Instant},
};

/// Below the installation folder: the new files until they are in place, and the old ones, which stay
/// there while a program still uses them. In the second a numbered folder for each time.
const NEW: &str = "yeni.gecici";
const OLD: &str = "eski.gecici";

/// A virus scanner may hold a file for a moment.
const PATIENCE: Duration = Duration::from_secs(15);
const PAUSE: Duration = Duration::from_millis(250);

/// Copies the files of the folder `from` into `to`; its `exe` gets the name `installed_exe` there.
/// `before_moving` is called once the new files are all there. After an error the old files are in
/// place, unless `PARTIAL_FILE` is there too.
pub fn replace_all(
    from: &Path,
    exe: &str,
    to: &Path,
    installed_exe: &str,
    before_moving: impl FnOnce(),
) -> Result<()> {
    replace_within(PATIENCE, from, exe, to, installed_exe, before_moving)
}

fn replace_within(
    patience: Duration,
    from: &Path,
    exe: &str,
    to: &Path,
    installed_exe: &str,
    before_moving: impl FnOnce(),
) -> Result<()> {
    fs::create_dir_all(to)?;
    if fs::canonicalize(from)? == fs::canonicalize(to)? {
        return Err(Error::new(
            ErrorKind::InvalidInput,
            "these are the same files",
        ));
    }
    let files: Vec<(PathBuf, PathBuf)> = list(from)?
        .into_iter()
        .map(|file| {
            let is_exe = file
                .to_str()
                .is_some_and(|file| file.eq_ignore_ascii_case(exe));
            let target = if is_exe {
                PathBuf::from(installed_exe)
            } else {
                file.clone()
            };
            (from.join(file), target)
        })
        .collect();
    if !files
        .iter()
        .any(|(_, file)| file == Path::new(installed_exe))
    {
        return Err(Error::new(
            ErrorKind::NotFound,
            "there is no program to copy",
        ));
    }
    let new = to.join(NEW);
    if new.exists() {
        fs::remove_dir_all(&new)?;
    }
    let staged = files.iter().try_for_each(|(source, file)| {
        let copy = new.join(file);
        create_parent(&copy)?;
        fs::copy(source, &copy).map(|_| ())
    });
    if let Err(err) = staged {
        fs::remove_dir_all(&new).ok();
        return Err(err);
    }

    before_moving();
    let marker = to.join(FOLDER).join(PARTIAL_FILE);
    if marker.exists() {
        // The computer went off in the middle of the last time.
        if let Some(old) = last_old(to) {
            put_back(&old, to, patience)?;
        }
    }
    create_parent(&marker)?;
    File::create(&marker)?;
    let old = to.join(OLD).join((last_number(to) + 1).to_string());
    let mut added = Vec::new();
    let replaced = files
        .iter()
        .try_for_each(|(_, file)| {
            let target = to.join(file);
            if target.symlink_metadata().is_ok() {
                move_file(&target, &old.join(file), patience)?;
            } else {
                added.push(target.clone());
            }
            move_file(&new.join(file), &target, patience)
        })
        .and_then(|()| {
            files.iter().try_for_each(|(source, file)| {
                if is_same(source, &to.join(file))? {
                    Ok(())
                } else {
                    Err(Error::new(
                        ErrorKind::InvalidData,
                        format!("{} is not the new one", file.display()),
                    ))
                }
            })
        });
    if let Err(err) = replaced {
        for file in added {
            fs::remove_file(file).ok();
        }
        if let Err(stuck) = put_back(&old, to, patience) {
            return Err(Error::new(
                err.kind(),
                format!("{err}; and the old files could not be put back: {stuck}"),
            ));
        }
        fs::remove_file(&marker).ok();
        remove_old(to);
        return Err(err);
    }
    fs::remove_file(&marker)?;
    remove_old(to);
    Ok(())
}

/// Deletes what is not used any more, as far as no program holds it, and returns what is left, each
/// folder after what is in it. Nothing while an update is unfinished: it may have to go back.
pub fn remove_old(to: &Path) -> Vec<PathBuf> {
    if to.join(FOLDER).join(PARTIAL_FILE).exists() {
        return Vec::new();
    }
    let mut left = Vec::new();
    for folder in [NEW, OLD] {
        remove_or_list(&to.join(folder), &mut left);
    }
    left
}

fn remove_or_list(path: &Path, left: &mut Vec<PathBuf>) {
    let Ok(metadata) = path.symlink_metadata() else {
        return;
    };
    let removed = if metadata.is_dir() {
        for entry in fs::read_dir(path).into_iter().flatten().flatten() {
            remove_or_list(&entry.path(), left);
        }
        fs::remove_dir(path)
    } else {
        fs::remove_file(path)
    };
    if removed.is_err() {
        left.push(path.to_owned());
    }
}

/// The files below `folder`, relative to it.
fn list(folder: &Path) -> Result<Vec<PathBuf>> {
    fn add(folder: &Path, below: &Path, files: &mut Vec<PathBuf>) -> Result<()> {
        for entry in fs::read_dir(folder.join(below))? {
            let entry = entry?;
            let path = below.join(entry.file_name());
            if fs::metadata(entry.path())?.is_dir() {
                add(folder, &path, files)?;
            } else {
                files.push(path);
            }
        }
        Ok(())
    }
    let mut files = Vec::new();
    add(folder, Path::new(""), &mut files)?;
    Ok(files)
}

fn last_number(to: &Path) -> u32 {
    fs::read_dir(to.join(OLD))
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|entry| entry.file_name().to_str()?.parse().ok())
        .max()
        .unwrap_or(0)
}

fn last_old(to: &Path) -> Option<PathBuf> {
    match last_number(to) {
        0 => None,
        number => Some(to.join(OLD).join(number.to_string())),
    }
}

/// Everything in `old` back to its place. What stands there now is the new one.
fn put_back(old: &Path, to: &Path, patience: Duration) -> Result<()> {
    if !old.exists() {
        return Ok(());
    }
    let mut first = Ok(());
    for file in list(old)? {
        let target = to.join(&file);
        let moved = if target.symlink_metadata().is_ok() {
            // Aside, not deleted: the new one may have been started meanwhile.
            let aside = to.join(NEW).join("geri").join(&file);
            fs::remove_file(&aside).ok();
            move_file(&target, &aside, patience)
        } else {
            Ok(())
        };
        let moved = moved.and_then(|()| move_file(&old.join(&file), &target, patience));
        if first.is_ok() {
            first = moved;
        }
    }
    first
}

fn create_parent(file: &Path) -> Result<()> {
    file.parent().map_or(Ok(()), fs::create_dir_all)
}

fn move_file(from: &Path, to: &Path, patience: Duration) -> Result<()> {
    create_parent(to)?;
    let started = Instant::now();
    loop {
        match fs::rename(from, to) {
            Ok(()) => return Ok(()),
            Err(err) if err.kind() == ErrorKind::NotFound || started.elapsed() >= patience => {
                return Err(Error::new(
                    err.kind(),
                    format!("{} cannot be moved: {err}", from.display()),
                ));
            }
            Err(_) => std::thread::sleep(PAUSE),
        }
    }
}

fn is_same(one: &Path, other: &Path) -> Result<bool> {
    let (mut one, mut other) = (File::open(one)?, File::open(other)?);
    let length = one.metadata()?.len();
    if length != other.metadata()?.len() {
        return Ok(false);
    }
    let mut left = length;
    let (mut a, mut b) = (vec![0; 1 << 16], vec![0; 1 << 16]);
    while left > 0 {
        let part = left.min(a.len() as u64) as usize;
        one.read_exact(&mut a[..part])?;
        other.read_exact(&mut b[..part])?;
        if a[..part] != b[..part] {
            return Ok(false);
        }
        left -= part as u64;
    }
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Folders(PathBuf);

    impl Folders {
        /// "setup" with the new version, "program" with the old one and a file of its own.
        fn new(name: &str) -> Self {
            let root = std::env::temp_dir().join(format!("adadesk-{name}-{}", std::process::id()));
            fs::remove_dir_all(&root).ok();
            let folders = Self(root);
            for (file, text) in [
                ("setup/setup.exe", "new exe"),
                ("setup/lib.dll", "new lib, longer"),
                ("setup/data/app.so", "new app"),
                ("setup/data/added.txt", "added"),
                ("program/Adadesk.exe", "old exe"),
                ("program/lib.dll", "old lib"),
                ("program/data/app.so", "old app"),
                ("program/guncelleme/durum.json", "{}"),
            ] {
                folders.write(file, text);
            }
            folders
        }

        fn write(&self, file: &str, text: &str) {
            let file = self.0.join(file);
            create_parent(&file).unwrap();
            fs::write(file, text).unwrap();
        }

        fn program(&self) -> PathBuf {
            self.0.join("program")
        }

        fn replace(&self, before_moving: impl FnOnce()) -> Result<()> {
            replace_within(
                Duration::ZERO,
                &self.0.join("setup"),
                "Setup.exe",
                &self.program(),
                "Adadesk.exe",
                before_moving,
            )
        }

        fn files(&self) -> Vec<(String, String)> {
            let mut files: Vec<_> = list(&self.program())
                .unwrap()
                .into_iter()
                .map(|file| {
                    let text = fs::read_to_string(self.program().join(&file)).unwrap();
                    (file.to_str().unwrap().replace('\\', "/"), text)
                })
                .collect();
            files.sort();
            files
        }
    }

    impl Drop for Folders {
        fn drop(&mut self) {
            fs::remove_dir_all(&self.0).ok();
        }
    }

    fn texts(files: &[(&str, &str)]) -> Vec<(String, String)> {
        files
            .iter()
            .map(|(file, text)| (file.to_string(), text.to_string()))
            .collect()
    }

    const ALL_OLD: &[(&str, &str)] = &[
        ("Adadesk.exe", "old exe"),
        ("data/app.so", "old app"),
        ("guncelleme/durum.json", "{}"),
        ("lib.dll", "old lib"),
    ];
    const ALL_NEW: &[(&str, &str)] = &[
        ("Adadesk.exe", "new exe"),
        ("data/added.txt", "added"),
        ("data/app.so", "new app"),
        ("guncelleme/durum.json", "{}"),
        ("lib.dll", "new lib, longer"),
    ];

    #[test]
    fn test_all_are_replaced() {
        let folders = Folders::new("all");
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files(), texts(ALL_NEW));
        assert!(!folders.program().join(OLD).exists());
        assert!(!folders.program().join(NEW).exists());
        // And into an empty folder.
        fs::remove_dir_all(folders.program()).unwrap();
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files().len(), ALL_NEW.len() - 1);
    }

    #[test]
    fn test_one_fails_all_go_back() {
        for missing in ["Adadesk.exe", "lib.dll", "data/app.so", "data/added.txt"] {
            let folders = Folders::new("back");
            let file = folders.program().join(NEW).join(missing);
            let result = folders.replace(|| fs::remove_file(file).unwrap());
            assert!(result.is_err());
            assert_eq!(folders.files(), texts(ALL_OLD), "{missing}");
        }
        // Everything was moved, but one is not what it should be.
        let folders = Folders::new("wrong");
        let file = folders.program().join(NEW).join("lib.dll");
        let result = folders.replace(|| fs::write(file, "new lib, l0nger").unwrap());
        assert!(result.unwrap_err().to_string().contains("lib.dll"));
        assert_eq!(folders.files(), texts(ALL_OLD));
    }

    #[test]
    fn test_nothing_to_copy() {
        let folders = Folders::new("nothing");
        fs::remove_file(folders.0.join("setup/setup.exe")).unwrap();
        assert!(folders
            .replace(|| panic!("the old ones are untouched"))
            .is_err());
        assert_eq!(folders.files(), texts(ALL_OLD));
        let program = folders.program();
        assert!(replace_all(&program, "Adadesk.exe", &program, "Adadesk.exe", || {}).is_err());
        assert_eq!(folders.files(), texts(ALL_OLD));
    }

    #[test]
    fn test_goes_on_after_an_interruption() {
        let folders = Folders::new("interrupted");
        // The exe was replaced, the rest not, and then this one fails too.
        fs::create_dir_all(folders.program().join("eski.gecici/3")).unwrap();
        fs::rename(
            folders.program().join("Adadesk.exe"),
            folders.program().join("eski.gecici/3/Adadesk.exe"),
        )
        .unwrap();
        folders.write("program/Adadesk.exe", "new exe");
        folders.write("program/guncelleme/yarim.txt", "");
        assert!(remove_old(&folders.program()).is_empty());
        assert!(folders.program().join("eski.gecici/3/Adadesk.exe").exists());
        let file = folders.program().join(NEW).join("lib.dll");
        assert!(folders.replace(|| fs::remove_file(file).unwrap()).is_err());
        assert_eq!(folders.files(), texts(ALL_OLD));
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files(), texts(ALL_NEW));
    }

    /// As Windows does it with a program that is running: it can be moved, not overwritten.
    #[cfg(windows)]
    #[test]
    fn test_files_in_use() {
        use std::os::windows::fs::OpenOptionsExt;
        const FILE_SHARE_READ: u32 = 1;
        const FILE_SHARE_DELETE: u32 = 4;
        let open = |folders: &Folders, share| {
            fs::OpenOptions::new()
                .read(true)
                .share_mode(share)
                .open(folders.program().join("lib.dll"))
                .unwrap()
        };
        let folders = Folders::new("used");
        let used = open(&folders, FILE_SHARE_READ | FILE_SHARE_DELETE);
        folders.replace(|| {}).unwrap();
        drop(used);
        remove_old(&folders.program());
        assert_eq!(folders.files(), texts(ALL_NEW));
        // One that cannot even be moved.
        let folders = Folders::new("locked");
        let locked = open(&folders, FILE_SHARE_READ);
        assert!(folders.replace(|| {}).is_err());
        drop(locked);
        assert_eq!(folders.files(), texts(ALL_OLD));
    }
}
