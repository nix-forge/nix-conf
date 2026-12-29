//! Help an ASUS monitor's automatic KVM reach a sleeping computer.
//!
//! The automatic mode moves the monitor's USB hub to the port its menu assigns to the selected
//! input, but only once that input has a picture. A sleeping computer sends none and needs the
//! keyboard on that hub to wake up, so neither ever happens.
//!
//! This program follows the selected input over DDC/CI, moves the hub by hand, and then returns
//! the monitor to its automatic mode. The assignments in the monitor's menu therefore stay the
//! only ones. They cannot be read, but they show: the hub is attached to this computer or it is
//! not, and the monitor corrects a wrong move as soon as the input has a picture.
mod ddc;
mod idle;

use ddc::Monitor;
use idle::{Idle, Watcher};
use std::{
    collections::HashSet,
    fs,
    process::{Command, ExitCode},
    thread,
    time::{Duration, Instant},
};

type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

const INPUT: u8 = 0x60;
/// ASUS's KVM feature. Selecting a port turns the automatic mode off.
const KVM: u8 = 0xf3;
const PORTS: [u8; 2] = [0x02, 0x03];
const AUTOMATIC: u8 = 0x04;
const ASUS: &str = "0b05";

const DISPLAYPORT: [u8; 2] = [0x0f, 0x10];
const INPUTS: [(&str, u8); 5] = [
    ("displayport-1", 0x0f),
    ("displayport-2", 0x10),
    ("hdmi-1", 0x11),
    ("hdmi-2", 0x12),
    ("usb-c", 0x1a),
];

/// The monitor announces no input changes, so ask. Each request costs about 50 ms of processor
/// time on NVIDIA's driver, hence no more often than this and not while the computer is in use.
const POLL: Duration = Duration::from_secs(1);
/// The monitor stops answering for a few seconds while it changes inputs, and for longer when it
/// is switched off.
const SILENCE: Duration = Duration::from_secs(15);
const RETRY: Duration = Duration::from_secs(5);
const RETRY_LIMIT: Duration = Duration::from_secs(40);
/// A hub takes about three seconds to appear and less than one to leave.
const ATTACH: Duration = Duration::from_secs(6);
const DETACH: Duration = Duration::from_secs(3);

#[derive(Default)]
struct Options {
    monitor: Option<String>,
    local_input: Option<u8>,
    wake: Vec<String>,
}

fn options() -> Result<Options> {
    let mut options = Options::default();
    let mut args = std::env::args().skip(1);
    while let Some(arg) = args.next() {
        if arg == "--" {
            options.wake = args.collect();
            break;
        }
        match arg.split_once('=') {
            Some(("--monitor", model)) => options.monitor = Some(model.to_owned()),
            Some(("--local-input", name)) => {
                let (_, code) = INPUTS
                    .iter()
                    .find(|(known, _)| *known == name)
                    .ok_or_else(|| format!("unknown input {name}"))?;
                options.local_input = Some(*code);
            }
            _ => {
                return Err(
                    "usage: monitor-kvm [--monitor=MODEL] [--local-input=NAME] [-- WAKE_COMMAND]"
                        .into(),
                );
            }
        }
    }
    Ok(options)
}

/// Whether the monitor's hub is attached to this computer. Only the USB 2 half counts: it
/// carries the keyboard, while the USB 3 half can stay behind on the other port.
fn attached() -> Result<bool> {
    for device in fs::read_dir("/sys/bus/usb/devices")? {
        let path = device?.path();
        // Interfaces lack these files, and a device can leave during the scan.
        let has = |name: &str, value: &str| {
            fs::read_to_string(path.join(name)).is_ok_and(|text| text.trim() == value)
        };
        if has("idVendor", ASUS) && has("bDeviceClass", "09") && has("speed", "480") {
            return Ok(true);
        }
    }
    Ok(false)
}

fn other(port: u8) -> u8 {
    if port == PORTS[0] { PORTS[1] } else { PORTS[0] }
}

struct Follower {
    monitor: Monitor,
    local: Vec<u8>,
    wake: Vec<String>,
    idle: Idle,
    selected: Option<u8>,
    /// The hub is where it belongs and the monitor is in charge again.
    settled: bool,
    /// The port of this computer, once a move has shown it.
    port: Option<u8>,
    /// The port of the last move, until the hub has followed.
    moving: Option<(u8, Instant)>,
    /// Moves since the input changed. One try for each port is enough; a hub that follows
    /// neither is unplugged.
    moves: usize,
    /// Inputs for which the monitor brought the hub back here, such as a game console's.
    ours: HashSet<u8>,
}

impl Follower {
    fn is_local(&self, input: u8) -> bool {
        self.local.contains(&input)
    }

