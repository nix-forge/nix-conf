//! Whether a program, container or service still depends on a folder.
use crate::Result;
use std::{
    collections::HashSet,
    fs,
    path::{Path, PathBuf},
};
struct Mount {
    device: String,
    root: PathBuf,
    point: PathBuf,
}
pub struct InUse {
    open: HashSet<PathBuf>,
    own: Vec<Mount>,
    /// Mounts of every readable process, which name a bind source by its place
    /// in the filesystem however the sandbox calls it.
    others: Vec<Mount>,
    units: Vec<String>,
}
fn mounts(text: &str, escape: &regex::Regex) -> Vec<Mount> {
    let plain = |field: &str| {
        PathBuf::from(
            escape
                .replace_all(field, |c: &regex::Captures<'_>| {
                    u8::from_str_radix(&c[1], 8)
                        .map(char::from)
                        .unwrap_or('?')
                        .to_string()
                })
                .as_ref(),
        )
    };
    text.lines()
        .filter_map(|line| {
            let mut fields = line.split(' ').skip(2);
            Some(Mount {
                device: fields.next()?.to_owned(),
                root: plain(fields.next()?),
                point: plain(fields.next()?),
            })
        })
        .collect()
}
impl InUse {
    pub fn collect(unit_directories: &[String]) -> Result<Self> {
        let escape = regex::Regex::new(r"\\([0-7]{3})")?;
        let mut found = Self {
            open: HashSet::new(),
            own: mounts(&fs::read_to_string("/proc/self/mountinfo")?, &escape),
            others: Vec::new(),
            units: Vec::new(),
        };
        let mut namespaces = HashSet::new();
        for process in fs::read_dir("/proc")? {
            let process = process?;
            if !process
                .file_name()
                .to_string_lossy()
                .bytes()
                .all(|b| b.is_ascii_digit())
            {
                continue;
            }
            // Processes end while this reads, and those of other accounts
            // cannot be read. Neither says anything about the folder.
            let path = process.path();
            for name in ["cwd", "root", "exe"] {
                found.open.extend(fs::read_link(path.join(name)).ok());
            }
            if let Ok(files) = fs::read_dir(path.join("fd")) {
                found
                    .open
                    .extend(files.flatten().filter_map(|f| fs::read_link(f.path()).ok()));
            }
            if let Ok(maps) = fs::read_to_string(path.join("maps")) {
                found.open.extend(
                    maps.lines()
                        .filter_map(|l| l.find('/').map(|at| PathBuf::from(&l[at..]))),
                );
            }
            if let Ok(namespace) = fs::read_link(path.join("ns/mnt"))
                && namespaces.insert(namespace)
                && let Ok(text) = fs::read_to_string(path.join("mountinfo"))
            {
                found.others.extend(mounts(&text, &escape));
            }
        }
        let mut pending: Vec<PathBuf> = unit_directories.iter().map(PathBuf::from).collect();
        while let Some(directory) = pending.pop() {
            let Ok(entries) = fs::read_dir(directory) else {
                continue;
            };
            for entry in entries.flatten() {
                match entry.file_type() {
                    Ok(kind) if kind.is_dir() => pending.push(entry.path()),
                    // Units are links into the store or a project.
                    Ok(_) => found.units.extend(fs::read_to_string(entry.path()).ok()),
                    Err(_) => {}
                }
            }
        }
        Ok(found)
    }
    pub fn reason(&self, folder: &Path) -> Option<&'static str> {
        if self.open.iter().any(|v| v.starts_with(folder)) {
            return Some("a running program uses it");
        }
        if self.own.iter().any(|v| v.point.starts_with(folder)) {
            return Some("something is mounted inside it");
        }
        // Among equally deep mounts the last one covers the others, and it is
        // the one that max_by_key returns.
        let place = self
            .own
            .iter()
            .filter(|v| folder.starts_with(&v.point))
            .max_by_key(|v| v.point.components().count())
            .and_then(|v| Some((&v.device, v.root.join(folder.strip_prefix(&v.point).ok()?))));
        if let Some((device, place)) = place
            && self
                .others
                .iter()
                .any(|v| v.device == *device && v.root.starts_with(&place))
        {
            return Some("a sandbox or container uses it");
        }
        let text = folder.to_string_lossy();
        if self.units.iter().any(|v| v.contains(text.as_ref())) {
            return Some("a service refers to it");
        }
        None
    }
}
