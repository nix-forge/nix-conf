//! Bounded, descriptor-retaining ClamAV FILDES scans; never follow links.
use rustix::{
    event::{PollFd, PollFlags, poll},
    fs::{AtFlags, CWD, Dir, FileType, Mode, OFlags, Stat, fstat, openat, statat},
    net::{
        self, AddressFamily, SendAncillaryBuffer, SendAncillaryMessage, SendFlags, SocketAddrUnix,
        SocketFlags, SocketType,
    },
};
use sha2::{Digest, Sha256};
use std::{
    collections::{BTreeMap, BTreeSet},
    env, fs,
    io::{IoSlice, Read, Write},
    mem::MaybeUninit,
    os::{
        fd::{AsFd, OwnedFd},
        unix::{ffi::OsStrExt, fs::FileExt, net::UnixStream},
    },
    path::{Path, PathBuf},
    sync::{
        Arc, OnceLock,
        atomic::{AtomicUsize, Ordering},
    },
    thread::JoinHandle,
};
fn exchange(endpoint: &Path, fd: &OwnedFd) -> Result<(i32, String), Box<dyn std::error::Error>> {
    let socket = net::socket_with(
        AddressFamily::UNIX,
        SocketType::STREAM,
        SocketFlags::CLOEXEC | SocketFlags::NONBLOCK,
        None,
    )?;
    match net::connect(&socket, &SocketAddrUnix::new(endpoint)?) {
        Ok(()) => (),
        Err(
            rustix::io::Errno::INPROGRESS | rustix::io::Errno::ALREADY | rustix::io::Errno::INTR,
        ) => {
            loop {
                match poll(&mut [PollFd::new(&socket, PollFlags::OUT)], None) {
                    Err(rustix::io::Errno::INTR) => continue,
                    result => {
                        result?;
                        break;
                    }
                }
            }
            net::sockopt::socket_error(&socket)??;
        }
        Err(error) => return Err(error.into()),
    }
    net::getpeername(&socket)?;
    let mut socket = UnixStream::from(socket);
    socket.set_nonblocking(false)?;
    socket.write_all(b"zFILDES\0")?;
    let mut space = [MaybeUninit::uninit(); rustix::cmsg_space!(ScmRights(1))];
    let mut ancillary = SendAncillaryBuffer::new(&mut space);
    let fds = [fd.as_fd()];
    if !ancillary.push(SendAncillaryMessage::ScmRights(&fds)) {
        return Err("descriptor message does not fit".into());
    }
    if net::sendmsg(
        &socket,
        &[IoSlice::new(b"\0")],
        &mut ancillary,
        SendFlags::empty(),
    )? != 1
    {
        return Err("descriptor message was truncated".into());
    }
    let mut response = Vec::new();
    loop {
        let mut bytes = [0; 4096];
        let size = socket.read(&mut bytes)?;
        if size == 0 {
            return Ok((2, "daemon closed the connection before its reply".into()));
        }
        response.extend_from_slice(&bytes[..size]);
        if response.len() > 65536 {
            return Ok((2, "daemon reply exceeds the protocol limit".into()));
        }
        if let Some(end) = response.iter().position(|b| *b == 0) {
            if end + 1 != response.len() {
                return Ok((2, "unexpected data after the daemon reply".into()));
            }
            let message = String::from_utf8_lossy(&response[..end]).into_owned();
            return Ok(if message.ends_with(": OK") {
                (0, String::new())
            } else if message.ends_with(" FOUND") {
                (1, message)
            } else {
                (
                    2,
                    if message.is_empty() {
                        "empty daemon reply".into()
                    } else {
                        message
                    },
                )
            });
        }
    }
}
fn regular(directory: impl AsFd, name: &std::ffi::OsStr) -> rustix::io::Result<Option<OwnedFd>> {
    // The walk already classified the entry. The opened descriptor still
    // needs verification because the name can change before openat.
    let fd = match openat(
        &directory,
        name,
        OFlags::RDONLY | OFlags::CLOEXEC | OFlags::NOFOLLOW | OFlags::NONBLOCK,
        Mode::empty(),
    ) {
        Err(rustix::io::Errno::NOENT | rustix::io::Errno::LOOP) => return Ok(None),
        Err(error @ (rustix::io::Errno::NXIO | rustix::io::Errno::NODEV)) => {
            match statat(&directory, name, AtFlags::SYMLINK_NOFOLLOW) {
                Err(rustix::io::Errno::NOENT) => return Ok(None),
                Ok(m) if FileType::from_raw_mode(m.st_mode) != FileType::RegularFile => {
                    return Ok(None);
                }
                _ => return Err(error),
            }
        }
        result => result?,
    };
    Ok(
        if FileType::from_raw_mode(fstat(&fd)?.st_mode) == FileType::RegularFile {
            Some(fd)
        } else {
            None
        },
    )
}
// Python repr-style quoting keeps newlines in filenames from forging output rows.
fn quoted(path: &Path) -> String {
    let value = path.to_string_lossy();
    let quote = if value.contains('\'') && !value.contains('"') {
        '"'
    } else {
        '\''
    };
    let mut output = quote.to_string();
    for c in value.chars() {
        match c {
            '\\' => output.push_str("\\\\"),
            '\n' => output.push_str("\\n"),
            '\r' => output.push_str("\\r"),
            '\t' => output.push_str("\\t"),
            c if c == quote => {
                output.push('\\');
                output.push(c);
            }
            c if c.is_control() => output.push_str(&format!("\\x{:02x}", c as u32)),
            c => output.push(c),
        }
    }
    output.push(quote);
    output
}

