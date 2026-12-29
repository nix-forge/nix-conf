//! Old variants in a Cargo build directory that is still in use.
//!
//! Cargo keeps a copy of a crate for every combination of features, profile
//! and dependencies it was ever built with, and removes none. It rebuilds
//! whatever is missing. The filesystem records no reads, so age is the time a
//! variant was last compiled.
use std::{
    collections::HashMap,
    fs::{self, File, TryLockError},
    io,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};
/// Held by Cargo while it builds. Older versions have only the second.
const LOCKS: [&str; 2] = [".cargo-build-lock", ".cargo-lock"];
fn directories(top: &Path) -> io::Result<Vec<PathBuf>> {
    let mut found = Vec::new();
    for entry in fs::read_dir(top)? {
        let entry = entry?;
        if entry.file_type()?.is_dir() {
            found.push(entry.path());
        }
    }
    Ok(found)
}
/// `PROFILE` and `TARGET/PROFILE` directories.
pub fn profiles(build: &Path) -> io::Result<Vec<PathBuf>> {
    let profile = |v: &PathBuf| v.join(".fingerprint").is_dir() && v.join("deps").is_dir();
    let mut found = Vec::new();
    for directory in directories(build)? {
        if profile(&directory) {
            found.push(directory);
        } else {
            found.extend(directories(&directory)?.into_iter().filter(profile));
        }
    }
    Ok(found)
}
/// Keeps Cargo out until dropped. `None` while Cargo builds, or when there is
/// no lock to take.
pub fn lock(profile: &Path) -> io::Result<Option<Vec<File>>> {
    let mut held = Vec::new();
    for name in LOCKS {
        let file = match File::open(profile.join(name)) {
            Ok(file) => file,
            Err(e) if e.kind() == io::ErrorKind::NotFound => continue,
            Err(e) => return Err(e),
        };
        match file.try_lock() {
            Ok(()) => held.push(file),
            Err(TryLockError::WouldBlock) => return Ok(None),
            Err(TryLockError::Error(e)) => return Err(e),
        }
    }
    Ok((!held.is_empty()).then_some(held))
}
/// Splits `NAME-HASH.EXTENSION` into what its variants share.
fn variant(file: &str) -> Option<(String, String)> {
    let (stem, extension) = file.split_once('.').unwrap_or((file, ""));
    let (name, hash) = stem.rsplit_once('-')?;
    (hash.len() == 16 && hash.bytes().all(|v| v.is_ascii_hexdigit()))
        .then(|| (name.to_owned(), extension.to_owned()))
}
/// Incremental state last written before the limit, and outputs from before it
/// that a newer variant of the same crate has replaced.
pub fn stale(profile: &Path, limit: i64) -> io::Result<Vec<PathBuf>> {
    let mut found = Vec::new();
    let incremental = profile.join("incremental");
    if incremental.is_dir() {
        for directory in directories(&incremental)? {
            if fs::symlink_metadata(&directory)?.mtime() < limit {
                found.push(directory);
            }
        }
    }
    for part in ["deps", "examples"] {
        let part = profile.join(part);
        if !part.is_dir() {
            continue;
        }
        let mut variants: HashMap<_, Vec<(i64, PathBuf)>> = HashMap::new();
        for entry in fs::read_dir(&part)? {
            let entry = entry?;
            let metadata = entry.metadata()?;
            if metadata.is_file()
                && let Some(key) = entry.file_name().to_str().and_then(variant)
            {
                variants
                    .entry(key)
                    .or_default()
                    .push((metadata.mtime(), entry.path()));
            }
        }
        for mut files in variants.into_values() {
            files.sort();
            files.pop();
            found.extend(
                files
                    .into_iter()
                    .filter(|(time, _)| *time < limit)
                    .map(|v| v.1),
            );
        }
    }
    Ok(found)
}
/// Bytes the file or directory occupies.
pub fn size(path: &Path) -> io::Result<u64> {
    let metadata = fs::symlink_metadata(path)?;
    let mut bytes = metadata.blocks() * 512;
    if metadata.is_dir() {
        for entry in fs::read_dir(path)? {
            bytes += size(&entry?.path())?;
        }
    }
    Ok(bytes)
}
