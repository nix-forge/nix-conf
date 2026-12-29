//! One walk over a task folder: its age, its rebuildable directories, and the
//! repositories elsewhere that it depends on or that depend on it.
use crate::now;
use std::{
    collections::HashSet,
    ffi::{OsStr, OsString},
    fs::{self, Metadata},
    io::Read,
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
    time::UNIX_EPOCH,
};
const TAG: &[u8] = b"Signature: 8a477f597d28d172789f06886806bc55";
pub struct Cache {
    pub path: PathBuf,
    pub bytes: u64,
    /// A checkout that no package manager made, so the directory is more than a
    /// cache and stays with the folder.
    pub holds_checkout: bool,
}
pub struct Scan {
    /// Newest creation or modification time of any file.
    pub newest: f64,
    /// Allocated size. Shared extents count once per file, so this is a ceiling.
    pub bytes: u64,
    pub caches: Vec<Cache>,
    /// Checkouts whose repository is outside the folder.
    pub linked: Vec<PathBuf>,
    /// Object directories that repositories here borrow from.
    pub alternates: Vec<PathBuf>,
    /// Why the folder cannot be handled as a whole.
    pub blocker: Option<&'static str>,
}
/// Unpacked and copied files keep old modification times, so creation counts
/// too. A modification time in the future says nothing about use.
fn touched(m: &Metadata, clock: f64) -> f64 {
    let created = m
        .created()
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map_or(0., |d| d.as_secs_f64());
    let modified = m.mtime() as f64;
    if modified > clock + 86400. {
        created
    } else {
        created.max(modified)
    }
}
fn tagged(directory: &Path) -> bool {
    let mut start = [0; TAG.len()];
    fs::File::open(directory.join("CACHEDIR.TAG"))
        .and_then(|mut f| f.read_exact(&mut start))
        .is_ok_and(|()| start == *TAG)
}
/// What `python -m venv` and uv put in an environment. A project directory that
/// doubles as one holds more, and is not rebuildable.
const ENVIRONMENT: [&str; 10] = [
    "bin",
    "include",
    "lib",
    "lib64",
    "share",
    "etc",
    "pyvenv.cfg",
    ".gitignore",
    ".lock",
    "CACHEDIR.TAG",
];
/// The store of a separate Nix root, as `nix --store DIRECTORY` makes it.
fn private_store(directory: &Path) -> bool {
    directory.ends_with("nix/store")
        && directory
            .parent()
            .is_some_and(|v| v.join("var/nix/db/db.sqlite").is_file())
}
/// Directories a build tool or package manager recreates on demand.
fn rebuildable(directory: &Path, names: &HashSet<OsString>, beside_manifest: bool) -> bool {
    let has = |name: &str| names.contains(OsStr::new(name));
    let called = |name: &str| directory.file_name().is_some_and(|v| v == name);
    // uv also tags an environment that it made in a project directory.
    if has("pyvenv.cfg") {
        return names.iter().all(|v| ENVIRONMENT.iter().any(|e| v == e));
    }
    // Cargo's `.rustc_info.json` does not count: Cargo also writes it into an
    // output directory that already held other files.
    has("CACHEDIR.TAG") && tagged(directory)
        || has(".fingerprint") && has("deps")
        || called("__pycache__")
        || called(".pnpm-store")
        || has(".links") && private_store(directory)
        || called("node_modules") && beside_manifest
}
/// The path that a one-line Git file names, if it still exists.
pub fn named(file: &Path, prefix: &str) -> Option<PathBuf> {
    let text = fs::read_to_string(file).ok()?;
    let target = text
        .strip_prefix(prefix)?
        .trim_end_matches('\n')
        .trim_start();
    fs::canonicalize(file.parent()?.join(target)).ok()
}
/// Stops as soon as a file newer than the given time is seen.
pub fn scan(top: &Path, stop_above: Option<f64>) -> std::io::Result<Scan> {
    let clock = now();
    let uid = rustix::process::getuid().as_raw();
    let origin = fs::symlink_metadata(top)?;
    let mut found = Scan {
        // An empty folder is as old as itself. Its modification time also
        // changes when a cleanup removes something from it.
        newest: origin
            .created()
            .ok()
            .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
            .map_or(clock, |d| d.as_secs_f64()),
        bytes: 0,
        caches: Vec::new(),
        linked: Vec::new(),
        alternates: Vec::new(),
        blocker: None,
    };
    let resolved = fs::canonicalize(top)?;
    // A running build replaces files and directories while this reads.
    let vanished = |e: &std::io::Error| e.kind() == std::io::ErrorKind::NotFound;
    let mut pending = vec![(top.to_owned(), None::<usize>, false, false)];
    while let Some((directory, mut cache, beside_manifest, inside_git)) = pending.pop() {
        let read = fs::symlink_metadata(&directory).and_then(|own| {
            if own.uid() != uid {
                return Ok((Vec::new(), Some("holds files of another account")));
            }
            if own.dev() != origin.dev() || own.ino() == 256 {
                return Ok((Vec::new(), Some("holds another subvolume or filesystem")));
            }
            let entries = fs::read_dir(&directory)?.collect::<std::io::Result<Vec<_>>>()?;
            Ok((entries, None))
        });
        let entries = match read {
            Ok((entries, None)) => entries,
            Ok((_, blocker)) => {
                found.blocker = blocker;
                continue;
            }
            Err(e) if vanished(&e) => {
                found.newest = clock;
                continue;
            }
            Err(_) => {
                found.blocker = Some("holds a directory that cannot be read");
                continue;
            }
        };
        let names: HashSet<OsString> = entries.iter().map(|e| e.file_name()).collect();
        let has = |name: &str| names.contains(OsStr::new(name));
        // A branch may be named like a cache, and its references are not one.
        let git = inside_git
            || directory.file_name().is_some_and(|v| v == ".git")
            || ["HEAD", "objects", "refs"].iter().all(|v| has(v));
        if cache.is_none()
            && !git
            && directory != top
            && rebuildable(&directory, &names, beside_manifest)
        {
            cache = Some(found.caches.len());
            found.caches.push(Cache {
                path: directory.clone(),
                bytes: 0,
                holds_checkout: false,
            });
        }
        if has(".git") {
            // Cargo and uv mark the dependency checkouts they made, and a Nix
            // store holds read-only copies of sources that are elsewhere.
            if let Some(index) = cache
                && !found.caches[index].path.ends_with("nix/store")
                && !has(".cargo-ok")
                && !has(".ok")
            {
                found.caches[index].holds_checkout = true;
            }
            if named(&directory.join(".git"), "gitdir:").is_some_and(|v| !v.starts_with(&resolved))
            {
                found.linked.push(directory.clone());
            }
        }
        if has("commondir")
            && named(&directory.join("gitdir"), "").is_some_and(|v| !v.starts_with(&resolved))
        {
            found.blocker = Some("a checkout elsewhere belongs to a repository in it");
        }
        if has("alternates") && directory.ends_with("objects/info") {
            let objects = directory.parent().unwrap_or(&directory);
            for line in fs::read_to_string(directory.join("alternates"))?.lines() {
                // One that does not resolve lends nothing.
                found
                    .alternates
                    .extend(fs::canonicalize(objects.join(line)).ok());
            }
        }
        let manifest = has("package.json");
        for entry in entries {
            let path = entry.path();
            let m = match fs::symlink_metadata(&path) {
                Ok(m) => m,
                Err(e) if vanished(&e) => {
                    found.newest = clock;
                    continue;
                }
                Err(e) => return Err(e),
            };
            if m.is_dir() {
                pending.push((path, cache, manifest, git));
                continue;
            }
            found.newest = found.newest.max(touched(&m, clock));
            if stop_above.is_some_and(|v| found.newest > v) {
                return Ok(found);
            }
            let bytes = m.blocks() * 512;
            found.bytes += bytes;
            if let Some(index) = cache {
                found.caches[index].bytes += bytes;
            }
        }
    }
    Ok(found)
}
