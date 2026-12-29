//! Deregister aged out-links under declared directories. Only entries of the
//! collector's indirect-root directory are removed; the links stay in place.
use desktop_storage_runtime::*;
use serde_json::{Value, json};
use std::{
    fs,
    os::unix::fs::MetadataExt,
    path::{Component, Path, PathBuf},
};
/// A directory with an entry of this name keeps every out-link below it, so a
/// project can protect its roots without being named in the policy.
const KEEP_MARKER: &str = ".keep-gc-roots";
/// git-hooks.nix registers this link once per checkout and leaves it alone while
/// the hooks stay the same, so its age says nothing about its use.
const HOOK_CONFIGURATION: &str = ".pre-commit-config.yaml";
struct Scope {
    auto_roots: PathBuf,
    store: PathBuf,
    limit: f64,
    prefixes: Vec<PathBuf>,
    excluded: Vec<PathBuf>,
    /// The declared directories with symlinks resolved; a missing one has none.
    resolved_prefixes: Vec<PathBuf>,
    resolved_excluded: Vec<PathBuf>,
    generation: regex::Regex,
}
#[derive(PartialEq)]
struct Candidate {
    registration: PathBuf,
    link: PathBuf,
    /// Device, inode and modification time of the registration entry.
    identity: (u64, u64, i64, i64),
}
enum Verdict {
    Keep,
    /// Aged and named under a declared directory, but reached through a
    /// symlink into a directory that was not declared.
    Redirected {
        link: PathBuf,
        directory: PathBuf,
    },
    Expire(Candidate),
}
/// Absolute, without `..`, and not the filesystem root.
fn plain(path: &Path) -> bool {
    path.is_absolute()
        && path
            .components()
            .all(|c| matches!(c, Component::RootDir | Component::Normal(_)))
        && path.components().any(|c| matches!(c, Component::Normal(_)))
}
fn age(m: &fs::Metadata) -> f64 {
    now() - (m.mtime() as f64 + m.mtime_nsec() as f64 / 1e9)
}
fn scope(p: &Value) -> Result<Scope> {
    let directories = |v: &Value| -> Result<Vec<PathBuf>> {
        let paths: Vec<PathBuf> = v
            .as_array()
            .ok_or("Root expiry policy is incomplete")?
            .iter()
            .map(|v| PathBuf::from(s(v)))
            .collect();
        if paths.iter().any(|v| !plain(v)) {
            return fail(
                "Root expiry directories must be absolute subdirectories without parent references",
            );
        }
        Ok(paths)
    };
    let auto_roots = PathBuf::from(s(&p["autoRoots"]));
    let store = PathBuf::from(s(&p["storeDirectory"]));
    let records = PathBuf::from(s(&p["stateDirectory"]));
    let limit = n(&p["maxAgeSeconds"]);
    if limit < 86400 || [&auto_roots, &store, &records].iter().any(|v| !plain(v)) {
        return fail("Root expiry policy is incomplete");
    }
    let prefixes = directories(&p["prefixes"])?;
    let excluded = directories(&p["excludePrefixes"])?;
    // A declared directory that holds the store or the registrations would
    // put the collector's own state in scope.
    if prefixes.iter().any(|v| {
        [&auto_roots, &store]
            .iter()
            .any(|owned| owned.starts_with(v) || v.starts_with(owned))
    }) {
        return fail("Root expiry directories must be outside the store and its state");
    }
    let resolved = |paths: &[PathBuf]| -> Vec<PathBuf> {
        paths
            .iter()
            .filter_map(|v| fs::canonicalize(v).ok())
            .collect()
    };
    Ok(Scope {
        limit: limit as f64,
        resolved_prefixes: resolved(&prefixes),
        resolved_excluded: resolved(&excluded),
        generation: regex::Regex::new(r"-\d+-link$")?,
        auto_roots,
        store,
        prefixes,
        excluded,
    })
}
/// Whether the directory or one of its parents carries the marker. Only a
/// definite absence counts, so an unreadable directory keeps its links.
fn marked(directory: &Path) -> bool {
    directory.ancestors().any(|v| {
        !matches!(
            fs::symlink_metadata(v.join(KEEP_MARKER)),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound
        )
    })
}
/// Every condition is required. Builds and collections add and drop
/// registrations while this runs, so anything unreadable is kept.
fn verdict(scope: &Scope, registration: &Path) -> Verdict {
    let (Ok(registered), Ok(link)) = (
        fs::symlink_metadata(registration),
        fs::read_link(registration),
    ) else {
        return Verdict::Keep;
    };
    // Receipts name both paths, so they must survive the JSON encoding.
    if registration.to_str().is_none() || link.to_str().is_none() || !plain(&link) {
        return Verdict::Keep;
    }
    let (Some(parent), Some(name)) = (link.parent(), link.file_name().and_then(|v| v.to_str()))
    else {
        return Verdict::Keep;
    };
    if !scope.prefixes.iter().any(|v| parent.starts_with(v))
        || scope.excluded.iter().any(|v| link.starts_with(v))
        // Profile generation links are retired by their profile's owner.
        || scope.generation.is_match(name)
        || name == HOOK_CONFIGURATION
    {
        return Verdict::Keep;
    }
    // The collector drops a registration whose link is gone, and treats only
    // a symlink that points straight into the store as a root.
    let Ok(linked) = fs::symlink_metadata(&link) else {
        return Verdict::Keep;
    };
    if !linked.is_symlink()
        || !fs::read_link(&link).is_ok_and(|target| {
            plain(&target)
                && target
                    .strip_prefix(&scope.store)
                    .is_ok_and(|rest| rest.components().next().is_some())
        })
        || age(&registered) <= scope.limit
        || age(&linked) <= scope.limit
    {
        return Verdict::Keep;
    }
    // A symlinked directory below a declared one can lead anywhere, so the
    // link must also lie inside a declared directory once resolved.
    let Ok(directory) = fs::canonicalize(parent) else {
        return Verdict::Keep;
    };
    if marked(parent) || marked(&directory) {
        return Verdict::Keep;
    }
    if !scope
        .resolved_prefixes
        .iter()
        .any(|v| directory.starts_with(v))
        || scope
            .excluded
            .iter()
            .chain(&scope.resolved_excluded)
            .any(|v| directory.starts_with(v))
    {
        return Verdict::Redirected { link, directory };
    }
    Verdict::Expire(Candidate {
        registration: registration.to_owned(),
        link,
        identity: (
            registered.dev(),
            registered.ino(),
            registered.mtime(),
            registered.mtime_nsec(),
        ),
    })
}
/// The registrations to remove, and a private record of the plan that also
/// names what was held back for the operator to declare or leave.
fn plan(scope: &Scope) -> Result<(Vec<Candidate>, Value)> {
    let mut candidates = Vec::new();
    let mut redirected = Vec::new();
    for entry in fs::read_dir(&scope.auto_roots)? {
        match verdict(scope, &entry?.path()) {
            Verdict::Keep => {}
            Verdict::Redirected { link, directory } => redirected.push(json!({
                "link": link.to_string_lossy(),
                "directory": directory.to_string_lossy(),
            })),
            Verdict::Expire(candidate) => candidates.push(candidate),
        }
    }
    candidates.sort_by(|a, b| a.registration.cmp(&b.registration));
    redirected.sort_by(|a, b| s(&a["link"]).cmp(s(&b["link"])));
    let listed: Vec<Value> = candidates
        .iter()
        .map(|c| {
            json!({
                "registration": c.registration.to_string_lossy(),
                "link": c.link.to_string_lossy(),
            })
        })
        .collect();
    Ok((
        candidates,
        json!({"candidates": listed, "redirected": redirected}),
    ))
}
fn main() {
    entry(|| {
        let a = args();
        let p = read(a.first().ok_or_else(|| usage_error("Policy required"))?)?;
        let expire = match a.get(1).map(String::as_str) {
            Some("plan") => false,
            Some("expire") => true,
            _ => return usage("Choose plan/expire"),
        };
        root()?;
        let scope = scope(&p)?;
        let (candidates, planned) = plan(&scope)?;
        // Paths stay in the private records; the output carries counts only.
        let mut counts = json!({
            "candidates": candidates.len(),
            "redirected": planned["redirected"].as_array().map_or(0, Vec::len),
        });
        if !expire {
            save(state(&p, "root-expiry-plan.json"), &planned, 0o600)?;
            println!("{counts}");
            return Ok(0);
        }
        let mut expired = 0u64;
        for candidate in &candidates {
            // An out-link rebuilt since the scan is registered again under the
            // same name by a rename, and no lock covers that. The entry is
            // moved aside before it is judged a last time: the collector reads
            // every entry of this directory whatever its name, so the root
            // stays registered until the moved entry is known to be the aged one.
            let current = verdict(&scope, &candidate.registration);
            if !matches!(current, Verdict::Expire(current) if current == *candidate) {
                continue;
            }
            let mut aside = candidate.registration.clone().into_os_string();
            aside.push(".expiring");
            let aside = PathBuf::from(aside);
            match fs::rename(&candidate.registration, &aside) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
                Err(e) => return Err(e.into()),
            }
            let judged = fs::symlink_metadata(&aside)
                .is_ok_and(|m| (m.dev(), m.ino(), m.mtime(), m.mtime_nsec()) == candidate.identity);
            let settled = if judged {
                fs::remove_file(&aside)
            } else {
                // A renewed registration was moved. Both names carry the same
                // link path, so restoring over a still newer entry loses nothing.
                fs::rename(&aside, &candidate.registration)
            };
            match settled {
                Ok(()) => expired += u64::from(judged),
                // The collector drops an entry whose link is gone.
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => return Err(e.into()),
            }
        }
        save(
            state(&p, "root-expiry.json"),
            &json!({"completed": now(), "result": "success", "expired": expired, "plan": planned}),
            0o600,
        )?;
        counts["expired"] = json!(expired);
        println!("{counts}");
        Ok(0)
    })
}