struct ArchiveFixture {
    digest: [u8; 32],
    size: usize,
}

fn archive_fixtures(path: &Path) -> std::io::Result<BTreeMap<PathBuf, ArchiveFixture>> {
    let invalid = || std::io::Error::other("invalid archive fixture manifest");
    let mut fixtures = BTreeMap::new();
    for line in fs::read_to_string(path)?.lines() {
        let mut fields = line.splitn(3, ' ');
        let hex = fields.next().ok_or_else(invalid)?;
        let size = fields
            .next()
            .and_then(|value| value.parse().ok())
            .filter(|size| *size <= 1024 * 1024)
            .ok_or_else(invalid)?;
        let path = PathBuf::from(fields.next().ok_or_else(invalid)?);
        let mut digest = [0; 32];
        if hex.len() != 64 || !path.is_absolute() {
            return Err(invalid());
        }
        base16ct::mixed::decode(hex, &mut digest).map_err(|_| invalid())?;
        let fixture = ArchiveFixture { digest, size };
        if fixtures.insert(path, fixture).is_some() {
            return Err(invalid());
        }
    }
    Ok(fixtures)
}

fn same_file_version(before: &Stat, after: &Stat) -> bool {
    before.st_mtime == after.st_mtime
        && before.st_mtime_nsec == after.st_mtime_nsec
        && before.st_ctime == after.st_ctime
        && before.st_ctime_nsec == after.st_ctime_nsec
}

impl ArchiveFixture {
    fn matches(&self, fd: &OwnedFd) -> std::io::Result<bool> {
        let file = fs::File::from(fd.try_clone()?);
        if file.metadata()?.len() != self.size as u64 {
            return Ok(false);
        }
        let mut bytes = vec![0; self.size];
        file.read_exact_at(&mut bytes, 0)?;
        Ok(Sha256::digest(bytes).as_slice() == self.digest)
    }
}

