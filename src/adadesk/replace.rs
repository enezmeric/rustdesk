//! Puts the files of another version into the installation folder: all of them or none. An
//! installation that is half old and half new does not work, and nobody would see why.
//!
//! The new files are first copied beside the old ones, then the old ones are moved aside and the new
//! ones into their place. Moving takes no time, and Windows allows it even for an exe or dll in use,
//! which it does not let anybody overwrite. If one file fails, everything goes back.
//!
//! What goes on is written down first (`Journal`). If the computer goes off in the middle, the service
//! or the main window puts the old files back the next time it starts (`recover`), and so does the next
//! update. Neither can if the program does not start at all with the files as they are: then the setup
//! has to be run again, which needs nothing of what is installed.

use super::release::{FOLDER, PARTIAL_FILE};
use std::{
    fs::{self, File, OpenOptions},
    io::{Error, ErrorKind, Read, Result, Seek, SeekFrom, Write},
    path::{Component, Path, PathBuf},
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

/// Below the installation folder: the new files until they are in place, and the old ones, which stay
/// there while a program still uses them. Each time a folder of its own in both, whose name never comes
/// again: Windows may still have to delete a file of an earlier one when it starts.
const NEW: &str = "yeni.gecici";
const OLD: &str = "eski.gecici";

/// The program does not start without it, and `recover` is in it.
const LIBRARY: &str = "librustdesk.dll";

/// A virus scanner may hold a file for a moment.
const PATIENCE: Duration = Duration::from_secs(15);
/// Windows waits 30 seconds for a service to start.
const PATIENCE_AT_START: Duration = Duration::from_secs(8);
const PAUSE: Duration = Duration::from_millis(250);

/// Copies the files of the folder `from` into `to`; its `exe` gets the name `installed_exe` there.
/// `before_moving` is called once the new files are all there. After an error the old files are in
/// place, unless `is_unfinished`.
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
    if overlaps(from, to) {
        return Err(Error::new(
            ErrorKind::InvalidInput,
            "one of the folders is in the other, or not a full path",
        ));
    }
    fs::create_dir_all(to)?;
    let files = files_to_copy(from, exe, installed_exe)?;
    for folder in [NEW, OLD] {
        let folder = to.join(folder);
        if is_link(&folder) {
            remove_link(&folder)?;
        }
    }
    remove_or_list(&to.join(NEW), &mut Vec::new());
    let id = new_id(to);
    let staged = stage(&files, &to.join(NEW).join(&id));
    if let Err(err) = staged {
        remove_or_list(&to.join(NEW), &mut Vec::new());
        return Err(err);
    }

    before_moving();
    // The computer went off in the middle of the last time.
    if let Some(journal) = Journal::read(to).filter(|journal| !journal.done) {
        let marker = lock(to)?;
        journal.go_back(to, patience)?;
        finish(to, marker);
    }
    let journal = Journal::new(id, to, &files);
    let marker = journal.write(to)?;
    let replaced = files
        .iter()
        .try_for_each(|file| journal.move_in(to, &file.target, patience))
        .and_then(|()| files.iter().try_for_each(|file| file.check(to)));
    if let Err(err) = replaced {
        if let Err(stuck) = journal.go_back(to, patience) {
            return Err(Error::new(
                err.kind(),
                format!("{err}; and the old files could not be put back: {stuck}"),
            ));
        }
        finish(to, marker);
        remove_old(to);
        return Err(err);
    }
    finish(to, marker);
    remove_old(to);
    Ok(())
}

/// Puts the old files back if the computer went off in the middle of an update. To be called by the
/// installed program when it starts; a program can be moved while it runs. `Ok(true)` if that has been
/// done. An error if it may not write there, or if another process is at it.
pub fn recover(to: &Path, installed_exe: &str) -> Result<bool> {
    recover_within(PATIENCE_AT_START, to, installed_exe)
}

