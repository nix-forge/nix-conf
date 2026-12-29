use super::{Gallery, Result};
use serde_json::Value;
use std::{fs, path::Path};
use tokio::process::Command;

const END_BLEND: f64 = 1.5;
const MAX_SHOT: f64 = 18.0;

fn decoder(command: &mut Command) -> &mut Command {
    command.args(["-threads", "2", "-protocol_whitelist", "file"])
}

fn ffmpeg() -> Command {
    let mut command = Command::new("ffmpeg");
    command.args([
        "-nostdin",
        "-v",
        "error",
        "-filter_threads",
        "2",
        "-filter_complex_threads",
        "2",
    ]);
    command
}

fn encoder(command: &mut Command) -> &mut Command {
    command.args([
        "-an",
        "-map_metadata",
        "-1",
        "-c:v",
        "libx264",
        "-preset",
        "fast",
        "-crf",
        "19",
        "-maxrate",
        "24M",
        "-bufsize",
        "48M",
        "-pix_fmt",
        "yuv420p",
        "-threads",
        "4",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-colorspace",
        "bt709",
        "-movflags",
        "+faststart",
    ])
}

async fn uninterrupted_shot(
    gallery: &Gallery,
    original: &Path,
    duration: f64,
) -> Result<(f64, f64)> {
    let mut command = ffmpeg();
    let observed = (duration - 0.30).min(60.0);
    let out = gallery.checked(decoder(&mut command).args(["-t", &observed.to_string(), "-i"]).arg(original).args([
        "-an", "-vf",
        "fps=8,scale=320:-2,select='gt(scene,0.27)',metadata=print:key=lavfi.scene_score:file=-",
        "-f", "null", "-",
    ])).await?;
    let timings = String::from_utf8_lossy(&out.stdout);
    let cuts = timings.lines().filter_map(|line| {
        let (_, value) = line.split_once("pts_time:")?;
        value
            .trim()
            .parse::<f64>()
            .ok()
            .filter(|time| *time > 0.4 && *time < observed)
    });
    let mut last = 0.4;
    let mut best = (0.0, 0.0);
    for cut in cuts.chain(std::iter::once(observed)) {
        let length = (cut - last - 0.35_f64).min(MAX_SHOT);
        if length > best.1 {
            best = (last, length);
        }
        if length == MAX_SHOT {
            break;
        }
        last = cut + 0.35;
    }
    if best.1 < 8.5 {
        return Err("This source has no long enough continuous shot near the start".into());
    }
    Ok(best)
}

pub(super) async fn prepare(
    gallery: &Gallery,
    original: &Path,
    build: &Path,
    scratch: &Path,
) -> Result<()> {
    let probe = gallery
        .checked(
            Command::new("ffprobe")
                .args([
                    "-v",
                    "error",
                    "-protocol_whitelist",
                    "file",
                    "-select_streams",
                    "v:0",
                    "-show_entries",
                    "stream=width,height,avg_frame_rate,color_space,color_transfer:format=duration",
                    "-of",
                    "json",
                ])
                .arg(original),
        )
        .await?;
    let info: Value = serde_json::from_slice(&probe.stdout)?;
    let stream = &info["streams"][0];
    let (width, height) = (
        stream["width"].as_u64().unwrap_or_default(),
        stream["height"].as_u64().unwrap_or_default(),
    );
    if !(3840..=4096).contains(&width)
        || !(2160..=2304).contains(&height)
        || !matches!(
            stream["color_space"].as_str(),
            None | Some("bt709" | "unknown")
        )
        || !matches!(
            stream["color_transfer"].as_str(),
            None | Some("bt709" | "unknown")
        )
    {
        return Err("Motion wallpapers require native 4K SDR footage".into());
    }
    let duration = info["format"]["duration"]
        .as_str()
        .ok_or("Missing video duration")?
        .parse::<f64>()?;
    if !(10.0..=400.5).contains(&duration) {
        return Err("Invalid Commons video duration".into());
    }
    let fps = stream["avg_frame_rate"]
        .as_str()
        .and_then(|rate| {
            let (num, den) = rate.split_once('/')?;
            let ratio = f64::from(num.parse::<u32>().ok()?) / f64::from(den.parse::<u32>().ok()?);
            (20.0..=30.0).contains(&ratio).then_some(rate)
        })
        .unwrap_or("30");
    let filter = format!("fps={fps},crop=3840:2160,setsar=1");
    let (start, length) = uninterrupted_shot(gallery, original, duration).await?;
    let body_start = start + END_BLEND;
    let body_length = length - 2.0 * END_BLEND;
    let tail_start = body_start + body_length;
    let clip = build.join("unlock.mp4");
    for (position, duration, destination) in [
        (start, 8.0, clip.clone()),
        (body_start, body_length, scratch.join("body.mp4")),
    ] {
        let mut command = ffmpeg();
        decoder(&mut command)
            .args(["-ss", &position.to_string(), "-i"])
            .arg(original)
            .args(["-t", &duration.to_string(), "-map", "0:v:0", "-vf", &filter]);
        gallery
            .checked(encoder(&mut command).arg(destination))
            .await?;
    }
    let mut blend = ffmpeg();
    for position in [tail_start, start] {
        decoder(&mut blend)
            .args(["-ss", &position.to_string(), "-i"])
            .arg(original);
    }
    blend.args([
        "-filter_complex", &format!("[0:v]{filter}[tail];[1:v]{filter}[lead];[tail][lead]xfade=transition=fade:duration={END_BLEND}:offset=0[blend]"),
        "-t", &END_BLEND.to_string(), "-map", "[blend]",
    ]);
    gallery
        .checked(encoder(&mut blend).arg(scratch.join("blend.mp4")))
        .await?;
    let list = scratch.join("loop.concat");
    fs::write(&list, "file 'body.mp4'\nfile 'blend.mp4'\n")?;
    gallery
        .checked(
            ffmpeg()
                .args(["-f", "concat", "-i"])
                .arg(list)
                .args(["-map", "0:v:0", "-c", "copy", "-movflags", "+faststart"])
                .arg(build.join("loop.mp4")),
        )
        .await?;
    gallery
        .checked(
            decoder(&mut ffmpeg())
                .args(["-sseof", "-0.5", "-i"])
                .arg(clip)
                .args([
                    "-map",
                    "0:v:0",
                    "-vf",
                    "scale=in_color_matrix=bt709:out_range=full,format=rgb24",
                    "-update",
                    "1",
                ])
                .arg(build.join("poster.png")),
        )
        .await?;
    Ok(())
}
