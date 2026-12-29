//! Clean up task folders: remove rebuildable files once a task is idle, then
//! retire the folder: archive all that is left of it, hold it, then delete it.
//! Runs as the folders' owner.
use desktop_storage_runtime::{
    tasks::{
        cargo,
        in_use::InUse,
        scan::{Scan, named, scan},
    },
    *,
};
use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    fs,
    os::unix::fs::{MetadataExt, PermissionsExt},
    path::{Path, PathBuf},
};
const KEEP_MARKER: &str = ".keep-task";
/// Written for a deployment or rollback point; see the root expiry tool.
const KEEP_ROOTS_MARKER: &str = ".keep-gc-roots";
const HOLD: &str = ".retired";
const REMOVING: &str = ".removing";
/// Prefix of an archive that is still being written.
const PARTIAL: &str = ".partial-";
const ARCHIVE: &str = "folder.tar.zst";
const DAY: f64 = 86400.;
#[derive(Clone, Copy, PartialEq)]
enum Action {
    /// Remove rebuildable files, later the whole folder.
    Retire,
    /// Remove rebuildable files only.
    Sweep,
    /// Every folder is a cache.
    Cache,
}
struct Root {
    path: PathBuf,
    depth: u64,
    action: Action,
    exclude: Vec<String>,
}
struct Policy {
    roots: Vec<Root>,
    state: PathBuf,
    archive: PathBuf,
    borrowers: Vec<PathBuf>,
    unit_directories: Vec<String>,
    sweep: f64,
    retire: f64,
    hold: f64,
    notice: f64,
    archive_bytes: u64,
}
struct Item<'a> {
    root: &'a Root,
    path: PathBuf,
}
fn policy(p: &Value) -> Result<Policy> {
    let path = |v: &Value| -> Result<PathBuf> {
        let path = PathBuf::from(s(v));
        if !path.is_absolute() || path.components().count() < 3 {
            return fail("Task policy paths must be absolute and below a top-level directory");
        }
        Ok(path)
    };
    let seconds = |name: &str| -> Result<f64> {
        match n(&p[name]) {
            0 => fail("Task policy limits must be positive"),
            v => Ok(v as f64),
        }
    };
    let roots = p["roots"]
        .as_array()
        .ok_or("Task policy has no roots")?
        .iter()
        .map(|v| {
            let path = path(&v["path"])?;
            Ok(Root {
                // Processes and mounts are known by their resolved paths.
                path: fs::canonicalize(&path).unwrap_or(path),
                depth: n(&v["depth"]).max(1),
                action: match s(&v["action"]) {
                    "retire" => Action::Retire,
                    "sweep" => Action::Sweep,
                    "cache" => Action::Cache,
                    _ => return fail("Unknown task root action"),
                },
                exclude: list(&v["exclude"]),
            })
        })
        .collect::<Result<Vec<_>>>()?;
    let (sweep, retire) = (seconds("sweepSeconds")?, seconds("retireSeconds")?);
    if sweep < DAY || retire < sweep {
        return fail("Task policy ages must be at least a day and in order");
    }
    Ok(Policy {
        roots,
        state: path(&p["stateDirectory"])?,
        archive: path(&p["archiveDirectory"])?,
        borrowers: list(&p["borrowers"]).iter().map(PathBuf::from).collect(),
        unit_directories: list(&p["unitDirectories"]),
        sweep,
        retire,
        hold: seconds("holdSeconds")?,
        notice: seconds("noticeSeconds")?,
        archive_bytes: n(&p["archiveBytes"]),
    })
}
impl Root {
    fn identity(&self) -> String {
        let action = match self.action {
            Action::Retire => "retire",
            Action::Sweep => "sweep",
            Action::Cache => "cache",
        };
        format!("{action} {}", self.path.display())
    }
}
/// The folders of every location, and the directories that could not be listed.
fn items(policy: &Policy) -> (Vec<Item<'_>>, Vec<(PathBuf, String)>) {
    let mut found = Vec::new();
    let mut unread = Vec::new();
    for root in &policy.roots {
        let mut level = vec![root.path.clone()];
        for depth in 1..=root.depth {
            let mut next = Vec::new();
            for directory in level {
                let entries = match fs::read_dir(&directory) {
                    Ok(entries) => entries,
                    // Created on first use, or removed since the last level.
                    Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
                    Err(e) => {
                        unread.push((directory, e.to_string()));
                        continue;
                    }
                };
                for entry in entries.flatten() {
                    let name = entry.file_name();
                    if entry.file_type().is_ok_and(|v| v.is_dir())
                        && !name.as_encoded_bytes().starts_with(b".")
                        && !(depth == 1 && root.exclude.iter().any(|v| name == v.as_str()))
                        // A root inside this one follows its own rules.
                        && !policy.roots.iter().any(|v| v.path.starts_with(entry.path()))
                    {
                        next.push(entry.path());
                    }
                }
            }
            level = next;
        }
        level.sort();
        found.extend(level.into_iter().map(|path| Item { root, path }));
    }
    (found, unread)
}
fn exists(path: &Path) -> bool {
    // Only a definite absence counts, so an unreadable marker still keeps.
    !matches!(fs::symlink_metadata(path), Err(e) if e.kind() == std::io::ErrorKind::NotFound)
}
/// A marker in the folder or between it and its root.
fn marked(item: &Item<'_>) -> bool {
    item.path
        .ancestors()
        .take_while(|v| v.starts_with(&item.root.path) && *v != item.root.path)
        .any(|v| exists(&v.join(KEEP_MARKER)) || exists(&v.join(KEEP_ROOTS_MARKER)))
}
fn writable(directory: &Path) -> Result<()> {
    let m = fs::symlink_metadata(directory)?;
    if m.mode() & 0o700 != 0o700 {
        fs::set_permissions(
            directory,
            fs::Permissions::from_mode(m.mode() & 0o777 | 0o700),
        )?;
    }
    for entry in fs::read_dir(directory)? {
        let entry = entry?;
        if entry.file_type()?.is_dir() {
            writable(&entry.path())?;
        }
    }
    Ok(())
}
/// Moving a directory rewrites its parent entry, which needs write access.
fn allow_move(directory: &Path) -> Result<()> {
    let mode = fs::symlink_metadata(directory)?.mode();
    fs::set_permissions(directory, fs::Permissions::from_mode(mode & 0o777 | 0o700))?;
    Ok(())
}
/// Moved aside first, so an interrupted deletion never leaves half a cache.
fn remove(root: &Root, path: &Path) -> Result<()> {
    let area = root.path.join(REMOVING);
    fs::create_dir_all(&area)?;
    let aside = tempfile::Builder::new().tempdir_in(&area)?.keep();
    allow_move(path)?;
    fs::rename(path, aside.join("contents"))?;
    writable(&aside)?;
    fs::remove_dir_all(aside)?;
    Ok(())
}
fn finish_removals(root: &Root) -> Result<()> {
    let area = root.path.join(REMOVING);
    if fs::symlink_metadata(&area).is_ok_and(|m| m.is_dir()) {
        writable(&area)?;
        fs::remove_dir_all(area)?;
    }
    Ok(())
}
/// The held folder's name and the time it was retired.
fn held(path: &Path) -> Option<(String, f64)> {
    let (name, time) = path.file_name()?.to_str()?.rsplit_once('@')?;
    Some((name.to_owned(), time.parse::<u64>().ok()? as f64))
}
fn holds(root: &Root) -> Result<Vec<(PathBuf, String, f64)>> {
    let entries = match fs::read_dir(root.path.join(HOLD)) {
        Ok(entries) => entries,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e.into()),
    };
    let mut found = Vec::new();
    for entry in entries {
        let path = entry?.path();
        if let Some((name, time)) = held(&path) {
            found.push((path, name, time));
        }
    }
    found.sort_by(|a, b| a.0.cmp(&b.0));
    Ok(found)
}
/// What repositories and checkouts outside the scanned folders use elsewhere.
fn borrowed(policy: &Policy) -> Vec<PathBuf> {
    let mut found = Vec::new();
    let mut pending: Vec<(PathBuf, u8)> = policy.borrowers.iter().map(|v| (v.clone(), 0)).collect();
    while let Some((directory, depth)) = pending.pop() {
        // The folders of a location are scanned with it.
        if policy.roots.iter().any(|v| v.path == directory) {
            continue;
        }
        found.extend(named(&directory.join(".git"), "gitdir:"));
        for objects in [directory.join(".git/objects"), directory.join("objects")] {
            if let Ok(text) = fs::read_to_string(objects.join("info/alternates")) {
                found.extend(
                    text.lines()
                        .filter_map(|v| fs::canonicalize(objects.join(v)).ok()),
                );
            }
        }
        if depth < 3
            && let Ok(entries) = fs::read_dir(&directory)
        {
            pending.extend(
                entries
                    .flatten()
                    .filter(|e| e.file_type().is_ok_and(|t| t.is_dir()))
                    .map(|e| (e.path(), depth + 1)),
            );
        }
    }
    found
}
/// Free bytes per filesystem, after pending deletions reach the disk.
fn free(policy: &Policy) -> Result<BTreeMap<u64, u64>> {
    let mut found = BTreeMap::new();
    for root in policy.roots.iter().filter(|v| v.path.exists()) {
        let directory = fs::File::open(&root.path)?;
        rustix::fs::syncfs(&directory)?;
        let v = rustix::fs::fstatvfs(&directory)?;
        // Subvolumes of one filesystem share its free space but not its device.
        found.insert(v.f_blocks, v.f_bavail * v.f_frsize);
    }
    Ok(found)
}
fn short(item: &Path) -> String {
    item.file_name()
        .map_or_else(String::new, |v| v.to_string_lossy().into_owned())
}
#[derive(Default)]
struct Outcome {
    swept: Vec<Value>,
    retired: Vec<Value>,
    deleted: Vec<Value>,
    upcoming: Vec<Value>,
    attention: Vec<Value>,
}
struct Run<'a> {
    policy: &'a Policy,
    announced: Value,
    /// Newest activity seen per folder. Removing a cache removes the trace that
    /// a recent build left, and a folder that was moved in keeps its old times.
    activity: Value,
    /// Repositories in use from elsewhere, with the folder that uses them.
    alternates: Vec<(PathBuf, PathBuf)>,
    /// Something could not be read, so a borrower may have been missed.
    incomplete: bool,
    outcome: Outcome,
}
/// Whether Git tracks anything below the directory. A failure counts as yes.
fn tracked(folder: &Path, directory: &Path) -> bool {
    let Some(checkout) = directory
        .ancestors()
        .skip(1)
        .take_while(|v| v.starts_with(folder))
        .find(|v| exists(&v.join(".git")))
    else {
        return false;
    };
    git(checkout, &["ls-files", "--", &directory.to_string_lossy()]).map_or(true, |v| !v.is_empty())
}
/// A query that writes nothing to the repository.
fn git(checkout: &Path, arguments: &[&str]) -> Result<String> {
    let mut command: Vec<String> = [
        "git",
        "--no-optional-locks",
        "-c",
        "core.fsmonitor=false",
        "-C",
        &checkout.to_string_lossy(),
    ]
    .map(str::to_owned)
    .to_vec();
    command.extend(arguments.iter().map(|v| (*v).to_owned()));
    let result = output(&command, 600, None)?;
    if !result.status.success() {
        return fail("Git cannot read one of its repositories");
    }
    Ok(String::from_utf8(result.stdout)?.trim_end().to_owned())
}
/// Archive a directory and compare the archive with it byte for byte.
fn pack(directory: &Path, archive: &Path) -> Result<()> {
    let parent = directory.parent().ok_or("Missing parent")?;
    for (action, problem) in [
        ("--create", "its files could not be archived"),
        ("--compare", "its archive differs from its files"),
    ] {
        let result = output(
            &[
                "tar".into(),
                action.into(),
                "--zstd".into(),
                "--sparse".into(),
                "--xattrs".into(),
                "--acls".into(),
                format!("--file={}", archive.display()),
                format!("--directory={}", parent.display()),
                format!("./{}", short(directory)),
            ],
            2 * 60 * 60,
            None,
        )?;
        if !result.status.success() {
            return fail(problem);
        }
    }
    fs::File::open(archive)?.sync_all()?;
    Ok(())
}
impl Run<'_> {
    /// Nothing is removed from a location before the user was told about it.
    fn enforced(&self, root: &Root) -> bool {
        self.announced[root.identity()]
            .as_f64()
            .is_some_and(|at| at + self.policy.notice <= now())
    }
    fn attention(&mut self, path: &Path, reason: &str) {
        self.outcome
            .attention
            .push(json!({"task": short(path), "path": path.to_string_lossy(), "reason": reason}));
    }
    fn unread(&mut self, path: &Path, reason: &str) {
        self.incomplete = true;
        self.attention(
            path,
            &format!("{reason}; until it can be read, no folder is archived"),
        );
    }
    fn busy(&self, path: &Path) -> Result<Option<&'static str>> {
        Ok(InUse::collect(&self.policy.unit_directories)?.reason(path))
    }
    fn expire_hold(&mut self, root: &Root, path: &Path, name: &str, retired: f64) -> Result<()> {
        if now() - retired < self.policy.hold || exists(&path.join(KEEP_MARKER)) {
            return Ok(());
        }
        let found = scan(path, None)?;
        let changed = (found.newest > retired).then_some("it changed after it was retired");
        let archived = path
            .file_name()
            .is_some_and(|v| exists(&self.policy.archive.join(v).join(ARCHIVE)));
        let alone = (!archived).then_some("its archive is gone, so this is the only copy");
        if let Some(reason) = self.busy(path)?.or(found.blocker).or(changed).or(alone) {
            self.attention(path, reason);
            return Ok(());
        }
        remove(root, path)?;
        // Left by desktop-task-cache for a folder that is gone.
        let owner = root.path.join(format!("{name}.owner.json"));
        if !exists(&root.path.join(name)) && exists(&owner) {
            fs::remove_file(owner)?;
        }
        self.outcome
            .deleted
            .push(json!({"task": name, "bytes": found.bytes}));
        Ok(())
    }
    fn clear_cache(&mut self, item: &Item<'_>) -> Result<()> {
        let limit = now() - self.policy.sweep;
        let found = scan(&item.path, Some(limit))?;
        if found.newest > limit {
            return self.prune(item, limit);
        }
        if let Some(reason) = found.blocker {
            self.attention(&item.path, reason);
            return Ok(());
        }
        self.sweep(item, &[(&item.path, found.bytes)])
    }
    /// Remove old variants from a build directory that is still in use.
    fn prune(&mut self, item: &Item<'_>, limit: f64) -> Result<()> {
        let enforced = self.enforced(item.root);
        let (mut count, mut bytes) = (0, 0);
        for profile in cargo::profiles(&item.path)? {
            if !enforced {
                for path in cargo::stale(&profile, limit as i64)? {
                    count += 1;
                    bytes += cargo::size(&path)?;
                }
                continue;
            }
            let Some(lock) = cargo::lock(&profile)? else {
                continue;
            };
            let stale = cargo::stale(&profile, limit as i64)?;
            if stale.is_empty() {
                continue;
            }
            // Moving is quick, so Cargo waits for that and not for the deletion.
            let area = item.root.path.join(REMOVING);
            fs::create_dir_all(&area)?;
            let aside = tempfile::Builder::new().tempdir_in(&area)?.keep();
            for (index, path) in stale.iter().enumerate() {
                fs::rename(path, aside.join(index.to_string()))?;
            }
            drop(lock);
            count += stale.len();
            bytes += cargo::size(&aside)?;
            writable(&aside)?;
            fs::remove_dir_all(aside)?;
        }
        if count > 0 {
            self.outcome.swept.push(json!({
                "task": short(&item.path),
                "path": item.path.to_string_lossy(),
                "directories": count,
                "bytes": bytes,
                "done": enforced,
            }));
        }
        Ok(())
    }
    fn sweep(&mut self, item: &Item<'_>, caches: &[(&Path, u64)]) -> Result<()> {
        let enforced = self.enforced(item.root);
        if enforced {
            if self.busy(&item.path)?.is_some() {
                return Ok(());
            }
            for (path, _) in caches {
                remove(item.root, path)?;
            }
        }
        self.outcome.swept.push(json!({
            "task": short(&item.path),
            "path": item.path.to_string_lossy(),
            "directories": caches.len(),
            "bytes": caches.iter().map(|v| v.1).sum::<u64>(),
            "done": enforced,
        }));
        Ok(())
    }
    /// The folder's last activity as far as this and earlier runs know.
    fn activity(&mut self, item: &Item<'_>, found: &Scan) -> f64 {
        let key = item.path.to_string_lossy();
        let seen = self.activity[key.as_ref()].as_f64();
        // One that appears in a location already being cleaned may be old and
        // only just moved there.
        let first = if seen.is_none() && self.enforced(item.root) {
            now()
        } else {
            0.
        };
        found.newest.max(seen.unwrap_or(first))
    }
    fn handle(&mut self, item: &Item<'_>, found: &Scan, newest: f64) -> Result<()> {
        let idle = now() - newest;
        if idle < self.policy.sweep {
            return Ok(());
        }
        let retires = item.root.action == Action::Retire;
        let due = self.policy.retire - idle;
        if let Some(reason) = self.busy(&item.path)?.or(found.blocker) {
            // A sweep can wait. A folder due to retire needs a decision.
            if retires && due <= 0. {
                self.attention(&item.path, reason);
            }
            return Ok(());
        }
        let caches: Vec<(&Path, u64)> = found
            .caches
            .iter()
            .filter(|v| !v.holds_checkout && !tracked(&item.path, &v.path))
            .map(|v| (v.path.as_path(), v.bytes))
            .collect();
        if !caches.is_empty() {
            self.sweep(item, &caches)?;
        }
        if !retires || due > 7. * DAY {
            return Ok(());
        }
        let left = found.bytes - caches.iter().map(|v| v.1).sum::<u64>();
        if left > self.policy.archive_bytes {
            self.attention(
                &item.path,
                &format!(
                    "{} in it is not recognised as build output, which is too much to archive",
                    size(left)
                ),
            );
            return Ok(());
        }
        if self
            .alternates
            .iter()
            .any(|(owner, objects)| *owner != item.path && objects.starts_with(&item.path))
        {
            self.attention(&item.path, "a repository elsewhere needs it");
            return Ok(());
        }
        // Its archive would miss that history.
        if self
            .alternates
            .iter()
            .any(|(owner, objects)| *owner == item.path && !objects.starts_with(&item.path))
        {
            self.attention(
                &item.path,
                "a repository in it borrows history from elsewhere",
            );
            return Ok(());
        }
        if due > 0. || !self.enforced(item.root) || self.incomplete {
            self.outcome.upcoming.push(json!({
                "task": short(&item.path),
                "path": item.path.to_string_lossy(),
                "idleDays": (idle / DAY) as u64,
                "bytes": left,
            }));
            return Ok(());
        }
        self.retire(item, newest)
    }
    fn retire(&mut self, item: &Item<'_>, newest: f64) -> Result<()> {
        let name = short(&item.path);
        let found = scan(&item.path, None)?;
        let partial = tempfile::Builder::new()
            .prefix(PARTIAL)
            .tempdir_in(&self.policy.archive)?;
        pack(&item.path, &partial.path().join(ARCHIVE))?;
        // The repository of a linked checkout stays, but forgets the checkout
        // some time after it is gone, with its index and any commit that only
        // its HEAD names.
        for (index, checkout) in found.linked.iter().enumerate() {
            let unnamed = git(
                checkout,
                &[
                    "rev-list",
                    "--count",
                    "HEAD",
                    "--not",
                    "--branches",
                    "--tags",
                    "--remotes",
                ],
            )?;
            if unnamed != "0" {
                self.attention(
                    &item.path,
                    "a checkout in it has commits that no branch holds",
                );
                return Ok(());
            }
            let state = git(checkout, &["rev-parse", "--absolute-git-dir"])?;
            let state = Path::new(&state);
            // Not a linked checkout: its whole repository is elsewhere and stays.
            if !exists(&state.join("commondir")) {
                continue;
            }
            let staged = git(checkout, &["diff", "--cached", "--name-only"])?;
            let edited = git(checkout, &["diff", "--name-only"])?;
            if staged.lines().any(|v| edited.lines().any(|e| e == v))
                || exists(&state.join("rebase-merge"))
                || exists(&state.join("rebase-apply"))
            {
                self.attention(
                    &item.path,
                    "a checkout in it has staged or rebased work that only Git holds",
                );
                return Ok(());
            }
            pack(
                state,
                &partial.path().join(format!("checkout-{index}.tar.zst")),
            )?;
        }
        // Archiving can take minutes, so ask again right before the move.
        let after = scan(&item.path, None)?;
        if after.newest > newest || after.blocker.is_some() || self.busy(&item.path)?.is_some() {
            self.attention(&item.path, "it changed while it was being archived");
            return Ok(());
        }
        let stamped = format!("{name}@{}", now() as u64);
        let hold = item.root.path.join(HOLD);
        fs::create_dir_all(&hold)?;
        let archive = self.policy.archive.join(&stamped);
        allow_move(&item.path)?;
        fs::rename(partial.keep(), &archive)?;
        fs::File::open(&self.policy.archive)?.sync_all()?;
        if let Err(e) = fs::rename(&item.path, hold.join(&stamped)) {
            fs::remove_dir_all(archive)?;
            return Err(e.into());
        }
        self.outcome.retired.push(json!({
            "task": name,
            "bytes": found.bytes,
            "archive": archive.to_string_lossy(),
        }));
        Ok(())
    }
}
fn run(policy: &Policy) -> Result<()> {
    let present: Vec<&Root> = policy.roots.iter().filter(|v| v.path.is_dir()).collect();
    fs::create_dir_all(&policy.archive)?;
    fs::set_permissions(&policy.archive, fs::Permissions::from_mode(0o700))?;
    for entry in fs::read_dir(&policy.archive)? {
        let entry = entry?;
        // Left by an interrupted run.
        if entry
            .file_name()
            .as_encoded_bytes()
            .starts_with(PARTIAL.as_bytes())
        {
            fs::remove_dir_all(entry.path())?;
        }
    }
    let before = free(policy)?;
    let mut state = Run {
        policy,
        announced: optional(policy.state.join("announced.json"))?,
        activity: optional(policy.state.join("activity.json"))?,
        alternates: borrowed(policy)
            .into_iter()
            .map(|v| (PathBuf::new(), v))
            .collect(),
        incomplete: false,
        outcome: Outcome::default(),
    };
    // One folder that cannot be handled must not keep the others.
    for root in &present {
        if let Err(e) = finish_removals(root) {
            state.attention(&root.path, &e.to_string());
        }
        for (path, name, retired) in holds(root)? {
            if let Err(e) = state.expire_hold(root, &path, &name, retired) {
                state.attention(&path, &e.to_string());
            }
        }
    }
    let (items, unread) = items(policy);
    for (path, reason) in unread {
        state.unread(&path, &reason);
    }
    let mut scans = Vec::new();
    let mut activity = json!({});
    for item in items {
        if item.root.action == Action::Cache {
            if !marked(&item)
                && let Err(e) = state.clear_cache(&item)
            {
                state.attention(&item.path, &e.to_string());
            }
            continue;
        }
        match scan(&item.path, None) {
            Ok(mut found) => {
                let owner = item.path.clone();
                state
                    .alternates
                    .extend(found.alternates.drain(..).map(|v| (owner.clone(), v)));
                let newest = state.activity(&item, &found);
                activity[item.path.to_string_lossy().as_ref()] = json!(newest);
                if !marked(&item) {
                    scans.push((item, found, newest));
                }
            }
            Err(e) => {
                state.unread(&item.path, &e.to_string());
            }
        }
    }
    // Recorded before anything is removed.
    save(policy.state.join("activity.json"), &activity, 0o600)?;
    for (item, found, newest) in &scans {
        if let Err(e) = state.handle(item, found, *newest) {
            state.attention(&item.path, &e.to_string());
        }
    }
    let after = free(policy)?;
    let freed: u64 = after
        .iter()
        .map(|(k, v)| v.saturating_sub(before.get(k).copied().unwrap_or(*v)))
        .sum();
    let outcome = &state.outcome;
    let holding: Vec<String> = present
        .iter()
        .map(|v| holds(v))
        .collect::<Result<Vec<_>>>()?
        .into_iter()
        .flatten()
        .map(|v| v.1)
        .collect();
    let record = json!({
        "completed": now(),
        "result": "success",
        "freed": freed,
        "locations": present.iter().map(|v| v.identity()).collect::<Vec<_>>(),
        "enforced": present.iter().all(|v| state.enforced(v)),
        "swept": outcome.swept,
        "retired": outcome.retired,
        "deleted": outcome.deleted,
        "holding": holding,
        "upcoming": outcome.upcoming,
        "attention": outcome.attention,
    });
    // What happened since the last summary, across the runs in between.
    let since = policy.state.join("since-summary.json");
    let mut total = optional(&since)?;
    total["freed"] = json!(n(&total["freed"]) + freed);
    for name in ["swept", "retired", "deleted"] {
        let done = record[name]
            .as_array()
            .into_iter()
            .flatten()
            .filter(|v| v["done"] != json!(false))
            .count();
        total[name] = json!(n(&total[name]) + done as u64);
    }
    save(since, &total, 0o600)?;
    save(policy.state.join("last-run.json"), &record, 0o600)?;
    println!(
        "Cleaned {} folders, retired {}, deleted {}, kept {} for a reason",
        outcome
            .swept
            .iter()
            .filter(|v| v["done"] == json!(true))
            .count(),
        outcome.retired.len(),
        outcome.deleted.len(),
        outcome.attention.len()
    );
    Ok(())
}
fn size(bytes: u64) -> String {
    let gib = bytes as f64 / (1u64 << 30) as f64;
    if gib >= 1. {
        format!("{gib:.0} GiB")
    } else {
        format!("{:.0} MiB", bytes as f64 / (1u64 << 20) as f64)
    }
}
fn count(v: &Value, name: &str) -> usize {
    v[name].as_array().map_or(0, Vec::len)
}
fn folders(number: usize) -> String {
    format!("{number} folder{}", if number == 1 { "" } else { "s" })
}
fn status(policy: &Policy) -> Result<()> {
    let last = optional(policy.state.join("last-run.json"))?;
    if last["completed"].is_null() {
        println!("The task cleanup has not run yet.");
        return Ok(());
    }
    println!(
        "Last run {:.0} hours ago; it freed {}.",
        (now() - last["completed"].as_f64().unwrap_or(0.)) / 3600.,
        size(n(&last["freed"]))
    );
    if last["enforced"] != json!(true) {
        println!(
            "Some locations are in their notice period: they are listed, and nothing is removed there."
        );
    }
    let print = |title: &str, name: &str, line: &dyn Fn(&Value) -> String| {
        if count(&last, name) > 0 {
            println!("\n{title}:");
            for v in last[name].as_array().into_iter().flatten() {
                println!("  {}", line(v));
            }
        }
    };
    let path = |v: &Value| s(&v["path"]).to_owned();
    print("Rebuildable files", "swept", &|v| {
        format!(
            "{} {} (up to {})",
            if v["done"] == json!(true) {
                "removed from"
            } else {
                "to remove from"
            },
            path(v),
            size(n(&v["bytes"]))
        )
    });
    print("Archived and on hold", "retired", &|v| {
        format!("{} (archived in {})", s(&v["task"]), s(&v["archive"]))
    });
    print("Deleted after the holding time", "deleted", &|v| {
        s(&v["task"]).to_owned()
    });
    print("On hold, restorable by name", "holding", &|v| {
        s(v).to_owned()
    });
    print("Next to archive", "upcoming", &|v| {
        format!(
            "{} (idle {} days, up to {})",
            path(v),
            n(&v["idleDays"]),
            size(n(&v["bytes"]))
        )
    });
    print("Kept, and why", "attention", &|v| {
        format!("{}: {}", path(v), s(&v["reason"]))
    });
    println!("\nSizes count shared data in every file, so less space may come free.");
    println!("Keep a folder: desktop-tasks keep NAME");
    println!("Bring one back from hold: desktop-tasks restore NAME");
    println!(
        "Unpack one that is gone: tar -xf {}/NAME@TIME/folder.tar.zst",
        policy.archive.display()
    );
    Ok(())
}
/// The weekly summary. Naming a location in it starts that location's notice.
fn summary(policy: &Policy) -> Result<()> {
    let last = optional(policy.state.join("last-run.json"))?;
    let since = policy.state.join("since-summary.json");
    let total = optional(&since)?;
    let announced_path = policy.state.join("announced.json");
    let mut announced = optional(&announced_path)?;
    let fresh: Vec<String> = list(&last["locations"])
        .into_iter()
        .filter(|v| announced[v].is_null())
        .collect();
    let mut body = Vec::new();
    let done = |name: &str| n(&total[name]) as usize;
    if done("swept") + done("retired") + done("deleted") > 0 {
        body.push(format!(
            "Freed {}. Build files removed from {}, {} archived, {} deleted.",
            size(n(&total["freed"])),
            folders(done("swept")),
            done("retired"),
            done("deleted")
        ));
    }
    if !fresh.is_empty() {
        body.push(format!(
            "Automatic cleanup starts in {:.0} days in:",
            policy.notice / DAY
        ));
        body.extend(
            policy
                .roots
                .iter()
                .filter(|v| fresh.contains(&v.identity()))
                .map(|v| v.path.display().to_string()),
        );
    }
    if count(&last, "upcoming") > 0 {
        body.push(format!(
            "Next to archive: {}.",
            folders(count(&last, "upcoming"))
        ));
    }
    if count(&last, "attention") > 0 {
        body.push(format!(
            "Old but kept for a reason: {}.",
            folders(count(&last, "attention"))
        ));
    }
    if body.is_empty() {
        return Ok(());
    }
    body.push("Run desktop-tasks for the list.".into());
    let sent = output(
        &[
            "notify-send".into(),
            "--app-name=Task cleanup".into(),
            "--urgency=normal".into(),
            "--expire-time=0".into(),
            "Task folder cleanup".into(),
            body.join("\n"),
        ],
        30,
        None,
    )?;
    if !sent.status.success() {
        return fail("The summary could not be shown");
    }
    for root in fresh {
        announced[root] = json!(now());
    }
    save(announced_path, &announced, 0o600)?;
    save(since, &json!({}), 0o600)?;
    Ok(())
}
fn plain_name(name: Option<&String>) -> Result<&str> {
    match name.map(String::as_str) {
        Some(v) if !v.is_empty() && !v.starts_with('.') && !v.contains('/') => Ok(v),
        _ => usage("Give the folder's name, without its path"),
    }
}
fn mark(folder: &Path) -> Result<()> {
    fs::write(folder.join(KEEP_MARKER), "")?;
    println!("Keeping {}", folder.display());
    Ok(())
}
fn keep(policy: &Policy, name: &str) -> Result<()> {
    let found: Vec<_> = items(policy)
        .0
        .into_iter()
        .filter(|v| short(&v.path) == name)
        .collect();
    if found.is_empty() {
        return fail("No task folder has this name");
    }
    for item in found {
        mark(&item.path)?;
    }
    Ok(())
}
fn restore(policy: &Policy, name: &str) -> Result<()> {
    for root in &policy.roots {
        if let Some((held, ..)) = holds(root)?.into_iter().rev().find(|v| v.1 == name) {
            let target = root.path.join(name);
            if exists(&target) {
                return fail("A folder with this name is already there");
            }
            fs::rename(held, &target)?;
            return mark(&target);
        }
    }
    fail("No folder on hold has this name; look for its archive")
}
fn main() {
    entry(|| {
        let a = args();
        let policy = policy(&read(
            a.first().ok_or_else(|| usage_error("Policy required"))?,
        )?)?;
        if rustix::process::geteuid().is_root() {
            return usage("Run this as the owner of the task folders");
        }
        let action = a.get(1).map_or("status", String::as_str);
        if action == "status" {
            status(&policy)?;
            return Ok(0);
        }
        fs::create_dir_all(&policy.state)?;
        let _lock = lock(&policy.state.join("lock").to_string_lossy(), true)
            .map_err(|_| "Another cleanup is running")?;
        match action {
            "run" => run(&policy)?,
            "summary" => summary(&policy)?,
            "keep" => keep(&policy, plain_name(a.get(2))?)?,
            "restore" => restore(&policy, plain_name(a.get(2))?)?,
            _ => return usage("Choose status, keep NAME, restore NAME, run or summary"),
        }
        Ok(0)
    })
}