fn recover_within(patience: Duration, to: &Path, installed_exe: &str) -> Result<bool> {
    if !can_go_back(to, installed_exe) {
        return Ok(false);
    }
    let marker = lock(to)?;
    // The other process may just have finished.
    let Some(journal) = Journal::read(to).filter(|journal| !journal.done) else {
        return Ok(false);
    };
    journal.go_back(to, patience)?;
    finish(to, marker);
    remove_old(to);
    Ok(true)
}

/// Whether an update was interrupted and there is an old version to go back to. Without one, the first
/// installation was: nothing would be left.
pub fn can_go_back(to: &Path, installed_exe: &str) -> bool {
    Journal::read(to).is_some_and(|journal| {
        !journal.done
            && !journal
                .added
                .iter()
                .any(|file| is_name(file, installed_exe))
    })
}

/// Whether the files may be half old and half new.
pub fn is_unfinished(to: &Path) -> bool {
    marker_of(to).exists() && !Journal::read(to).is_some_and(|journal| journal.done)
}

/// Whether another process is replacing the files right now. It needs no more than reading.
#[cfg(windows)]
pub fn is_in_progress(to: &Path) -> bool {
    use std::os::windows::fs::OpenOptionsExt;
    const ERROR_SHARING_VIOLATION: i32 = 32;
    OpenOptions::new()
        .read(true)
        .share_mode(SHARE_READ_DELETE)
        .open(marker_of(to))
        .is_err_and(|err| err.raw_os_error() == Some(ERROR_SHARING_VIOLATION))
}

/// Deletes what is not used any more, as far as no program holds it, and returns what is left, each
/// folder after what is in it. Nothing while an update is unfinished: it may have to go back.
pub fn remove_old(to: &Path) -> Vec<PathBuf> {
    if is_unfinished(to) {
        return Vec::new();
    }
    fs::remove_file(marker_of(to)).ok();
    let mut left = Vec::new();
    for folder in [NEW, OLD] {
        remove_or_list(&to.join(folder), &mut left);
    }
    left
}

/// Whether one of the folders is the other one or in it, however they are written. Also if that cannot
/// be told: what is asked is whether one may be deleted without touching the other.
pub fn overlaps(one: &Path, other: &Path) -> bool {
    match (real_parts(one), real_parts(other)) {
        (Some(one), Some(other)) => one.iter().zip(&other).all(|(a, b)| a == b),
        _ => true,
    }
}

/// The names in the real path, in small letters. Of what does not exist as it is written.
fn real_parts(path: &Path) -> Option<Vec<String>> {
    if !path.is_absolute() {
        return None;
    }
    let (real, rest) = path.ancestors().find_map(|existing| {
        let real = fs::canonicalize(existing).ok()?;
        Some((real, path.strip_prefix(existing).ok()?))
    })?;
    let mut parts = Vec::new();
    for part in real.components().chain(rest.components()) {
        match part {
            Component::CurDir => {}
            Component::ParentDir => return None,
            part => parts.push(part.as_os_str().to_str()?.to_lowercase()),
        }
    }
    Some(parts)
}

struct NewFile {
    source: PathBuf,
    /// Relative to the installation folder.
    target: PathBuf,
}

impl NewFile {
    fn check(&self, to: &Path) -> Result<()> {
        if is_same(&self.source, &to.join(&self.target))? {
            return Ok(());
        }
        Err(Error::new(
            ErrorKind::InvalidData,
            format!("{} is not the new one", self.target.display()),
        ))
    }
}

