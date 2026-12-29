#![no_main]

use helium_crx_to_zip::convert;
use libfuzzer_sys::fuzz_target;
use std::{fs, io::ErrorKind};
use tempfile::TempDir;

const MAGIC: &[u8; 4] = b"Cr24";
const MAX_INPUT_SIZE: usize = 64 * 1024;
const METADATA_SIZE: usize = 32;

thread_local! {
    static DIRECTORY: TempDir = tempfile::tempdir().expect("create CRX fixture directory");
}

fn expected_payload(raw: &[u8]) -> Option<&[u8]> {
    let header = raw.strip_prefix(MAGIC)?;
    let word = |start| {
        let bytes = header.get(start..start + 4)?.try_into().ok()?;
        Some(u64::from(u32::from_le_bytes(bytes)))
    };
    let offset = match word(0)? {
        2 => 16 + word(4)? + word(8)?,
        3 => 12 + word(4)?,
        _ => return None,
    };
    raw.get(usize::try_from(offset).ok()?..)
        .filter(|payload| !payload.is_empty())
}

fn check(directory: &TempDir, raw: &[u8]) {
    let source = directory.path().join("input.crx");
    let target = directory.path().join("output.zip");
    match fs::remove_file(&target) {
        Ok(()) => {}
        Err(error) if error.kind() == ErrorKind::NotFound => {}
        Err(error) => panic!("remove previous CRX output: {error}"),
    }
    fs::write(&source, raw).expect("write CRX fixture");

    let result = convert(&source, &target);
    if let Some(expected) = expected_payload(raw) {
        result.expect("extract valid CRX payload");
        assert_eq!(fs::read(&target).expect("read extracted payload"), expected);
    } else {
        assert!(result.is_err());
        assert!(!target.exists());
    }
    assert_eq!(fs::read(&source).expect("read original fixture"), raw);
}

fuzz_target!(|data: &[u8]| {
    if data.len() > MAX_INPUT_SIZE {
        return;
    }
    DIRECTORY.with(|directory| {
        check(directory, data);

        let metadata_size = data.len().min(METADATA_SIZE);
        let version: u32 = if data.first().copied().unwrap_or(0) < 0x80 {
            2
        } else {
            3
        };
        let mut wrapped = MAGIC.to_vec();
        wrapped.extend(version.to_le_bytes());
        wrapped.extend(
            u32::try_from(metadata_size)
                .expect("bounded metadata")
                .to_le_bytes(),
        );
        if version == 2 {
            wrapped.extend(0_u32.to_le_bytes());
        }
        wrapped.extend(data);
        if data.len() == metadata_size {
            wrapped.push(0);
        }
        check(directory, &wrapped);
    });
});
