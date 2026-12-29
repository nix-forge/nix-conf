//! Sync Commons collections, then prepare selected wallpapers for offline playback.
use desktop_wallpaper_tools::gallery_asset;
use fs2::FileExt;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::{
    collections::HashSet,
    error::Error,
    fs::{self, OpenOptions},
    io,
    os::unix::fs::{DirBuilderExt, OpenOptionsExt},
    path::{Path, PathBuf},
    process::Output,
    time::{Duration, Instant},
};
use tokio::process::Command;

#[path = "wallpaper-gallery/motion.rs"]
mod motion;

type Result<T> = std::result::Result<T, Box<dyn Error>>;
const COMMONS: &str = "https://commons.wikimedia.org/w/api.php";
const MEDIA_HOST: &str = "upload.wikimedia.org";
const PER_CATEGORY: usize = 30;
const CACHE_LIMIT: usize = 12;
const MAX_VIDEO_BYTES: u64 = 600 * 1024 * 1024;
const MAX_PHOTO_BYTES: u64 = 100 * 1024 * 1024;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Policy {
    state: PathBuf,
    policy_command: String,
    control: String,
    user_agent: String,
    licenses: Vec<String>,
    width: u32,
    height: u32,
    motion: bool,
    collections: Vec<Collection>,
}

#[derive(Deserialize)]
struct Collection {
    group: String,
    category: String,
    video: bool,
}

#[derive(Deserialize, Serialize)]
struct Entry {
    id: String,
    group: String,
    title: String,
    video: bool,
    url: String,
    source_page: String,
    sha1: String,
    size: u64,
    credit: String,
    license: String,
    license_url: String,
}

struct Gallery {
    policy: Policy,
    root: PathBuf,
    deadline: Instant,
}

fn on_commons(url: &str) -> bool {
    url::Url::parse(url).is_ok_and(|url| {
        url.scheme() == "https"
            && url.host_str() == Some(MEDIA_HOST)
            && url.port().is_none()
            && url.username().is_empty()
            && url.password().is_none()
            && url.path().starts_with("/wikipedia/commons/")
    })
}

fn label(value: &str) -> String {
    scraper::Html::parse_fragment(value)
        .root_element()
        .text()
        .flat_map(str::split_whitespace)
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .filter(|c| !c.is_control())
        .take(190)
        .collect()
}

impl Gallery {
    async fn command(&self, command: &mut Command, input: Option<&[u8]>) -> Result<Output> {
        Ok(nix_conf_process::run(
            command,
            input,
            self.deadline.saturating_duration_since(Instant::now()),
        )
        .await?)
    }

    async fn checked(&self, command: &mut Command) -> Result<Output> {
        let result = self.command(command, None).await?;
        if !result.status.success() {
            return Err(format!(
                "{}: {}",
                command.as_std().get_program().to_string_lossy(),
                String::from_utf8_lossy(&result.stderr).trim()
            )
            .into());
        }
        Ok(result)
    }

    async fn transfer(
        &self,
        url: &str,
        path: &Path,
        query: &[(String, String)],
        cap: u64,
    ) -> Result<()> {
        let mut curl = Command::new("curl");
        curl.args([
            "--disable",
            "--silent",
            "--show-error",
            "--fail",
            "--proto",
            "=https",
            "--connect-timeout",
            "10",
            "--max-time",
            "220",
            "--retry",
            "1",
            "--retry-max-time",
            "220",
            "--max-filesize",
            &cap.to_string(),
            "--limit-rate",
            "2800k",
            "--user-agent",
            &self.policy.user_agent,
            "--output",
        ])
        .arg(path);
        if !query.is_empty() {
            curl.arg("--get");
            for (key, value) in query {
                curl.args(["--data-urlencode", &format!("{key}={value}")]);
            }
        }
        self.checked(curl.arg(url)).await?;
        if fs::metadata(path)?.len() > cap {
            return Err("Commons response exceeded its size limit".into());
        }
        Ok(())
    }