/// In the order in which they are moved. First what the program needs to start, close together: if the
/// computer goes off in between, it may not start. Before that the library, so that what starts can
/// `recover`.
fn files_to_copy(from: &Path, exe: &str, installed_exe: &str) -> Result<Vec<NewFile>> {
    let mut files = Vec::new();
    for file in list(from)? {
        if is_link(&from.join(&file)) {
            return Err(Error::new(
                ErrorKind::InvalidInput,
                format!("{} is a link", file.display()),
            ));
        }
        let target = if is_name(&file, exe) {
            PathBuf::from(installed_exe)
        } else if is_name(&file, installed_exe) {
            continue; // Another copy of the program; the one that runs is the new version.
        } else {
            file.clone()
        };
        if target.to_str().map_or(true, |name| name.contains('\n')) {
            return Err(Error::new(
                ErrorKind::InvalidInput,
                format!("{} cannot be written down", target.display()),
            ));
        }
        files.push(NewFile {
            source: from.join(file),
            target,
        });
    }
    if !files
        .iter()
        .any(|file| is_name(&file.target, installed_exe))
    {
        return Err(Error::new(
            ErrorKind::NotFound,
            "there is no program to copy",
        ));
    }
    files.sort_by_key(|file| rank(&file.target));
    Ok(files)
}

fn rank(file: &Path) -> u8 {
    let is_kind = |kind: &str| {
        file.components().count() == 1
            && file
                .extension()
                .is_some_and(|extension| extension.eq_ignore_ascii_case(kind))
    };
    if is_name(file, LIBRARY) {
        0
    } else if is_kind("dll") {
        1
    } else if is_kind("exe") {
        2
    } else {
        3
    }
}

/// Copies the files into `new`, and has them written to the disk.
fn stage(files: &[NewFile], new: &Path) -> Result<()> {
    for file in files {
        let copy = new.join(&file.target);
        create_parent(&copy)?;
        fs::copy(&file.source, &copy)?;
        let mut permissions = fs::metadata(&copy)?.permissions();
        if permissions.readonly() {
            permissions.set_readonly(false);
            fs::set_permissions(&copy, permissions)?;
        }
        OpenOptions::new().write(true).open(&copy)?.sync_all()?;
    }
    Ok(())
}

/// What is in `PARTIAL_FILE` from before the first file is moved until everything is in place.
#[derive(Debug, PartialEq)]
struct Journal {
    /// The name of its folder in `OLD`, where the old files are.
    id: String,
    /// The files that were not there before.
    added: Vec<PathBuf>,
    /// Nothing is left to do, in case the file could not be deleted.
    done: bool,
}

const TITLE: &str = "adadesk 1";
const ID: &str = "yedek ";
const ADDED: &str = "eklenen ";
const READY: &str = "hazir";
const DONE: &str = "tamam";

impl Journal {
    fn new(id: String, to: &Path, files: &[NewFile]) -> Self {
        Self {
            id,
            added: files
                .iter()
                .filter(|file| !is_there(&to.join(&file.target)))
                .map(|file| file.target.clone())
                .collect(),
            done: false,
        }
    }

    /// `None` also for an empty file, as earlier versions wrote it: they moved nothing, there is nothing
    /// to go back to.
    fn read(to: &Path) -> Option<Self> {
        if is_link(&to.join(FOLDER)) {
            return None;
        }
        Self::parse(&fs::read_to_string(marker_of(to)).ok()?)
    }

    fn parse(text: &str) -> Option<Self> {
        let mut lines = text.lines();
        if lines.next()? != TITLE {
            return None;
        }
        let id = lines.next()?.strip_prefix(ID)?;
        if id.is_empty() || !id.bytes().all(|byte| byte.is_ascii_digit()) {
            return None;
        }
        let mut added = Vec::new();
        loop {
            let line = lines.next()?;
            if line == READY {
                break;
            }
            let file = Path::new(line.strip_prefix(ADDED)?);
            if !file
                .components()
                .all(|part| matches!(part, Component::Normal(_)))
            {
                return None;
            }
            added.push(file.to_owned());
        }
        Some(Self {
            id: id.to_owned(),
            added,
            done: lines.next() == Some(DONE),
        })
    }