    fn select(&mut self, input: u8) {
        let returned = self.selected.is_some() && self.is_local(input);
        self.selected = Some(input);
        self.settled = false;
        self.moving = None;
        self.moves = 0;
        // The monitor gives up on an input without a picture, so do not wait for the first key.
        if returned && self.idle.get() {
            self.wake();
        }
    }

    fn wake(&self) {
        let Some((program, args)) = self.wake.split_first() else {
            return;
        };
        match Command::new(program).args(args).spawn() {
            Ok(mut child) => {
                thread::spawn(move || child.wait());
            }
            Err(error) => eprintln!("cannot run {program}: {error}"),
        }
    }

    /// Put the monitor in charge. The value toggles, so send it only to leave a fixed port, and
    /// settle once the monitor confirms it.
    fn settle(&mut self) -> Result<()> {
        if PORTS.contains(&self.monitor.get(KVM)?) {
            self.monitor.set(KVM, AUTOMATIC)
        } else {
            self.settled = true;
            Ok(())
        }
    }

    fn step(&mut self) -> Result<()> {
        let input = self.monitor.get(INPUT)?;
        if self.selected != Some(input) {
            self.select(input);
        }
        let here = attached()?;
        if self.settled {
            // From here on the hub shows what the monitor's menu assigns to this input.
            if !self.is_local(input) {
                if here {
                    self.ours.insert(input);
                } else {
                    self.ours.remove(&input);
                }
            }
            return Ok(());
        }
        let wanted = self.is_local(input) || self.ours.contains(&input);
        if here == wanted {
            if let Some((port, _)) = self.moving.take() {
                self.port = Some(if wanted { port } else { other(port) });
                println!("USB hub {}", if wanted { "attached" } else { "detached" });
            }
            return self.settle();
        }
        if let Some((port, since)) = self.moving {
            if since.elapsed() < if wanted { ATTACH } else { DETACH } {
                return Ok(());
            }
            // The hub did not follow, so this was the port it already had.
            self.port = Some(if wanted { other(port) } else { port });
            self.moving = None;
        }
        if self.moves == PORTS.len() {
            println!("USB hub follows neither port");
            return self.settle();
        }
        let target = match self.port {
            Some(port) if wanted => port,
            Some(port) => other(port),
            None => match self.monitor.get(KVM)? {
                port if PORTS.contains(&port) => other(port),
                _ => PORTS[0],
            },
        };
        self.monitor.set(KVM, target)?;
        self.moving = Some((target, Instant::now()));
        self.moves += 1;
        Ok(())
    }

    fn run(mut self) -> Result<()> {
        let mut answered = Instant::now();
        loop {
            match self.step() {
                Ok(()) => {
                    answered = Instant::now();
                    // Someone who types here has not left. The monitor's own buttons do not
                    // count as input.
                    if self.settled
                        && self.selected.is_some_and(|input| self.is_local(input))
                        && attached()?
                    {
                        self.idle.wait();
                    }
                }
                Err(error) if answered.elapsed() > SILENCE => return Err(error),
                Err(_) => {}
            }
            thread::sleep(POLL);
        }
    }
}

fn follow(options: &Options, idle: &Idle) -> Result<()> {
    let location = ddc::locate(options.monitor.as_deref())?;
    let local = match options.local_input {
        Some(input) => vec![input],
        // `card1-DP-1`: the number counts the graphics card's ports, not the monitor's.
        None if location.connector.contains("-DP-") => DISPLAYPORT.to_vec(),
        None => {
            return Err(format!(
                "cannot tell which input {} uses; name it with --local-input",
                location.connector
            )
            .into());
        }
    };
    let mut monitor = Monitor::open(&location.bus)?;
    let mode = monitor.get(KVM)?;
    if !PORTS.contains(&mode) && mode != AUTOMATIC {
        return Err(format!("{} has no supported KVM", location.model).into());
    }
    println!("following {} on {}", location.model, location.connector);
    Follower {
        monitor,
        local,
        wake: options.wake.clone(),
        idle: idle.clone(),
        selected: None,
        settled: false,
        port: None,
        moving: None,
        moves: 0,
        ours: HashSet::new(),
    }
    .run()
}

fn run() -> Result<()> {
    let options = options()?;
    let (mut queue, mut watcher) = Watcher::connect()?;
    let idle = watcher.idle();
    thread::spawn(move || {
        let mut last = String::new();
        let mut delay = RETRY;
        loop {
            let started = Instant::now();
            if let Err(error) = follow(&options, &idle) {
                let message = error.to_string();
                if message != last {
                    eprintln!("{message}");
                    last = message;
                }
            }
            // Searching costs more than asking, so search less often for a monitor that stays off.
            if started.elapsed() > RETRY_LIMIT {
                delay = RETRY;
            }
            thread::sleep(delay);
            delay = (delay * 2).min(RETRY_LIMIT);
        }
    });
    loop {
        queue.blocking_dispatch(&mut watcher)?;
    }
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}