    async fn groups(&self) -> Result<HashSet<String>> {
        let out = self
            .checked(Command::new(&self.policy.policy_command).args(["plan", "wikimediaCommons"]))
            .await?;
        let routes: Vec<Value> = serde_json::from_slice(&out.stdout)?;
        Ok(routes
            .iter()
            .filter_map(|route| route["category"].as_str().map(str::to_owned))
            .collect())
    }

    fn entry(&self, page: &Value, collection: &Collection) -> Option<Entry> {
        let image = page["imageinfo"].as_array()?.first()?;
        let meta = &image["extmetadata"];
        let width = image["width"].as_u64()? as f64;
        let height = image["height"].as_u64()? as f64;
        let size = image["size"].as_u64()?;
        let aspect = width / height;
        let target = f64::from(self.policy.width) / f64::from(self.policy.height);
        let mime = image["mime"].as_str()?;
        if collection.video {
            if !matches!(mime, "video/webm" | "video/mp4")
                || width < 3840.0
                || height < 2160.0
                || width > 4096.0
                || height > 2304.0
                || !(1.73..=1.82).contains(&aspect)
                || !(10.0..=400.0).contains(&image["duration"].as_f64()?)
                || size > MAX_VIDEO_BYTES
            {
                return None;
            }
        } else if !matches!(mime, "image/jpeg" | "image/png")
            || width < f64::from(self.policy.width)
            || height < f64::from(self.policy.height)
            || width * height > 100_000_000.0
            || !(0.8..=1.25).contains(&(aspect / target))
            || size > MAX_PHOTO_BYTES
        {
            return None;
        }
        let license = meta["LicenseShortName"]["value"].as_str()?;
        if !self
            .policy
            .licenses
            .iter()
            .any(|allowed| allowed == license)
        {
            return None;
        }
        let license_url = match license {
            "CC BY 3.0" => "https://creativecommons.org/licenses/by/3.0/",
            "CC BY 4.0" => "https://creativecommons.org/licenses/by/4.0/",
            "CC BY-SA 3.0" => "https://creativecommons.org/licenses/by-sa/3.0/",
            "CC BY-SA 4.0" => "https://creativecommons.org/licenses/by-sa/4.0/",
            "CC0" => "https://creativecommons.org/publicdomain/zero/1.0/",
            "Public Domain" | "Public domain" => {
                "https://creativecommons.org/publicdomain/mark/1.0/"
            }
            _ => return None,
        };
        let title = page["title"].as_str()?.strip_prefix("File:")?;
        let title = label(title.rsplit_once('.').map_or(title, |(stem, _)| stem));
        let name = title.to_ascii_lowercase();
        if [
            "soundtrack",
            "documentary",
            "compilation",
            "explosion",
            "painting",
            "map of",
            "fpv ",
            "tourism promotion",
        ]
        .iter()
        .any(|word| name.contains(word))
        {
            return None;
        }
        let credit = label(meta["Artist"]["value"].as_str().unwrap_or_default());
        let url = image["url"].as_str()?;
        let page_id = page["pageid"].as_u64()?;
        let sha1 = image["sha1"].as_str()?;
        let id = format!("commons-{page_id}-{sha1}");
        gallery_asset(&self.policy.state, &id, "credits.json")?;
        if size == 0 || !on_commons(url) || title.is_empty() || credit.is_empty() {
            return None;
        }
        Some(Entry {
            id,
            group: collection.group.clone(),
            title,
            video: collection.video,
            url: url.to_owned(),
            source_page: format!("https://commons.wikimedia.org/?curid={page_id}"),
            sha1: sha1.to_owned(),
            size,
            credit,
            license: license.to_owned(),
            license_url: license_url.to_owned(),
        })
    }

