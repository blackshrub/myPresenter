//! Secrets the core uses, read from where they live on this computer. Never logged, never stored by
//! the core, never sent anywhere but to the service they belong to.

/// The Anthropic API key (lyric-reference adjudicator, in-app Help): on Windows the generic credential
/// "myPresenter/anthropic" of this user, which the set-ai-key workflow writes; elsewhere, or when there
/// is none, ANTHROPIC_API_KEY from the environment.
pub fn anthropic_key() -> Option<String> {
    credential("myPresenter/anthropic").or_else(|| {
        std::env::var("ANTHROPIC_API_KEY")
            .ok()
            .map(|k| k.trim().to_owned())
            .filter(|k| !k.is_empty())
    })
}

/// obs-websocket's password (system health, core::studio): on Windows the generic credential
/// "myPresenter/obs" of this user, which the set-obs-password workflow writes; elsewhere, or when
/// there is none, OBS_WEBSOCKET_PASSWORD from the environment.
pub fn obs_password() -> Option<String> {
    credential("myPresenter/obs").or_else(|| std::env::var("OBS_WEBSOCKET_PASSWORD").ok().map(|k| k.trim().to_owned()).filter(|k| !k.is_empty()))
}

#[cfg(windows)]
fn credential(target: &str) -> Option<String> {
    use windows_sys::Win32::Security::Credentials::{
        CRED_TYPE_GENERIC, CREDENTIALW, CredFree, CredReadW,
    };
    let name: Vec<u16> = target.encode_utf16().chain([0]).collect();
    let mut cred: *mut CREDENTIALW = std::ptr::null_mut();
    // SAFETY: `name` is NUL-terminated; on success `cred` points to a block freed with CredFree below
    unsafe {
        if CredReadW(name.as_ptr(), CRED_TYPE_GENERIC, 0, &mut cred) == 0 || cred.is_null() {
            return None;
        }
        let c = &*cred;
        let bytes =
            std::slice::from_raw_parts(c.CredentialBlob, c.CredentialBlobSize as usize).to_vec();
        CredFree(cred as *const _);
        Some(blob_text(&bytes)).filter(|t| !t.is_empty())
    }
}

#[cfg(target_os = "macos")]
fn credential(target: &str) -> Option<String> {
    if std::env::var_os("MYPRESENTER_TEST_PROFILE").is_some() {
        return None;
    }
    let (service, account) = target.split_once('/')?;
    let bytes = security_framework::passwords::get_generic_password(service, account).ok()?;
    Some(blob_text(&bytes)).filter(|s| !s.is_empty())
}

#[cfg(not(any(windows, target_os = "macos")))]
fn credential(_target: &str) -> Option<String> {
    None
}

/// The secret in a credential blob: UTF-16 as CredWrite from PowerShell and cmdkey store it, or UTF-8.
#[cfg_attr(not(windows), allow(dead_code))]
fn blob_text(bytes: &[u8]) -> String {
    let utf16 = bytes.len() % 2 == 0
        && !bytes.is_empty()
        && bytes.iter().skip(1).step_by(2).all(|b| *b == 0);
    let text = if utf16 {
        String::from_utf16_lossy(
            &bytes
                .chunks(2)
                .map(|p| u16::from_le_bytes([p[0], p[1]]))
                .collect::<Vec<_>>(),
        )
    } else {
        String::from_utf8_lossy(bytes).into_owned()
    };
    text.trim().to_owned()
}

#[cfg(test)]
mod tests {
    #[test]
    fn blobs_in_either_encoding() {
        let utf16: Vec<u8> = "sk-test"
            .encode_utf16()
            .flat_map(|u| u.to_le_bytes())
            .collect();
        assert_eq!(super::blob_text(&utf16), "sk-test");
        assert_eq!(super::blob_text(b"sk-test\n"), "sk-test");
    }
}
