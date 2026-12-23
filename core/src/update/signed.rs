//! A channel per platform prevents a Windows package from ever reaching
//! UpdateMac. The installer's signed resources pin the public key. The feed
//! and even an offline USB folder are untrusted, including their filenames.
use super::{VelopackAsset, settings};
use ring::signature::{ED25519, UnparsedPublicKey};
use sha2::{Digest, Sha256};
use std::{
    fs,
    path::{Path, PathBuf},
};
use velopack::locator::{LocationContext, VelopackLocator, auto_locate_app_manifest};

// Existing private Windows rehearsals can use the original unsigned folder
// feed. The product workflow refuses to publish a build with no key.
const WINDOWS_KEY: Option<&str> = option_env!("MYPRESENTER_WINDOWS_UPDATE_PUB");
pub(super) const ENABLED: bool =
    cfg!(target_os = "macos") || cfg!(windows) && WINDOWS_KEY.is_some();

const MAC_ID: &str = "org.gkbj.mypresenter";
const WIN_ID: &str = "myPresenter.App";

fn installed() -> Result<VelopackLocator, String> {
    auto_locate_app_manifest(LocationContext::FromCurrentExe).map_err(|e| e.to_string())
}

pub(super) fn channel(s: &settings::Update) -> Result<String, String> {
    let name = match s.channel.as_str() {
        "" => installed()?.get_manifest_channel(),
        other if cfg!(target_os = "macos") => format!("osx-universal-{other}"),
        other => other.to_owned(),
    };
    let supported = if cfg!(target_os = "macos") {
        matches!(name.as_str(), "osx-universal-beta" | "osx-universal-stable")
    } else {
        matches!(name.as_str(), "beta" | "stable")
    };
    supported
        .then_some(name)
        .ok_or_else(|| "unknown update channel".into())
}

fn check_name(asset: &VelopackAsset, id: &str, channel: &str) -> Result<(), String> {
    let version = &asset.Version;
    if asset.PackageId != id
        || asset.Type != "Full"
        || version.is_empty()
        || version.len() > 96
        || !version
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b".-+".contains(&c))
        || asset.FileName != format!("{id}-{version}-{channel}-full.nupkg")
    {
        return Err("wrong update package or channel".into());
    }
    Ok(())
}

fn verify(key: &[u8], name: &str, hash: &str, signature: &[u8]) -> Result<(), String> {
    let message = format!("{name}\n{}", hash.to_ascii_lowercase());
    UnparsedPublicKey::new(&ED25519, key)
        .verify(message.as_bytes(), signature)
        .map_err(|_| "invalid update signature".into())
}

fn paths(s: &settings::Update, asset: &VelopackAsset) -> Result<(PathBuf, Vec<u8>), String> {
    let id = if cfg!(target_os = "macos") {
        MAC_ID
    } else {
        WIN_ID
    };
    check_name(asset, id, &channel(s)?)?;
    let app = installed()?;
    #[cfg(target_os = "macos")]
    let key = fs::read(app.get_root_dir().join("Contents/Resources/update.pub"))
        .map_err(|_| "missing Mac update key")?;
    #[cfg(not(target_os = "macos"))]
    let key = {
        use base64::{Engine, engine::general_purpose::STANDARD};
        STANDARD
            .decode(WINDOWS_KEY.ok_or("missing Windows update key")?)
            .map_err(|_| "invalid Windows update key")?
    };
    if key.len() != 32 {
        return Err("invalid update key".into());
    }
    Ok((app.get_packages_dir().join(&asset.FileName), key))
}

fn signature(path: &Path) -> Result<Vec<u8>, String> {
    let info = path
        .symlink_metadata()
        .map_err(|_| "missing update signature")?;
    if !info.is_file() || info.len() != 64 {
        return Err("invalid update signature".into());
    }
    fs::read(path).map_err(|e| e.to_string())
}