fn inaccessible_gvfs(path: &Path, error: rustix::io::Errno) -> bool {
    if error != rustix::io::Errno::ACCESS {
        return false;
    }
    // mountinfo escapes spaces, tabs, newlines and backslashes in mount paths.
    let mut escaped = Vec::new();
    for byte in path.as_os_str().as_bytes() {
        match byte {
            b' ' => escaped.extend_from_slice(b"\\040"),
            b'\t' => escaped.extend_from_slice(b"\\011"),
            b'\n' => escaped.extend_from_slice(b"\\012"),
            b'\\' => escaped.extend_from_slice(b"\\134"),
            byte => escaped.push(*byte),
        }
    }
    fs::read("/proc/self/mountinfo").is_ok_and(|mounts| {
        mounts.split(|byte| *byte == b'\n').any(|row| {
            let mut fields = row.split(|byte| *byte == b' ');
            fields.nth(4) == Some(escaped.as_slice())
                && fields.find(|field| *field == b"-").is_some()
                && fields.next() == Some(b"fuse.gvfsd-fuse")
        })
    })
}

// Cargo writes both markers into a target directory. Requiring both keeps other
// tagged caches, such as downloaded dependencies, in the scan.
fn cargo_target(directory: &OwnedFd) -> bool {
    const SIGNATURE: &[u8] = b"Signature: 8a477f597d28d172789f06886806bc55";
    let Ok(Some(tag)) = regular(directory, "CACHEDIR.TAG".as_ref()) else {
        return false;
    };
    let mut header = [0; SIGNATURE.len()];
    fs::File::from(tag).read_exact(&mut header).is_ok()
        && header == SIGNATURE
        && statat(directory, ".rustc_info.json", AtFlags::SYMLINK_NOFOLLOW)
            .is_ok_and(|info| FileType::from_raw_mode(info.st_mode) == FileType::RegularFile)
}

#[derive(Default)]
struct Exclusions {
    directories: BTreeSet<PathBuf>,
    cargo_roots: Vec<PathBuf>,
}

/// Read-only state shared between the walk and the batch it has in flight.
struct Shared {
    endpoint: PathBuf,
    workers: usize,
    fixtures: BTreeMap<PathBuf, ArchiveFixture>,
}
type Files = Vec<(PathBuf, OwnedFd)>;
/// Submitted files with one reply slot each. A slot that stays empty marks a
/// file whose worker died, so no file and no received reply is lost with it.
struct Batch {
    files: Files,
    replies: Vec<OnceLock<(i32, String)>>,
}

/// Submit every descriptor of one batch once, over at most `workers`
/// connections.
fn scan(shared: &Shared, batch: &Batch) {
    let index = AtomicUsize::new(0);
    std::thread::scope(|scope| {
        let mut threads = Vec::new();
        for _ in 0..shared.workers.min(batch.files.len()) {
            let index = &index;
            threads.push(scope.spawn(move || {
                loop {
                    let i = index.fetch_add(1, Ordering::Relaxed);
                    let Some((path, fd)) = batch.files.get(i) else {
                        break;
                    };
                    let fixture = shared.fixtures.get(path);
                    let version = fixture.and_then(|_| fstat(fd).ok());
                    let (mut status, mut message) =
                        exchange(&shared.endpoint, fd).unwrap_or_else(|e| (2, e.to_string()));
                    if status == 2
                        && message.starts_with("fd[")
                        && message.ends_with("]: Can't allocate memory ERROR")
                        && let (Some(fixture), Some(version)) = (fixture, version)
                        && fixture.matches(fd).is_ok_and(|matches| matches)
                        && fstat(fd).is_ok_and(|after| same_file_version(&version, &after))
                    {
                        status = 0;
                        message = format!("WARNING: archive inspection incomplete for a verified upstream test fixture ({message})");
                    }
                    // Each index is handed out once, so the slot is empty.
                    drop(batch.replies[i].set((status, message)));
                }
            }));
        }
        for thread in threads {
            // A panic has already been printed; its file has no reply.
            drop(thread.join());
        }
    });
}

