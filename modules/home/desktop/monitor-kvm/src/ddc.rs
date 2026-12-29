//! DDC/CI access to one monitor.
//!
//! `ddcutil` finds the monitor, because NVIDIA's driver does not link a connector to its I2C
//! bus. The repeated reads go to the bus directly: each `ddcutil` run probes the display again
//! and costs several times the processor time of the read itself.
use crate::Result;
use std::{
    fs::{File, OpenOptions},
    io::{Read, Write},
    process::Command,
    thread::sleep,
    time::Duration,
};

const DISPLAY_ADDRESS: usize = 0x37;
const I2C_SLAVE: rustix::ioctl::Opcode = 0x0703;
/// Time the monitor needs between two messages.
const SETTLE: Duration = Duration::from_millis(50);
const TRIES: u32 = 4;

pub struct Location {
    pub bus: String,
    /// DRM connector, such as `card1-DP-1`.
    pub connector: String,
    pub model: String,
}

pub struct Monitor {
    bus: File,
}

fn checksum(seed: u8, bytes: &[u8]) -> u8 {
    bytes.iter().fold(seed, |sum, byte| sum ^ byte)
}

/// Find the only monitor, or the only one of `model`.
pub fn locate(model: Option<&str>) -> Result<Location> {
    let output = Command::new("ddcutil")
        .args(["detect", "--brief"])
        .output()?;
    let text = String::from_utf8_lossy(&output.stdout);
    let mut found: Vec<Location> = Vec::new();
    // Entries that do not answer DDC/CI are headed "Invalid display".
    for entry in text
        .split("\n\n")
        .filter(|entry| entry.trim_start().starts_with("Display "))
    {
        let field = |name: &str| {
            entry
                .lines()
                .find_map(|line| line.trim().strip_prefix(name))
                .map(|value| value.trim().to_owned())
        };
        if let (Some(bus), Some(connector), Some(monitor)) = (
            field("I2C bus:"),
            field("DRM connector:"),
            field("Monitor:"),
        ) {
            // Manufacturer, model and serial number.
            let name = monitor.split(':').nth(1).unwrap_or_default();
            if model.is_none_or(|wanted| wanted == name) {
                found.push(Location {
                    bus,
                    connector,
                    model: name.to_owned(),
                });
            }
        }
    }
    if found.len() > 1 {
        return Err("several monitors match; name one with --monitor".into());
    }
    found.pop().ok_or_else(|| "no matching monitor".into())
}

impl Monitor {
    #[allow(unsafe_code, reason = "selecting the I2C peer has no safe wrapper")]
    pub fn open(path: &str) -> Result<Self> {
        let bus = OpenOptions::new().read(true).write(true).open(path)?;
        // SAFETY: I2C_SLAVE takes the peer address by value and changes only this descriptor.
        unsafe {
            let select = rustix::ioctl::IntegerSetter::<I2C_SLAVE>::new_usize(DISPLAY_ADDRESS);
            rustix::ioctl::ioctl(&bus, select)?;
        }
        Ok(Self { bus })
    }

    fn send(&mut self, payload: &[u8]) -> Result<()> {
        let mut message = vec![0x51, 0x80 | u8::try_from(payload.len())?];
        message.extend_from_slice(payload);
        message.push(checksum(0x6e, &message));
        self.bus.write_all(&message)?;
        sleep(SETTLE);
        Ok(())
    }

    fn request(&mut self, code: u8) -> Result<u8> {
        self.send(&[0x01, code])?;
        let mut reply = [0; 11];
        self.bus.read_exact(&mut reply)?;
        let valid = reply[..3] == [0x6e, 0x88, 0x02]
            && reply[3] == 0
            && reply[4] == code
            && checksum(0x50, &reply) == 0;
        if valid {
            Ok(reply[9])
        } else {
            Err("invalid reply".into())
        }
    }

    /// Hold the lock that `ddcutil` also takes, so that a brightness change cannot split a
    /// request from its reply.
    fn locked<T>(&mut self, action: impl FnOnce(&mut Self) -> Result<T>) -> Result<T> {
        self.bus.lock()?;
        let result = action(self);
        self.bus.unlock()?;
        result
    }

    /// Read the low byte of a feature. Monitors skip replies now and then.
    pub fn get(&mut self, code: u8) -> Result<u8> {
        self.locked(|monitor| {
            let mut result = monitor.request(code);
            for _ in 1..TRIES {
                if result.is_ok() {
                    break;
                }
                sleep(SETTLE);
                result = monitor.request(code);
            }
            result.map_err(|error| format!("cannot read feature {code:02X}: {error}").into())
        })
    }

    pub fn set(&mut self, code: u8, value: u8) -> Result<()> {
        self.locked(|monitor| monitor.send(&[0x03, code, 0, value]))
    }
}
