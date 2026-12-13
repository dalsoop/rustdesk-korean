//! The fork publishes Windows assets and shasum files, not RustDesk's signed manifest.
//! Trust the fork's Latest record over strict TLS, not a URL or checksum from the UI.
use crate::{
    fork_release::newer_release_url,
    fork_update::{LATEST_RELEASE_API_URL, RELEASE_TAG_URL_PREFIX},
    update_metadata::{UpdateArtifactQuery, VerifiedUpdateArtifact},
};
use hbb_common::{anyhow::Context, bail, ResultType};
use serde_json::Value;

pub(super) fn windows_artifact(
    page: &str,
    query: &UpdateArtifactQuery<'_>,
) -> ResultType<VerifiedUpdateArtifact> {
    if query.platform != "windows"
        || query.arch != "x86_64"
        || !matches!(query.format, "exe" | "msi")
    {
        bail!("No fork installer for this platform");
    }
    let release: Value = serde_json::from_slice(&super::artifact::fetch_update_sidecar_bytes(
        LATEST_RELEASE_API_URL,
    )?)?;
    let artifact = from_latest(&release, page, query.format)?;
    let checksum =
        super::artifact::fetch_update_sidecar_bytes(&format!("{}.sha256", artifact.url))?;
    let name = artifact
        .url
        .rsplit('/')
        .next()
        .context("Missing asset name")?;
    if std::str::from_utf8(&checksum)?.trim_end() != format!("{}  {}", artifact.sha256, name) {
        bail!("Fork checksum does not match the release asset");
    }
    Ok(artifact)
}

fn from_latest(release: &Value, page: &str, format: &str) -> ResultType<VerifiedUpdateArtifact> {
    if newer_release_url(release).as_deref() != Some(page) {
        bail!("Not the latest stable fork release");
    }
    let tag = page
        .strip_prefix(RELEASE_TAG_URL_PREFIX)
        .context("Not a fork release")?;
    let file_name = format!("rustdesk-{tag}-x86_64.{format}");
    let url =
        format!("https://github.com/dalsoop/rustdesk-korean/releases/download/{tag}/{file_name}");
    let asset = release["assets"]
        .as_array()
        .and_then(|assets| {
            assets
                .iter()
                .find(|a| a["name"] == file_name && a["browser_download_url"] == url)
        })
        .context("Missing fork release asset")?;
    let sha256 = asset["digest"]
        .as_str()
        .and_then(|s| s.strip_prefix("sha256:"))
        .filter(|s| s.len() == 64 && s.bytes().all(|b| b.is_ascii_hexdigit()))
        .context("Missing fork asset SHA-256")?;
    let size = asset["size"]
        .as_u64()
        .filter(|n| *n > 0)
        .context("Invalid fork asset size")?;
    Ok(VerifiedUpdateArtifact {
        version: tag.to_owned(),
        url,
        #[cfg(target_os = "macos")]
        file_name,
        size,
        sha256: sha256.to_owned(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn only_latest_fork_assets_with_size_and_digest_are_accepted() {
        let tag = "9.9.9-ko.1";
        let page = format!("{RELEASE_TAG_URL_PREFIX}{tag}");
        let name = format!("rustdesk-{tag}-x86_64.exe");
        let url =
            format!("https://github.com/dalsoop/rustdesk-korean/releases/download/{tag}/{name}");
        let mut release = json!({"tag_name":tag, "html_url":page, "draft":false, "prerelease":false,
            "assets":[{"name":name,"browser_download_url":url,"size":100,"digest":format!("sha256:{}", "a".repeat(64))}]});
        assert_eq!(from_latest(&release, &page, "exe").unwrap().url, url);
        assert!(from_latest(&release, &page, "msi").is_err());
        release["prerelease"] = json!(true);
        assert!(from_latest(&release, &page, "exe").is_err());
        release["prerelease"] = json!(false);
        release["assets"][0]["digest"] = Value::Null;
        assert!(from_latest(&release, &page, "exe").is_err());
    }
}
