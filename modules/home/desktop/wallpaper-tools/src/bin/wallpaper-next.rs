//! Apply local wallpaper assets through awww and the motion service.
use desktop_wallpaper_tools::gallery_asset;
use fs2::FileExt;
use rand::seq::SliceRandom;
use serde_json::Value;
use std::{
    error::Error,
    ffi::{OsStr, OsString},
    fs::{self, OpenOptions},
    io::{ErrorKind, Write},
    os::unix::{
        ffi::{OsStrExt, OsStringExt},
        fs::{DirBuilderExt, OpenOptionsExt},
        process::CommandExt,
    },
    path::{Path, PathBuf},
    time::{Duration, Instant},
};
use tokio::process::Command;

type Result<T> = std::result::Result<T, Box<dyn Error>>;

#[derive(PartialEq, Eq)]
enum Scene {
    Rotate,
    Aerial(String),
    Loop(String),
    Still(String),
}

impl Scene {
    fn parse(value: &OsStr) -> Result<Self> {
        match value.to_str() {
            Some("rotate") => Ok(Self::Rotate),
            value => match value.and_then(|value| value.split_once(':')) {
                Some(("aerial", id)) => Ok(Self::Aerial(id.into())),
                Some(("loop", id)) => Ok(Self::Loop(id.into())),
                Some(("still", id)) => Ok(Self::Still(id.into())),
                _ => Err(
                    "choose a wallpaper scene: rotate, aerial:<id>, loop:<id>, or still:<id>"
                        .into(),
                ),
            },
        }
    }

    fn name(&self) -> String {
        match self {
            Self::Rotate => "rotate".into(),
            Self::Aerial(id) => format!("aerial:{id}"),
            Self::Loop(id) => format!("loop:{id}"),
            Self::Still(id) => format!("still:{id}"),
        }
    }

    fn motion_id(&self) -> Option<&str> {
        match self {
            Self::Aerial(id) | Self::Loop(id) => Some(id),
            Self::Rotate | Self::Still(_) => None,
        }
    }
}

struct Controller {
    policy: Value,
    directory: PathBuf,
    state: PathBuf,
    deadline: Instant,
}

fn read_optional(path: &Path) -> Result<Option<Vec<u8>>> {
    match fs::read(path) {
        Ok(data) => Ok(Some(data)),
        Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
        Err(error) => Err(error.into()),
    }
}

impl Controller {
    fn text(&self, key: &str) -> Result<&str> {
        self.policy[key]
            .as_str()
            .ok_or_else(|| format!("missing {key}").into())
    }

    async fn command(
        &self,
        mut command: Command,
        input: Option<&[u8]>,
    ) -> Result<std::process::Output> {
        Ok(nix_conf_process::run(
            &mut command,
            input,
            self.deadline.saturating_duration_since(Instant::now()),
        )
        .await?)
    }

    fn write_state(&self, name: &str, value: &[u8]) -> Result<()> {
        let mut file = tempfile::NamedTempFile::new_in(&self.state)?;
        file.write_all(value)?;
        writeln!(file)?;
        file.as_file().sync_all()?;
        file.persist(self.state.join(name))?;
        Ok(())
    }

    fn scene(&self) -> Result<Scene> {
        let Some(value) = read_optional(&self.state.join("scene"))? else {
            return Ok(Scene::Rotate);
        };
        let value = value.strip_suffix(b"\n").unwrap_or(&value);
        let scene = match Scene::parse(OsStr::from_bytes(value)) {
            Ok(scene) => scene,
            Err(error) => {
                eprintln!("ignoring saved wallpaper scene: {error}");
                return Ok(Scene::Rotate);
            }
        };
        match &scene {
            Scene::Aerial(id) | Scene::Loop(id) if self.motion_path(id, "poster.png").is_err() => {
                Ok(Scene::Rotate)
            }
            Scene::Still(id) if self.still(id).is_none() => Ok(Scene::Rotate),
            _ => Ok(scene),
        }
    }

    fn still(&self, id: &str) -> Option<PathBuf> {
        gallery_asset(&self.state, id, "still.jpg").filter(|file| file.is_file())
    }

    fn motion_path(&self, id: &str, file: &str) -> Result<PathBuf> {
        gallery_asset(&self.state, id, file)
            .filter(|file| !self.policy["motion"].is_null() && file.is_file())
            .ok_or_else(|| format!("unavailable wallpaper motion scene: {id}").into())
    }