    async fn collection(&self, collection: &Collection, page_file: &Path) -> Result<Vec<Entry>> {
        let mut query: Vec<_> = [
            ("action", "query"),
            ("format", "json"),
            ("formatversion", "2"),
            ("generator", "categorymembers"),
            ("gcmnamespace", "6"),
            ("gcmtype", "file"),
            ("gcmsort", "timestamp"),
            ("gcmdir", "desc"),
            ("gcmlimit", "40"),
            ("prop", "imageinfo"),
            ("iiprop", "url|size|mime|sha1|extmetadata"),
            ("iiextmetadatafilter", "Artist|LicenseShortName"),
        ]
        .into_iter()
        .map(|(key, val)| (key.to_owned(), val.to_owned()))
        .collect();
        query.push((
            "gcmtitle".to_owned(),
            format!("Category:{}", collection.category),
        ));
        let mut entries = Vec::new();
        // A bounded view of the newest entries in each source collection.
        for _ in 0..4 {
            self.transfer(COMMONS, page_file, &query, 4 * 1024 * 1024)
                .await?;
            let response: Value = serde_json::from_slice(&fs::read(page_file)?)?;
            match response["query"]["pages"].as_array() {
                Some(pages) => {
                    let mut pages: Vec<_> = pages.iter().collect();
                    pages.sort_by_key(|page| page["index"].as_u64().unwrap_or(u64::MAX));
                    entries.extend(
                        pages
                            .into_iter()
                            .filter_map(|entry| self.entry(entry, collection)),
                    );
                }
                None if response["batchcomplete"] == true
                    && response.get("query").is_none()
                    && response.get("error").is_none() => {}
                None => return Err("Unexpected Commons catalog reply".into()),
            }
            let Some(next) = response["continue"].as_object() else {
                break;
            };
            if entries.len() >= PER_CATEGORY {
                break;
            }
            for (key, value) in next {
                let value = value.as_str().ok_or("invalid Commons continuation")?;
                if !matches!(key.as_str(), "gcmcontinue" | "continue") {
                    continue;
                }
                query.retain(|(parameter, _)| parameter != key);
                query.push((key.clone(), value.to_owned()));
            }
        }
        entries.truncate(PER_CATEGORY);
        Ok(entries)
    }

    async fn refresh(&self) -> Result<()> {
        let groups = self.groups().await?;
        let page = tempfile::NamedTempFile::new_in(&self.root)?;
        let mut entries = Vec::new();
        for collection in &self.policy.collections {
            if groups.contains(&collection.group) && (self.policy.motion || !collection.video) {
                entries.extend(self.collection(collection, page.path()).await?);
            }
        }
        let mut seen = HashSet::new();
        entries.retain(|entry| seen.insert(entry.id.clone()));
        let mut snapshot = tempfile::NamedTempFile::new_in(&self.root)?;
        serde_json::to_writer(&mut snapshot, &entries)?;
        snapshot.as_file().sync_all()?;
        snapshot.persist(self.root.join("catalog.json"))?;
        println!("Synced {} Commons wallpaper candidates.", entries.len());
        Ok(())
    }

    fn snapshot(&self) -> Result<Vec<Entry>> {
        match fs::read(self.root.join("catalog.json")) {
            Ok(data) => Ok(serde_json::from_slice(&data)?),
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(Vec::new()),
            Err(error) => Err(error.into()),
        }
    }

    fn cache_path(&self, id: &str, file: &str) -> Result<PathBuf> {
        gallery_asset(&self.policy.state, id, file).ok_or_else(|| "invalid Commons asset ID".into())
    }

    async fn photo(&self, original: &Path, output: &Path) -> Result<()> {
        let geometry = format!("{}x{}", self.policy.width, self.policy.height);
        self.checked(
            Command::new("magick")
                .args([
                    "-limit", "memory", "256MiB", "-limit", "map", "512MiB", "-limit", "disk",
                    "1GiB",
                ])
                .arg(format!("{}[0]", original.display()))
                .args([
                    "-auto-orient",
                    "-colorspace",
                    "sRGB",
                    "-filter",
                    "Lanczos",
                    "-resize",
                    &format!("{geometry}^>"),
                    "-gravity",
                    "center",
                    "-crop",
                    &format!("{geometry}+0+0"),
                    "+repage",
                    "-strip",
                    "-sampling-factor",
                    "4:4:4",
                    "-quality",
                    "95",
                ])
                .arg(output),
        )
        .await?;
        let actual = self
            .checked(
                Command::new("magick")
                    .args(["identify", "-ping", "-format", "%wx%h", "--"])
                    .arg(output),
            )
            .await?;
        if actual.stdout != geometry.as_bytes() {
            return Err("Commons photo does not fill the display at its native resolution".into());
        }
        Ok(())
    }

