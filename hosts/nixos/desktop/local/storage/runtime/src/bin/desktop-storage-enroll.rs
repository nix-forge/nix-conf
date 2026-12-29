//! Explicit physical-console enrollment; never replaces a key or recovery slot.
use desktop_storage_runtime::{Result, read};
use serde_json::Value;
use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{Read, Write},
    os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt},
    path::Path,
    process::{Command, ExitCode},
};
const ROOT: &str = "/dev/disk/by-partlabel/NIXOS-CRYPTROOT";
const KEY_BYTES: usize = 64;
fn success(program: &str, args: &[&str]) -> Result<()> {
    if !Command::new(program).args(args).status()?.success() {
        return Err(format!("{program} did not complete successfully").into());
    }
    Ok(())
}
fn capture(program: &str, args: &[&str]) -> Result<Vec<u8>> {
    let output = Command::new(program).args(args).output()?;
    if !output.status.success() {
        return Err(format!("{program} did not complete successfully").into());
    }
    Ok(output.stdout)
}
fn luks(device: &str) -> Result<()> {
    success("cryptsetup", &["isLuks", "--type", "luks2", device])
}
fn protected_directory(path: &Path) -> Result<()> {
    fs::create_dir_all(path)?;
    fs::set_permissions(path, fs::Permissions::from_mode(0o700))?;
    Ok(())
}
fn metadata(device: &str) -> Result<Value> {
    Ok(serde_json::from_slice(&capture(
        "cryptsetup",
        &["luksDump", "--dump-json-metadata", device],
    )?)?)
}
fn opens(device: &str, path: &str, slot: Option<&str>) -> Result<bool> {
    let mut command = Command::new("cryptsetup");
    command.args(["open", "--test-passphrase", "--key-file", path]);
    if let Some(slot) = slot {
        command.args(["--key-slot", slot]);
    }
    Ok(command.arg(device).status()?.success())
}
fn slots(value: &Value) -> Result<&serde_json::Map<String, Value>> {
    value["keyslots"]
        .as_object()
        .ok_or_else(|| "LUKS metadata has no keyslots".into())
}
/// Add a slot for the keyfile that unlocks quickly and is tried first.
///
/// Key stretching protects guessable passphrases. It adds nothing to a random
/// 512-bit key, so this slot uses the PBKDF2 minimum, as systemd-cryptenroll
/// does for its generated keys. Other slots stay unchanged: converting one in
/// place can lose it if the write fails.
fn enroll_fast_slot(device: &str, path: &str) -> Result<()> {
    let before = metadata(device)?;
    let before = slots(&before)?;
    for (slot, value) in before {
        if value["kdf"]["type"] == "pbkdf2"
            && value["priority"] == 2
            && opens(device, path, Some(slot))?
        {
            println!("Slot {slot} already unlocks quickly with this key.");
            return Ok(());
        }
    }
    let mut add = vec![
        "luksAddKey",
        "--batch-mode",
        "--pbkdf",
        "pbkdf2",
        "--pbkdf-force-iterations",
        "1000",
    ];
    if opens(device, path, None)? {
        add.extend(["--key-file", path]);
    } else {
        println!("Enter the existing volume recovery passphrase when cryptsetup asks.");
    }
    add.extend([device, path]);
    success("cryptsetup", &add)?;
    let after = metadata(device)?;
    let after = slots(&after)?;
    let added: Vec<_> = after.keys().filter(|s| !before.contains_key(*s)).collect();
    let [slot] = added[..] else {
        return Err("expected exactly one new keyslot".into());
    };
    if before.iter().any(|(s, value)| after.get(s) != Some(value)) {
        return Err("an existing keyslot changed; compare it with the header backup".into());
    }
    if !opens(device, path, Some(slot))? {
        return Err(format!("new keyslot {slot} does not accept the key").into());
    }
    success(
        "cryptsetup",
        &["config", "--priority", "prefer", "--key-slot", slot, device],
    )?;
    println!("Slot {slot} now unlocks with this key and is tried first.");
    Ok(())
}
fn key(device: &str, path: &str) -> Result<()> {
    luks(device)?;
    let path = Path::new(path);
    protected_directory(path.parent().ok_or("keyfile has no parent")?)?;
    match OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(path)
    {
        Ok(mut file) => {
            let mut data = [0; KEY_BYTES];
            File::open("/dev/urandom")?.read_exact(&mut data)?;
            file.write_all(&data)?;
            file.sync_all()?;
        }
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => (),
        Err(e) => return Err(e.into()),
    }
    let file = OpenOptions::new()
        .read(true)
        .custom_flags(rustix::fs::OFlags::NOFOLLOW.bits() as i32)
        .open(path)?;
    let metadata = file.metadata()?;
    if !metadata.is_file()
        || metadata.uid() != 0
        || metadata.mode() & 0o7777 != 0o600
        || metadata.nlink() != 1
    {
        return Err("key must be a root-owned single-link regular file with mode 0600".into());
    }
    if metadata.len() != KEY_BYTES as u64 {
        return Err(format!("key must be the {KEY_BYTES} random bytes this tool generates").into());
    }
    enroll_fast_slot(device, path.to_str().ok_or("keyfile path is not UTF-8")?)
}
fn has_token(value: &Value, require_pin: bool) -> bool {
    value["tokens"].as_object().is_some_and(|tokens| {
        tokens.values().any(|token| {
            token["type"] == "systemd-tpm2" && (!require_pin || token["tpm2-pin"] == true)
        })
    })
}
fn string<'a>(policy: &'a Value, field: &str) -> Result<&'a str> {
    policy[field]
        .as_str()
        .ok_or_else(|| format!("missing enrollment policy {field}").into())
}
fn run() -> Result<()> {
    let args: Vec<_> = env::args().skip(1).collect();
    if !(1..=2).contains(&args.len()) {
        return Err(
            "usage: desktop-storage-enroll POLICY {data-key|homelab-key|tpm-pin|fido2|headers}"
                .into(),
        );
    }
    if !rustix::process::geteuid().is_root() {
        return Err("Run this command as root at the physical console.".into());
    }
    rustix::process::umask(rustix::fs::Mode::from_raw_mode(0o077));
    luks(ROOT)?;
    if !capture("findmnt", &["-n", "-o", "SOURCE", "/"])?.starts_with(b"/dev/mapper/cryptroot") {
        return Err("Boot the installed encrypted root before enrollment.".into());
    }
    let policy = read(&args[0])?;
    match args.get(1).map(String::as_str).unwrap_or("help") {
        "data-key" => key(
            "/dev/disk/by-partlabel/NIXOS-CRYPTDATA",
            string(&policy, "dataKeyFile")?,
        )?,
        "homelab-key" => key(
            "/dev/disk/by-partlabel/HOMELAB-CRYPT",
            string(&policy, "homelabKeyFile")?,
        )?,
        "tpm-pin" => {
            success(string(&policy, "secureBootCheck")?, &[])?;
            if policy["measuredBoot"] != true {
                return Err("Boot a generation with managed measured boot enabled first.".into());
            }
            let pcr_path = string(&policy, "pcrlockPolicy")?;
            let pcr = read(pcr_path)?;
            if pcr["pcrValues"]
                .as_array()
                .map(|a| a.iter().map(|v| v["pcr"].clone()).collect::<Vec<_>>())
                != Some(vec![Value::from(4)])
            {
                return Err(
                    "The managed policy must cover PCR 4 only; PCR 7 is bound directly.".into(),
                );
            }
            success(string(&policy, "pcrlockExecutable")?, &["is-supported"])?;
            if has_token(&metadata(ROOT)?, false) {
                return Err("A TPM token already exists. Review it and use the documented recovery procedure before replacing it.".into());
            }
            println!("First test the recovery passphrase. This does not alter its slot.");
            success("cryptsetup", &["open", "--test-passphrase", ROOT])?;
            success(
                "systemd-cryptenroll",
                &[
                    "--tpm2-device=auto",
                    "--tpm2-with-pin=yes",
                    "--tpm2-pcrs=7",
                    &format!("--tpm2-pcrlock={pcr_path}"),
                    ROOT,
                ],
            )?;
            if !has_token(&metadata(ROOT)?, true) {
                return Err("Enrollment did not produce a TPM token with PIN protection.".into());
            }
        }
        "fido2" => {
            success(string(&policy, "secureBootCheck")?, &[])?;
            println!(
                "Connect exactly one intended YubiKey. Repeat for the second key after testing the first."
            );
            success("cryptsetup", &["open", "--test-passphrase", ROOT])?;
            success(
                "systemd-cryptenroll",
                &[
                    "--fido2-device=auto",
                    "--fido2-with-client-pin=yes",
                    "--fido2-with-user-presence=yes",
                    ROOT,
                ],
            )?;
        }
        "headers" => {
            let root = Path::new("/var/lib/desktop-storage/recovery");
            protected_directory(root)?;
            let destination = tempfile::Builder::new()
                .prefix("headers.")
                .tempdir_in(root)?
                .keep();
            for (device, name) in [
                (ROOT, "root"),
                ("/dev/disk/by-partlabel/NIXOS-CRYPTDATA", "data"),
                ("/dev/disk/by-partlabel/HOMELAB-CRYPT", "homelab"),
            ] {
                if name == "homelab" && luks(device).is_err() {
                    continue;
                }
                success(
                    "cryptsetup",
                    &[
                        "luksHeaderBackup",
                        device,
                        "--header-backup-file",
                        destination
                            .join(format!("{name}.header"))
                            .to_str()
                            .ok_or("backup path is not UTF-8")?,
                    ],
                )?;
            }
            println!(
                "Header backups created in the protected recovery directory. Copy them to independent encrypted storage."
            );
        }
        _ => {
            println!(
                "Usage: desktop-storage-enroll {{data-key|homelab-key|tpm-pin|fido2|headers}}"
            );
            println!(
                "No command formats drives, resets a key, removes recovery slots, or changes firmware."
            );
        }
    }
    Ok(())
}
fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("desktop-storage-enroll: {error}");
            ExitCode::FAILURE
        }
    }
}