    async fn motion_service(&self, start: bool) -> Result<()> {
        let mut systemctl = Command::new("systemctl");
        systemctl.arg("--user");
        if start {
            // Restore also runs during awww startup. The video unit is ordered after it.
            systemctl.args(["--no-block", "start"]);
        } else {
            systemctl.arg("stop");
        }
        systemctl.arg("desktop-wallpaper-motion.service");
        let output = self.command(systemctl, None).await?;
        if !output.status.success() {
            return Err(format!(
                "wallpaper motion service: {}",
                String::from_utf8_lossy(&output.stderr)
            )
            .into());
        }
        Ok(())
    }

    fn play(&self) -> Result<()> {
        let scene = self.scene()?;
        let (id, key, mut options) = match &scene {
            Scene::Rotate | Scene::Still(_) => return Ok(()),
            Scene::Aerial(id) => (id, "unlock.mp4", vec!["loop-file=no"]),
            Scene::Loop(id) => (id, "loop.mp4", vec!["loop-file=inf"]),
        };
        options.extend([
            "no-config",
            "no-audio",
            "stop-screensaver=no",
            "hwdec=auto-safe",
            "profile=fast",
            "panscan=1",
        ]);
        // The still is on the background layer. The video covers it on the bottom
        // layer and disappears at EOF or on lock, below normal desktop windows.
        let mut command = std::process::Command::new("mpvpaper");
        if matches!(&scene, Scene::Loop(_)) {
            command.args(["--auto-pause", "--auto-mode", "FULL"]);
        }
        command.args(["--layer", "bottom", "--mpv-options", &options.join(" ")]);
        let outputs = self.policy["motion"]["outputs"]
            .as_str()
            .ok_or("missing motion outputs")?;
        command.arg(outputs).arg(self.motion_path(id, key)?);
        Err(command.exec().into())
    }

    async fn filter(&self, paths: &[PathBuf]) -> Result<Vec<PathBuf>> {
        if paths.is_empty() {
            return Ok(Vec::new());
        }
        let mut input = Vec::new();
        for path in paths {
            input.extend_from_slice(path.as_os_str().as_bytes());
            input.push(0);
        }
        let mut filter = Command::new(self.text("policyCommand")?);
        filter.args(["filter", "--null"]);
        let output = self.command(filter, Some(&input)).await?;
        if !output.status.success() {
            return Err("wallpaper policy rejected preferences".into());
        }
        Ok(output
            .stdout
            .split(|byte| *byte == 0)
            .filter(|part| !part.is_empty())
            .map(|part| PathBuf::from(OsString::from_vec(part.to_vec())))
            .collect())
    }

    async fn fits(&self, path: &Path) -> Result<bool> {
        let mut identify = Command::new("magick");
        identify
            .args([
                "identify",
                "-ping",
                "-format",
                "%w %h %[orientation]\n",
                "--",
            ])
            .arg(path);
        let output = self.command(identify, None).await?;
        if !output.status.success() {
            return Ok(false);
        }
        let result = String::from_utf8(output.stdout)?;
        let parts: Vec<_> = result.trim_end_matches('\n').split(' ').collect();
        let [width, height, orientation] = parts.as_slice() else {
            return Ok(false);
        };
        let (Ok(mut width), Ok(mut height)) = (width.parse::<u64>(), height.parse::<u64>()) else {
            return Ok(false);
        };
        if ["LeftTop", "RightTop", "RightBottom", "LeftBottom"].contains(orientation) {
            std::mem::swap(&mut width, &mut height);
        }
        let number = |key: &str| -> Result<u128> {
            self.policy[key]
                .as_u64()
                .map(u128::from)
                .ok_or_else(|| format!("invalid {key}").into())
        };
        let (width, height) = (u128::from(width), u128::from(height));
        Ok(width >= number("width")?
            && height >= number("height")?
            && width * 1000 >= height * number("minAspectRatioScaled")?
            && width * 1000 <= height * number("maxAspectRatioScaled")?)
    }