    /// It is on the disk, whole, before this returns. While the file is open no other process can
    /// `lock` it.
    fn write(&self, to: &Path) -> Result<File> {
        if is_link(&to.join(FOLDER)) {
            return Err(is_a_link(Path::new(FOLDER)));
        }
        let marker = marker_of(to);
        create_parent(&marker)?;
        let draft = marker.with_extension("yeni");
        remove_link(&draft).ok();
        let mut file = open_alone(OpenOptions::new().write(true).create_new(true), &draft)?;
        let mut text = format!("{TITLE}\n{ID}{}\n", self.id);
        for added in &self.added {
            text += &format!("{ADDED}{}\n", added.display());
        }
        text += READY;
        text += "\n";
        file.write_all(text.as_bytes())?;
        file.sync_all()?;
        fs::rename(&draft, &marker)?;
        Ok(file)
    }

    fn old(&self, to: &Path) -> PathBuf {
        to.join(OLD).join(&self.id)
    }

    fn move_in(&self, to: &Path, file: &Path, patience: Duration) -> Result<()> {
        let target = to.join(file);
        no_links_above(to, file)?;
        if is_there(&target) {
            move_file(&target, &self.old(to).join(file), patience)?;
        }
        move_file(&to.join(NEW).join(&self.id).join(file), &target, patience)
    }

    /// Everything of before back to its place, and what was not there away. It can be repeated. In the
    /// opposite order, the library last. `patience` is for all of them together.
    fn go_back(&self, to: &Path, patience: Duration) -> Result<()> {
        for folder in [NEW, OLD] {
            if is_link(&to.join(folder)) {
                return Err(is_a_link(Path::new(folder)));
            }
        }
        let started = Instant::now();
        // Aside, not deleted: the new one may have been started meanwhile.
        let aside = to.join(NEW).join(new_id(to));
        let move_aside = |file: &Path| {
            no_links_above(to, file)?;
            let target = to.join(file);
            if !is_there(&target) {
                return Ok(());
            }
            let left = patience.saturating_sub(started.elapsed());
            move_file(&target, &aside.join(file), left)
        };
        let old = self.old(to);
        let mut first = Ok(());
        if is_there(&old) {
            if is_link(&old) {
                return Err(is_a_link(&old));
            }
            let mut files = list(&old)?;
            files.sort_by_key(|file| std::cmp::Reverse(rank(file)));
            for file in files {
                let moved = move_aside(&file).and_then(|()| {
                    let left = patience.saturating_sub(started.elapsed());
                    move_file(&old.join(&file), &to.join(&file), left)
                });
                first = first.and(moved);
            }
        }
        for file in &self.added {
            first = first.and(move_aside(file));
        }
        first
    }
}

/// From here on nobody goes back. If that cannot be written, and the file not be deleted either, the next
/// start does go back, which is whole as well: the old files are only deleted after this.
fn finish(to: &Path, mut marker: File) {
    marker
        .seek(SeekFrom::End(0))
        .and_then(|_| marker.write_all(format!("{DONE}\n").as_bytes()))
        .and_then(|()| marker.sync_all())
        .ok();
    drop(marker);
    fs::remove_file(marker_of(to)).ok();
}

fn lock(to: &Path) -> Result<File> {
    if is_link(&to.join(FOLDER)) {
        return Err(is_a_link(Path::new(FOLDER)));
    }
    open_alone(OpenOptions::new().write(true), &marker_of(to))
}

#[cfg(windows)]
const SHARE_READ_DELETE: u32 = 1 | 4;

fn open_alone(options: &mut OpenOptions, file: &Path) -> Result<File> {
    #[cfg(windows)]
    {
        use std::os::windows::fs::OpenOptionsExt;
        options.share_mode(SHARE_READ_DELETE);
    }
    options.open(file)
}

fn marker_of(to: &Path) -> PathBuf {
    to.join(FOLDER).join(PARTIAL_FILE)
}