    async fn prepare(&self, entry: &Entry) -> Result<()> {
        let credits = self.cache_path(&entry.id, "credits.json")?;
        if credits.is_file() {
            return Ok(());
        }
        let parent = self.root.join("media");
        fs::create_dir_all(&parent)?;
        let scratch = tempfile::Builder::new()
            .prefix(".prepare-")
            .tempdir_in(parent)?;
        let build = scratch.path().join("scene");
        fs::create_dir(&build)?;
        let original = scratch.path().join("original");
        let cap = if entry.video {
            MAX_VIDEO_BYTES
        } else {
            MAX_PHOTO_BYTES
        };
        if !on_commons(&entry.url) || entry.size > cap {
            return Err("Invalid Commons original".into());
        }
        self.transfer(&entry.url, &original, &[], cap).await?;
        let digest = self.checked(Command::new("sha1sum").arg(&original)).await?;
        if fs::metadata(&original)?.len() != entry.size
            || String::from_utf8_lossy(&digest.stdout)
                .split_whitespace()
                .next()
                != Some(&entry.sha1)
        {
            return Err(
                "The original has changed on Commons. Refresh the collection and try again.".into(),
            );
        }
        let (poster, change) = if entry.video {
            motion::prepare(self, &original, &build, scratch.path()).await?;
            (
                "poster.png",
                "Muted excerpt, loop with crossfade, and matching final frame",
            )
        } else {
            self.photo(&original, &build.join("still.jpg")).await?;
            ("still.jpg", "Centered crop and downsample to sRGB JPEG")
        };
        self.checked(
            Command::new("magick")
                .arg(build.join(poster))
                .args(["-resize", "160x90"])
                .arg(build.join("thumbnail.png")),
        )
        .await?;
        let mut summary = serde_json::to_value(entry)?;
        summary["conversion"] = change.into();
        fs::write(
            build.join("credits.json"),
            serde_json::to_vec_pretty(&summary)?,
        )?;
        fs::rename(build, credits.parent().ok_or("invalid cache directory")?)?;
        Ok(())
    }

    fn lock(&self, name: &str) -> Result<fs::File> {
        let file = OpenOptions::new()
            .append(true)
            .create(true)
            .mode(0o600)
            .open(self.root.join(name))?;
        file.try_lock_exclusive()?;
        Ok(file)
    }

    fn trim(&self, selected: &str) -> Result<()> {
        let render_lock = OpenOptions::new()
            .append(true)
            .create(true)
            .mode(0o600)
            .open(self.policy.state.join("render.lock"))?;
        render_lock.try_lock_exclusive()?;
        let active = fs::read_to_string(self.policy.state.join("scene")).unwrap_or_default();
        let active = active.trim().split_once(':').map(|(_, id)| id);
        let mut cache = Vec::new();
        for entry in fs::read_dir(self.root.join("media"))? {
            let entry = entry?;
            let id = entry.file_name();
            if let Some(id) = id
                .to_str()
                .filter(|id| gallery_asset(&self.policy.state, id, "credits.json").is_some())
            {
                cache.push((entry.metadata()?.modified()?, id.to_owned(), entry.path()));
            }
        }
        cache.sort();
        let excess = cache.len().saturating_sub(CACHE_LIMIT);
        for (_, _, path) in cache
            .into_iter()
            .filter(|(_, id, _)| id != selected && active != Some(id.as_str()))
            .take(excess)
        {
            fs::remove_dir_all(path)?;
        }
        Ok(())
    }