    async fn display(&self, path: Option<&Path>, fade: bool) -> Result<()> {
        let mut display = Command::new("awww");
        display.arg("img");
        let outputs = self.text("outputs")?;
        if !outputs.is_empty() {
            display.args(["--outputs", outputs]);
        }
        display.args([
            "--transition-type",
            if fade {
                self.text("transition")?
            } else {
                "none"
            },
        ]);
        if fade {
            display.args([
                "--transition-duration",
                self.text("transitionDuration")?,
                "--transition-fps",
                self.text("transitionFps")?,
            ]);
        }
        if let Some(path) = path {
            display
                .args(["--resize", "crop", "--filter", "Lanczos3"])
                .arg(path);
        } else {
            display.arg("0x000000");
        }
        let output = self.command(display, None).await?;
        if !output.status.success() {
            return Err(format!(
                "wallpaper display failed: {}",
                String::from_utf8_lossy(&output.stderr)
            )
            .into());
        }
        Ok(())
    }

    async fn wait_for_output(&self, reconnect: Option<&str>) -> Result<bool> {
        let outputs = self.text("outputs")?;
        if reconnect.is_some_and(|name| {
            !outputs.is_empty() && !outputs.split(',').any(|output| output == name)
        }) {
            return Ok(false);
        }
        // Awww reports IPC readiness before it knows each Wayland output and
        // offers no notification for this state. Retry only an empty snapshot.
        let until = self.deadline.min(Instant::now() + Duration::from_secs(4));
        let mut delay = Duration::from_millis(40);
        loop {
            let mut query = Command::new("awww");
            query.args(["query", "--json"]);
            let result = nix_conf_process::run(
                &mut query,
                None,
                until.saturating_duration_since(Instant::now()),
            )
            .await?;
            if !result.status.success() {
                return Err(format!(
                    "wallpaper output query failed: {}",
                    String::from_utf8_lossy(&result.stderr)
                )
                .into());
            }
            if !result.stdout.is_empty() {
                let snapshot: Value = serde_json::from_slice(&result.stdout)?;
                let available = snapshot
                    .as_object()
                    .into_iter()
                    .flat_map(|namespaces| namespaces.values())
                    .filter_map(Value::as_array)
                    .flatten()
                    .filter_map(|output| output["name"].as_str());
                if available.into_iter().any(|name| match reconnect {
                    Some(expected) => name == expected,
                    None => outputs.is_empty() || outputs.split(',').any(|output| output == name),
                }) {
                    return Ok(true);
                }
            }
            let remaining = until.saturating_duration_since(Instant::now());
            if remaining <= delay {
                return Ok(false);
            }
            tokio::time::sleep(delay).await;
            delay = (delay * 2).min(Duration::from_millis(400));
        }
    }

    async fn apply_still(&self, restore: bool) -> Result<()> {
        let current = read_optional(&self.state.join("current"))?
            .map(|mut bytes| {
                if bytes.last() == Some(&b'\n') {
                    bytes.pop();
                }
                PathBuf::from(OsString::from_vec(bytes))
            })
            .filter(|path| path.parent() == Some(self.directory.as_path()));
        if restore && self.select(current.as_slice(), false).await? {
            return Ok(());
        }
        let mut paths = Vec::new();
        for entry in fs::read_dir(&self.directory)? {
            let entry = entry?;
            if entry.file_type()?.is_file()
                && entry
                    .path()
                    .extension()
                    .and_then(OsStr::to_str)
                    .is_some_and(|extension| {
                        [
                            "avif", "bmp", "gif", "jpeg", "jpg", "jxl", "png", "tif", "tiff",
                            "webp",
                        ]
                        .contains(&extension.to_ascii_lowercase().as_str())
                    })
            {
                paths.push(entry.path());
            }
        }
        paths.shuffle(&mut rand::rng());
        if let Some(current) = current {
            // A one-image collection remains usable without immediately repeating
            // the last wallpaper when other choices are available.
            paths.retain(|path| path != &current);
            paths.push(current);
        }
        if !self.select(&paths, !restore).await? {
            self.display(None, false).await?;
            match fs::remove_file(self.state.join("current")) {
                Ok(()) => (),
                Err(error) if error.kind() == ErrorKind::NotFound => (),
                Err(error) => return Err(error.into()),
            }
        }
        Ok(())
    }

    async fn select(&self, candidates: &[PathBuf], fade: bool) -> Result<bool> {
        for path in self.filter(candidates).await? {
            if path.is_file() && self.fits(&path).await? {
                match self.display(Some(&path), fade).await {
                    // A fetcher may prune a candidate between inspection and display.
                    Err(_) if !path.exists() => continue,
                    result => result?,
                }
                self.write_state("current", path.as_os_str().as_bytes())?;
                return Ok(true);
            }
        }
        Ok(false)
    }