/// Check the signed name and digest before letting the downloader use them.
pub(super) fn authorize(
    s: &settings::Update,
    info: &mut velopack::UpdateInfo,
) -> Result<(), String> {
    // Velopack 1.2.161 skips the full-file checksum after applying patches
    // and can extract Update.exe immediately. Always verify the exact signed
    // archive before it can supply an executable, even with an older index.
    info.BaseRelease = None;
    info.DeltasToTarget.clear();
    let asset = &info.TargetFullRelease;
    let (file, key) = paths(s, asset)?;
    if asset.SHA256.len() != 64 || !asset.SHA256.bytes().all(|c| c.is_ascii_hexdigit()) {
        return Err("missing update checksum".into());
    }
    let sig = VelopackAsset {
        FileName: format!("{}.sig", asset.FileName),
        ..Default::default()
    };
    fs::create_dir_all(file.parent().unwrap()).map_err(|e| e.to_string())?;
    let temp = file.with_extension("sig.part");
    super::source(s, super::METADATA_TIMEOUT_MS)?
        .download_release_entry(&sig, &temp, None)
        .map_err(|_| "could not fetch update signature")?;
    let result =
        signature(&temp).and_then(|bytes| verify(&key, &asset.FileName, &asset.SHA256, &bytes));
    if result.is_err() {
        let _ = fs::remove_file(temp);
        return result;
    }
    fs::rename(temp, file.with_extension("nupkg.sig")).map_err(|e| e.to_string())?;
    // Velopack skips an existing package even if it is incomplete.
    if file.exists() && verify_cached(s, asset).is_err() {
        fs::remove_file(file).map_err(|e| e.to_string())?;
    }
    Ok(())
}

/// Recheck after download, on offline restart and immediately before handoff.
/// No network request or hashing on the render thread during playback.
pub(super) fn verify_cached(s: &settings::Update, asset: &VelopackAsset) -> Result<(), String> {
    let (file, key) = paths(s, asset)?;
    let signature = signature(&file.with_extension("nupkg.sig"))?;
    let mut input = fs::File::open(file).map_err(|e| e.to_string())?;
    let mut sum = Sha256::new();
    std::io::copy(&mut input, &mut sum).map_err(|e| e.to_string())?;
    verify(
        &key,
        &asset.FileName,
        &format!("{:x}", sum.finalize()),
        &signature,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use ring::signature::{Ed25519KeyPair, KeyPair};

    #[test]
    fn windows_requires_the_original_archive_from_the_selected_channel() {
        let mut asset = VelopackAsset {
            PackageId: WIN_ID.into(),
            Type: "Full".into(),
            Version: "0.1.0-beta.2".into(),
            FileName: "myPresenter.App-0.1.0-beta.2-beta-full.nupkg".into(),
            ..Default::default()
        };
        check_name(&asset, WIN_ID, "beta").unwrap();
        assert!(check_name(&asset, WIN_ID, "stable").is_err());
        asset.Type = "Delta".into();
        assert!(check_name(&asset, WIN_ID, "beta").is_err());
        asset.FileName = asset.FileName.replace("-full.", "-delta.");
        assert!(check_name(&asset, WIN_ID, "beta").is_err());
    }

    #[test]
    fn a_signature_is_bound_to_one_channel_version_and_digest() {
        let pair = Ed25519KeyPair::from_seed_unchecked(&[7; 32]).unwrap();
        let public = pair.public_key().as_ref();
        let mut asset = VelopackAsset {
            PackageId: MAC_ID.into(),
            Type: "Full".into(),
            Version: "1.0.1".into(),
            FileName: format!("{MAC_ID}-1.0.1-osx-universal-stable-full.nupkg"),
            ..Default::default()
        };
        let hash = "fa".repeat(32);
        let signed = pair.sign(format!("{}\n{hash}", asset.FileName).as_bytes());
        let sig = signed.as_ref();
        check_name(&asset, MAC_ID, "osx-universal-stable").unwrap();
        assert!(check_name(&asset, MAC_ID, "osx-universal-beta").is_err());
        verify(public, &asset.FileName, &hash.to_uppercase(), sig).unwrap();
        assert!(verify(public, &asset.FileName, &"04".repeat(32), sig).is_err());
        asset.FileName = asset.FileName.replace("1.0.1", "2.0.0");
        assert!(verify(public, &asset.FileName, &hash, sig).is_err());
        assert!(check_name(&asset, MAC_ID, "osx-universal-stable").is_err());
        asset.FileName = "../update.nupkg".into();
        assert!(check_name(&asset, MAC_ID, "osx-universal-stable").is_err());
    }
}