fn new_id(to: &Path) -> String {
    let mut id = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(1, |time| time.as_millis());
    while [NEW, OLD]
        .iter()
        .any(|folder| is_there(&to.join(folder).join(id.to_string())))
    {
        id += 1;
    }
    id.to_string()
}

fn is_name(file: &Path, name: &str) -> bool {
    file.to_str()
        .is_some_and(|file| file.eq_ignore_ascii_case(name))
}

fn is_there(path: &Path) -> bool {
    path.symlink_metadata().is_ok()
}

/// A symbolic link or a junction: what is done below it happens somewhere else.
fn is_link(path: &Path) -> bool {
    path.symlink_metadata()
        .is_ok_and(|metadata| metadata.file_type().is_symlink())
}

fn is_a_link(path: &Path) -> Error {
    Error::new(
        ErrorKind::InvalidInput,
        format!("{} is a link", path.display()),
    )
}

/// The link itself, not what it leads to. To Windows one to a folder is a folder.
fn remove_link(link: &Path) -> Result<()> {
    fs::remove_file(link).or_else(|_| fs::remove_dir(link))
}

/// `file` is relative to `to`.
fn no_links_above(to: &Path, file: &Path) -> Result<()> {
    match file
        .ancestors()
        .skip(1)
        .find(|folder| !folder.as_os_str().is_empty() && is_link(&to.join(folder)))
    {
        Some(folder) => Err(is_a_link(folder)),
        None => Ok(()),
    }
}