    async fn apply_scene(&self, scene: &Scene) -> Result<()> {
        match scene {
            Scene::Rotate => self.apply_still(true).await,
            Scene::Still(id) => {
                self.display(
                    Some(&self.still(id).ok_or("unknown downloaded wallpaper")?),
                    false,
                )
                .await
            }
            Scene::Aerial(id) | Scene::Loop(id) => {
                self.display(Some(&self.motion_path(id, "poster.png")?), false)
                    .await
            }
        }
    }
}

async fn run() -> Result<()> {
    let mut args = std::env::args_os().skip(1);
    let policy: Value = serde_json::from_slice(&fs::read(args.next().ok_or("policy required")?)?)?;
    let args: Vec<_> = args.collect();
    let restore = args
        .first()
        .is_some_and(|command| command == "restore" || command == "reapply");
    let directory = PathBuf::from(policy["directory"].as_str().ok_or("missing directory")?);
    let state = PathBuf::from(policy["state"].as_str().ok_or("missing state")?);
    let controller = Controller {
        policy,
        directory,
        state,
        deadline: Instant::now() + Duration::from_secs(if restore { 20 } else { 120 }),
    };
    if args.as_slice() == ["play"] {
        return controller.play();
    }
    if args.as_slice() == ["scene"] {
        println!("{}", controller.scene()?.name());
        return Ok(());
    }
    fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(&controller.state)?;
    let lock = OpenOptions::new()
        .append(true)
        .create(true)
        .mode(0o600)
        .open(controller.state.join("render.lock"))?;
    lock.lock_exclusive()?;
    match args.as_slice() {
        [] => {
            if controller.scene()? == Scene::Rotate {
                controller.apply_still(false).await?;
            }
        }
        [command] if command == "restore" => {
            if !controller.wait_for_output(None).await? {
                return Ok(());
            }
            let scene = controller.scene()?;
            controller.apply_scene(&scene).await?;
            if matches!(scene, Scene::Loop(_)) {
                controller.motion_service(true).await?;
            }
        }
        [command, output] if command == "reapply" => {
            let name = output.to_str().ok_or("invalid display name")?;
            if controller.wait_for_output(Some(name)).await? {
                let scene = controller.scene()?;
                controller.apply_scene(&scene).await?;
                // If the continuous scene could not start without this output,
                // the service can resume it now, subject to the lock check.
                if matches!(scene, Scene::Loop(_)) {
                    controller.motion_service(true).await?;
                }
            }
        }
        [command, selection] if command == "scene" => {
            let scene = Scene::parse(selection)?;
            let has_motion = !controller.policy["motion"].is_null();
            let motion_id = scene.motion_id();
            if let Some(id) = motion_id {
                controller.motion_path(id, "poster.png")?;
            }
            if matches!(&scene, Scene::Still(id) if controller.still(id).is_none()) {
                return Err("unknown downloaded wallpaper".into());
            }
            let previous = controller.scene()?;
            if has_motion {
                controller.motion_service(false).await?;
            }
            let applied = async {
                controller.apply_scene(&scene).await?;
                controller.write_state("scene", scene.name().as_bytes())
            }
            .await;
            if let Err(error) = applied {
                match controller.apply_scene(&previous).await {
                    Ok(()) if matches!(previous, Scene::Loop(_)) => {
                        if let Err(restart) = controller.motion_service(true).await {
                            eprintln!("wallpaper rollback: {restart}");
                        }
                    }
                    Err(rollback) => eprintln!("wallpaper rollback: {rollback}"),
                    Ok(()) => (),
                }
                return Err(error);
            }
            if motion_id.is_some() {
                controller.motion_service(true).await?;
            }
        }
        _ => {
            return Err(
                "usage: desktop-wallpaper-next [scene [rotate|aerial:<id>|loop:<id>|still:<id>]]"
                    .into(),
            );
        }
    }
    Ok(())
}

#[tokio::main(flavor = "current_thread")]
async fn main() -> std::process::ExitCode {
    match run().await {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("wallpaper: {error}");
            std::process::ExitCode::FAILURE
        }
    }
}
