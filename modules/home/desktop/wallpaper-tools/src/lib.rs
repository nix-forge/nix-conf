use std::path::{Path, PathBuf};

/// Resolve files produced by the gallery without trusting an ID as a path.
pub fn gallery_asset(state: &Path, id: &str, file: &str) -> Option<PathBuf> {
    let (page, revision) = id.strip_prefix("commons-")?.split_once('-')?;
    if page.is_empty()
        || !page.bytes().all(|byte| byte.is_ascii_digit())
        || revision.len() != 40
        || !revision.bytes().all(|byte| byte.is_ascii_hexdigit())
    {
        return None;
    }
    Some(state.join("gallery").join("media").join(id).join(file))
}