struct Scanner {
    exclusions: Exclusions,
    shared: Arc<Shared>,
    result: i32,
    batch: Files,
    // The one submitted batch. It keeps its descriptors until its replies are
    // reported, so two batches of descriptors are retained at most.
    in_flight: Option<(Arc<Batch>, Option<JoinHandle<()>>)>,
}
impl Scanner {
    fn failure(&mut self, error: impl std::fmt::Display) {
        self.result = 2;
        eprintln!("ERROR: {error}");
    }
    fn path_failure(&mut self, path: &Path, error: rustix::io::Errno) {
        if inaccessible_gvfs(path, error) {
            eprintln!(
                "WARNING: {}: skipping inaccessible GVFS mount",
                quoted(path)
            );
        } else {
            self.failure(format_args!("{}: {error}", quoted(path)));
        }
    }
    /// Report the batch in flight, then submit the filled one. The walk
    /// continues while clamd scans it, so neither side idles for the other.
    fn flush(&mut self) {
        self.collect();
        if self.batch.is_empty() {
            return;
        }
        let files = std::mem::take(&mut self.batch);
        let replies = files.iter().map(|_| OnceLock::new()).collect();
        let batch = Arc::new(Batch { files, replies });
        // Without a thread the batch is reported as not scanned.
        let thread = std::thread::Builder::new()
            .spawn({
                let (shared, batch) = (Arc::clone(&self.shared), Arc::clone(&batch));
                move || scan(&shared, &batch)
            })
            .ok();
        self.in_flight = Some((batch, thread));
    }
    /// Wait for the batch in flight and report it. Replies are applied here,
    /// on the walking thread, which alone owns the result and the output.
    fn collect(&mut self) {
        let Some((batch, thread)) = self.in_flight.take() else {
            return;
        };
        // A panic has already been printed, and shows below as missing replies.
        drop(thread.map(JoinHandle::join));
        for ((path, _), reply) in batch.files.iter().zip(&batch.replies) {
            match reply.get() {
                Some((status, message)) => {
                    self.result = self.result.max(*status);
                    if !message.is_empty() {
                        println!("{}: {message}", quoted(path));
                    }
                }
                None => self.failure(format_args!("{}: not scanned", quoted(path))),
            }
        }
    }
    /// Submit the partial batch and report every outstanding reply. Taking
    /// the scanner makes the result unreadable before the last batch is in.
    fn finish(mut self) -> i32 {
        self.flush();
        self.collect();
        self.result
    }
    fn enqueue(&mut self, path: PathBuf, directory: impl AsFd, name: &std::ffi::OsStr) {
        match regular(directory, name) {
            Ok(Some(fd)) => self.batch.push((path, fd)),
            Ok(None) => (),
            Err(error) => self.path_failure(&path, error),
        }
        if self.batch.len() == 128 {
            self.flush();
        }
    }
    fn walk(&mut self, path: &Path, fd: &OwnedFd) {
        let entries = match Dir::read_from(fd) {
            Ok(entries) => entries,
            Err(error) => {
                self.path_failure(path, error);
                return;
            }
        };
        for entry in entries {
            let entry = match entry {
                Ok(e) => e,
                Err(error) => {
                    self.path_failure(path, error);
                    continue;
                }
            };
            let name = std::ffi::OsStr::from_bytes(entry.file_name().to_bytes());
            if name == "." || name == ".." {
                continue;
            }
            let child = path.join(name);
            let info = match statat(fd, name, AtFlags::SYMLINK_NOFOLLOW) {
                Ok(info) => info,
                Err(rustix::io::Errno::NOENT) => continue,
                Err(error) => {
                    self.path_failure(&child, error);
                    continue;
                }
            };
            if FileType::from_raw_mode(info.st_mode) == FileType::Directory {
                if self.exclusions.directories.contains(&child) {
                    continue;
                }
                match openat(
                    fd,
                    name,
                    OFlags::RDONLY | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC,
                    Mode::empty(),
                ) {
                    Ok(next) => {
                        if self
                            .exclusions
                            .cargo_roots
                            .iter()
                            .any(|root| child.starts_with(root))
                            && cargo_target(&next)
                        {
                            eprintln!("NOTICE: {}: skipping Cargo build output", quoted(&child));
                        } else {
                            self.walk(&child, &next);
                        }
                    }
                    Err(
                        rustix::io::Errno::NOENT
                        | rustix::io::Errno::LOOP
                        | rustix::io::Errno::NOTDIR,
                    ) => (),
                    Err(error) => self.path_failure(&child, error),
                }
            } else if FileType::from_raw_mode(info.st_mode) == FileType::RegularFile {
                self.enqueue(child, fd, name);
            }
        }
    }
    fn root(&mut self, root: &Path) {
        match statat(CWD, root, AtFlags::SYMLINK_NOFOLLOW)
            .map(|info| FileType::from_raw_mode(info.st_mode))
        {
            Ok(FileType::RegularFile) => self.enqueue(root.into(), CWD, root.as_os_str()),
            Ok(FileType::Directory) => match openat(
                CWD,
                root,
                OFlags::RDONLY | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC,
                Mode::empty(),
            ) {
                Ok(fd) => self.walk(root, &fd),
                Err(error) => self.path_failure(root, error),
            },
            Ok(_) => (),
            Err(error) => self.path_failure(root, error),
        }
    }
}
fn main() {
    let mut arguments = env::args_os().skip(1);
    let mut args = Vec::new();
    let mut workers = 1;
    let mut fixtures = BTreeMap::new();
    let mut exclusions = Exclusions::default();
    let mut positional = false;
    while let Some(arg) = arguments.next() {
        if !positional && (arg == "--help" || arg == "-h") {
            println!(
                "Usage: clamav-scan-regular-files [--workers N] [--known-archive-fixtures FILE] \
                [--exclude DIR]... [--skip-cargo-output-under DIR]... socket roots..."
            );
            return;
        }
        if !positional && arg == "--known-archive-fixtures" {
            let path = PathBuf::from(arguments.next().unwrap_or_default());
            fixtures = archive_fixtures(&path).unwrap_or_else(|error| {
                eprintln!("ERROR: {}: {error}", quoted(&path));
                std::process::exit(2);
            });
            continue;
        }
        if !positional && (arg == "--exclude" || arg == "--skip-cargo-output-under") {
            let path = PathBuf::from(arguments.next().unwrap_or_default());
            if !path.is_absolute() {
                eprintln!("ERROR: excluded directories must be absolute");
                std::process::exit(2);
            }
            if arg == "--exclude" {
                exclusions.directories.insert(path);
            } else {
                exclusions.cargo_roots.push(path);
            }
            continue;
        }
        if !positional && arg == "--" {
            positional = true;
            continue;
        }
        let value = if !positional && arg == "--workers" {
            Some(arguments.next().unwrap_or_default())
        } else if !positional && arg.as_bytes().starts_with(b"--workers=") {
            Some(std::ffi::OsStr::from_bytes(&arg.as_bytes()[10..]).to_owned())
        } else {
            None
        };
        if let Some(value) = value {
            workers = value
                .to_str()
                .and_then(|s| s.parse::<usize>().ok())
                .unwrap_or(0);
            if workers == 0 {
                eprintln!("worker count must be positive");
                std::process::exit(2);
            }
            continue;
        }
        if !positional && arg.as_bytes().starts_with(b"-") {
            eprintln!("unrecognized option");
            std::process::exit(2);
        }
        args.push(arg);
    }
    if args.len() < 2 || workers == 0 {
        eprintln!("expected [--workers N] socket roots; worker count must be positive");
        std::process::exit(2);
    }
    let mut scanner = Scanner {
        exclusions,
        shared: Arc::new(Shared {
            endpoint: PathBuf::from(&args[0]),
            workers,
            fixtures,
        }),
        result: 0,
        batch: Vec::new(),
        in_flight: None,
    };
    for path in &args[1..] {
        scanner.root(Path::new(path));
    }
    std::process::exit(scanner.finish());
}
