use crate::fork_update::{current_ko_release, is_newer_release, RELEASE_TAG_URL_PREFIX};

pub(crate) fn newer_release_url(release: &serde_json::Value) -> Option<String> {
    let tag = release["tag_name"].as_str()?;
    let page = release["html_url"].as_str()?;
    if release["draft"].as_bool()?
        || release["prerelease"].as_bool()?
        || page.strip_prefix(RELEASE_TAG_URL_PREFIX) != Some(tag)
        || !is_newer_release(tag, crate::VERSION, current_ko_release())?
    {
        return None;
    }
    Some(page.to_owned())
}