fn remove_or_list(path: &Path, left: &mut Vec<PathBuf>) {
    let Ok(metadata) = path.symlink_metadata() else {
        return;
    };
    let removed = if metadata.file_type().is_symlink() {
        remove_link(path)
    } else if metadata.is_dir() {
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

/// The files below `folder`, relative to it. A link is one of them, whatever it leads to.
fn list(folder: &Path) -> Result<Vec<PathBuf>> {
    fn add(folder: &Path, below: &Path, files: &mut Vec<PathBuf>) -> Result<()> {
        for entry in fs::read_dir(folder.join(below))? {
            let entry = entry?;
            let path = below.join(entry.file_name());
            if fs::symlink_metadata(entry.path())?.is_dir() {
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

        /// Where the new files are before they are moved.
        fn staged(&self, file: &str) -> PathBuf {
            let new = self.program().join(NEW);
            let folder = fs::read_dir(new).unwrap().next().unwrap().unwrap().path();
            folder.join(file)
        }

        /// As when the computer goes off once `count` files have been moved.
        fn interrupt(&self, count: usize) -> Journal {
            let to = self.program();
            let files = files_to_copy(&self.0.join("setup"), "Setup.exe", "Adadesk.exe").unwrap();
            let journal = Journal::new(new_id(&to), &to, &files);
            stage(&files, &to.join(NEW).join(&journal.id)).unwrap();
            drop(journal.write(&to).unwrap());
            for file in &files[..count] {
                journal.move_in(&to, &file.target, Duration::ZERO).unwrap();
            }
            journal
        }

        fn recover(&self) -> Result<bool> {
            recover_within(Duration::ZERO, &self.program(), "Adadesk.exe")
        }

        fn assert_clean(&self) {
            for left in [NEW, OLD, "guncelleme/yarim.txt", "guncelleme/yarim.yeni"] {
                assert!(!is_there(&self.program().join(left)), "{left}");
            }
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
        folders.assert_clean();
        // And into an empty folder.
        fs::remove_dir_all(folders.program()).unwrap();
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files().len(), ALL_NEW.len() - 1);
    }

    #[test]
    fn test_one_fails_all_go_back() {
        for missing in ["Adadesk.exe", "lib.dll", "data/app.so", "data/added.txt"] {
            let folders = Folders::new("back");
            let result = folders.replace(|| fs::remove_file(folders.staged(missing)).unwrap());
            assert!(result.is_err());
            assert_eq!(folders.files(), texts(ALL_OLD), "{missing}");
            folders.assert_clean();
        }
        // Everything was moved, but one is not what it should be.
        let folders = Folders::new("wrong");
        let result =
            folders.replace(|| fs::write(folders.staged("lib.dll"), "new lib, l0nger").unwrap());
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
        for from in [
            program.clone(),
            program.join("data"),
            folders.0.clone(),
            PathBuf::from("setup"),
        ] {
            assert!(replace_all(&from, "Adadesk.exe", &program, "Adadesk.exe", || {}).is_err());
        }
        assert_eq!(folders.files(), texts(ALL_OLD));
    }

    #[test]
    fn test_order() {
        let folders = Folders::new("order");
        folders.write("setup/a.txt", "");
        folders.write("setup/librustdesk.dll", "");
        let files = files_to_copy(&folders.0.join("setup"), "setup.exe", "Adadesk.exe").unwrap();
        let first: Vec<_> = files[..3].iter().map(|file| file.target.clone()).collect();
        assert_eq!(
            first,
            ["librustdesk.dll", "lib.dll", "Adadesk.exe"].map(PathBuf::from)
        );
    }

    /// The one that runs is copied, and the backup holds the old one.
    #[test]
    fn test_two_programs_in_the_setup() {
        let folders = Folders::new("two");
        folders.write("setup/ADADESK.exe", "some copy");
        let missing = || fs::remove_file(folders.staged("data/app.so")).unwrap();
        assert!(folders.replace(missing).is_err());
        assert_eq!(folders.files(), texts(ALL_OLD));
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files(), texts(ALL_NEW));
    }

    #[test]
    fn test_recovers_when_it_starts() {
        for count in 0..=4 {
            let folders = Folders::new("recover");
            folders.interrupt(count);
            assert!(is_unfinished(&folders.program()));
            // Nothing is deleted that is still needed.
            assert!(remove_old(&folders.program()).is_empty());
            assert!(folders.recover().unwrap());
            assert_eq!(folders.files(), texts(ALL_OLD), "{count}");
            folders.assert_clean();
            assert!(!folders.recover().unwrap());
        }
    }

    /// Between the two moves of a file, and then again while going back.
    #[test]
    fn test_recovers_a_missing_file() {
        let folders = Folders::new("missing");
        let journal = folders.interrupt(2);
        fs::remove_file(folders.program().join("lib.dll")).unwrap();
        fs::remove_file(folders.program().join("Adadesk.exe")).unwrap();
        fs::rename(
            journal.old(&folders.program()).join("lib.dll"),
            folders.program().join("lib.dll"),
        )
        .unwrap();
        assert!(folders.recover().unwrap());
        assert_eq!(folders.files(), texts(ALL_OLD));
    }

    /// Running the setup again repairs it, also when the program itself is missing.
    #[test]
    fn test_setup_after_an_interruption() {
        for count in 0..=4 {
            for lose_exe in [false, true] {
                let folders = Folders::new("again");
                folders.interrupt(count);
                if lose_exe {
                    fs::remove_file(folders.program().join("Adadesk.exe")).unwrap();
                }
                folders.replace(|| {}).unwrap();
                assert_eq!(folders.files(), texts(ALL_NEW), "{count} {lose_exe}");
                folders.assert_clean();
            }
            // If that fails as well, all are old, also the one that was added.
            let folders = Folders::new("again-fails");
            folders.interrupt(count);
            let result = folders.replace(|| {
                let new = folders.program().join(NEW);
                for entry in fs::read_dir(new).unwrap().flatten() {
                    fs::remove_file(entry.path().join("data/app.so")).ok();
                }
            });
            assert!(result.is_err());
            assert_eq!(folders.files(), texts(ALL_OLD), "{count}");
        }
    }

    /// The backup of another time is never put back.
    #[test]
    fn test_old_leftover() {
        let folders = Folders::new("leftover");
        folders.write("program/eski.gecici/1/lib.dll", "much older lib");
        folders.write(
            "program/eski.gecici/9999999999999/lib.dll",
            "much older lib",
        );
        folders.interrupt(0);
        assert!(folders.recover().unwrap());
        assert_eq!(folders.files(), texts(ALL_OLD));
        // No backup at all: what is there stays.
        let folders = Folders::new("no-backup");
        let journal = folders.interrupt(4);
        fs::remove_dir_all(journal.old(&folders.program())).unwrap();
        assert!(folders.recover().unwrap());
        let files = folders.files();
        assert!(files.contains(&("lib.dll".into(), "new lib, longer".into())));
        assert!(!files.iter().any(|(file, _)| file == "data/added.txt"));
    }

    /// An empty file, as earlier versions wrote it, or one of somebody else.
    #[test]
    fn test_unknown_marker() {
        for text in ["", "\0\0\0", "adadesk 1\nyedek 5\neklenen a\n"] {
            let folders = Folders::new("unknown");
            folders.write("program/eski.gecici/5/lib.dll", "much older lib");
            folders.write("program/guncelleme/yarim.txt", text);
            assert!(!folders.recover().unwrap());
            assert!(is_unfinished(&folders.program()));
            folders.replace(|| {}).unwrap();
            assert_eq!(folders.files(), texts(ALL_NEW));
            folders.assert_clean();
        }
    }

    #[test]
    fn test_journal() {
        let parse = |rest: &str| Journal::parse(&format!("adadesk 1\n{rest}"));
        let journal = parse("yedek 5\neklenen data/a b.txt\nhazir\n").unwrap();
        assert_eq!(journal.added, [PathBuf::from("data/a b.txt")]);
        assert!(!journal.done);
        assert!(parse("yedek 5\nhazir\ntamam\n").unwrap().done);
        assert!(!parse("yedek 5\nhazir\ntam").unwrap().done);
        for bad in [
            "yedek ..\nhazir\n",
            "yedek \nhazir\n",
            "yedek 5\neklenen ../a\nhazir\n",
            "yedek 5\neklenen /a\nhazir\n",
            "yedek 5\nhaz",
        ] {
            assert_eq!(parse(bad), None, "{bad}");
        }
    }

    /// The marker could not be deleted: the new version stays.
    #[test]
    fn test_finished_marker() {
        let folders = Folders::new("finished");
        let journal = folders.interrupt(4);
        let mut text = fs::read_to_string(marker_of(&folders.program())).unwrap();
        text += "tamam\n";
        folders.write("program/guncelleme/yarim.txt", &text);
        assert!(!is_unfinished(&folders.program()));
        assert!(!folders.recover().unwrap());
        assert!(is_there(&journal.old(&folders.program())));
        assert!(remove_old(&folders.program()).is_empty());
        folders.assert_clean();
        assert_eq!(folders.files(), texts(ALL_NEW));
    }

    /// Going back from the first installation would leave nothing; the setup goes on instead.
    #[test]
    fn test_first_installation_interrupted() {
        let folders = Folders::new("first");
        fs::remove_dir_all(folders.program()).unwrap();
        fs::create_dir(folders.program()).unwrap();
        folders.interrupt(3);
        assert!(!folders.recover().unwrap());
        assert!(folders.program().join("Adadesk.exe").exists());
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files().len(), ALL_NEW.len() - 1);
        folders.assert_clean();
    }

    #[test]
    fn test_same_folder() {
        let folders = Folders::new("same");
        let program = folders.program();
        let text = program.to_str().unwrap();
        assert!(overlaps(&program, &program));
        assert!(overlaps(&program, Path::new(&format!("{text}/"))));
        assert!(overlaps(&program, &program.join("data")));
        assert!(overlaps(&program.join("data"), &program));
        assert!(!overlaps(&program, &folders.0.join("setup")));
        assert!(!overlaps(&program, &folders.0.join("program 2")));
        // Not there yet.
        let new = folders.0.join("New");
        assert!(overlaps(&new, &folders.0.join("nEW")));
        assert!(overlaps(&new, &folders.0.join("NEW/below")));
        assert!(!overlaps(&new, &program));
        // Cannot be told.
        assert!(overlaps(Path::new("program"), &new));
        assert!(overlaps(Path::new(""), &new));
        assert!(overlaps(&folders.0.join("other/../New"), &new));
        #[cfg(windows)]
        {
            assert!(overlaps(&program, Path::new(&text.to_uppercase())));
            assert!(overlaps(&program, Path::new(&text.replace('\\', "/"))));
        }
    }

    #[cfg(unix)]
    fn link(to: &Path, link: &Path) {
        std::os::unix::fs::symlink(to, link).unwrap();
    }

    /// A junction: no rights are needed for it.
    #[cfg(windows)]
    fn link(to: &Path, link: &Path) {
        let output = std::process::Command::new("cmd")
            .args(["/c", "mklink", "/J"])
            .args([link, to].map(|path| path.to_str().unwrap().replace('/', "\\")))
            .output()
            .unwrap();
        assert!(output.status.success());
    }

    #[test]
    fn test_links() {
        let folders = Folders::new("links");
        let program = folders.program();
        folders.write("outside/keep.txt", "keep");
        let outside = folders.0.join("outside");
        let assert_outside = || {
            let files = list(&outside).unwrap();
            assert_eq!(files, [PathBuf::from("keep.txt")]);
        };
        // Our own folders are made anew.
        link(&outside, &program.join(NEW));
        link(&outside, &program.join(OLD));
        folders.replace(|| {}).unwrap();
        assert_eq!(folders.files(), texts(ALL_NEW));
        folders.assert_clean();
        assert_outside();
        // In what is deleted only the link goes.
        fs::create_dir_all(program.join("eski.gecici/1")).unwrap();
        link(&outside, &program.join("eski.gecici/1/data"));
        assert!(remove_old(&program).is_empty());
        folders.assert_clean();
        assert_outside();
        // A folder that leads elsewhere is not written to.
        for folder in ["data", "guncelleme"] {
            let folders = Folders::new("link-in");
            let program = folders.program();
            fs::remove_dir_all(program.join(folder)).unwrap();
            link(&outside, &program.join(folder));
            assert!(folders.replace(|| {}).is_err());
            assert_eq!(fs::read(program.join("lib.dll")).unwrap(), b"old lib");
            assert_outside();
        }
        // Nor is one copied, and a circle has an end.
        let folders = Folders::new("link-from");
        link(
            &folders.0.join("setup"),
            &folders.0.join("setup/data/circle"),
        );
        assert!(folders.replace(|| {}).is_err());
        assert_eq!(folders.files(), texts(ALL_OLD));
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
        // What was put aside last time and is still in use does not stop the next update.
        folders.write("program/yeni.gecici/1/lib.dll", "a new lib that runs");
        let aside = fs::OpenOptions::new()
            .read(true)
            .share_mode(FILE_SHARE_READ)
            .open(folders.program().join("yeni.gecici/1/lib.dll"))
            .unwrap();
        folders.replace(|| {}).unwrap();
        assert_eq!(remove_old(&folders.program()).len(), 3);
        drop(aside);
        assert!(remove_old(&folders.program()).is_empty());
        assert_eq!(folders.files(), texts(ALL_NEW));
        // Nor is anything put back while another process is at it.
        let folders = Folders::new("busy");
        folders.interrupt(2);
        let marker = lock(&folders.program()).unwrap();
        assert!(is_in_progress(&folders.program()));
        assert!(folders.recover().is_err());
        drop(marker);
        assert!(!is_in_progress(&folders.program()));
        assert!(folders.recover().unwrap());
    }
}