    async fn apply(&self, selection: &str) -> Result<()> {
        if selection == "rotate" {
            return self
                .checked(Command::new(&self.policy.control).args(["scene", selection]))
                .await
                .map(|_| ());
        }
        let (mode, id) = selection
            .split_once(':')
            .ok_or("invalid wallpaper selection")?;
        let video = match mode {
            "still" => false,
            "aerial" | "loop" if self.policy.motion => true,
            _ => return Err("wallpaper mode is unavailable".into()),
        };
        let groups = self.groups().await?;
        let _lock = self
            .lock("prepare.lock")
            .map_err(|_| "Another wallpaper download is in progress")?;
        let entry = self
            .snapshot()?
            .into_iter()
            .find(|entry| entry.id == id && entry.video == video && groups.contains(&entry.group))
            .ok_or("This wallpaper is no longer in the catalog")?;
        self.prepare(&entry).await?;
        if let Err(error) = self.trim(id) {
            eprintln!("Wallpaper cache cleanup: {error}");
        }
        self.checked(Command::new(&self.policy.control).args(["scene", selection]))
            .await?;
        Ok(())
    }

    fn cached(&self, selection: &str) -> bool {
        selection == "rotate"
            || selection.split_once(':').is_some_and(|(_, id)| {
                self.cache_path(id, "credits.json")
                    .is_ok_and(|path| path.is_file())
            })
    }

    async fn menu(&self) -> Result<()> {
        let groups = self.groups().await?;
        println!("rotate\tRotate wallpapers\t");
        for entry in self
            .snapshot()?
            .iter()
            .filter(|entry| groups.contains(&entry.group) && (!entry.video || self.policy.motion))
        {
            let group = if entry.group == "nature" {
                "Nature"
            } else {
                "Cityscapes"
            };
            let thumbnail = self.cache_path(&entry.id, "thumbnail.png")?;
            let icon = if thumbnail.is_file() {
                thumbnail.to_string_lossy()
            } else {
                "".into()
            };
            let choices = if entry.video {
                &[
                    ("aerial", "Unlock motion · "),
                    ("loop", "Continuous loop · "),
                ][..]
            } else {
                &[("still", "")][..]
            };
            for (mode, kind) in choices {
                println!(
                    "{mode}:{}\t{group} · {kind}{}\t{icon}",
                    entry.id, entry.title
                );
            }
        }
        Ok(())
    }
}

async fn run() -> Result<()> {
    let mut args = std::env::args_os().skip(1);
    let policy: Policy =
        serde_json::from_slice(&fs::read(args.next().ok_or("gallery policy required")?)?)?;
    let root = policy.state.join("gallery");
    fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(&root)?;
    let gallery = Gallery {
        policy,
        root,
        deadline: Instant::now() + Duration::from_secs(600),
    };
    match args.next().as_deref().and_then(|arg| arg.to_str()) {
        Some("refresh") => {
            let _lock = gallery.lock("refresh.lock")?;
            gallery.refresh().await
        }
        Some("menu") => gallery.menu().await,
        Some("apply") => {
            let selection = args.next().ok_or("wallpaper selection required")?;
            gallery
                .apply(selection.to_str().ok_or("invalid wallpaper selection")?)
                .await
        }
        Some("cached") => {
            let selection = args.next().ok_or("wallpaper selection required")?;
            if gallery.cached(selection.to_str().ok_or("invalid wallpaper selection")?) {
                Ok(())
            } else {
                std::process::exit(1);
            }
        }
        _ => Err("usage: wallpaper-gallery POLICY refresh|menu|apply|cached [SCENE]".into()),
    }
}

#[tokio::main(flavor = "current_thread")]
async fn main() -> std::process::ExitCode {
    match run().await {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("Wallpaper gallery: {error}");
            std::process::ExitCode::FAILURE
        }
    }
}
