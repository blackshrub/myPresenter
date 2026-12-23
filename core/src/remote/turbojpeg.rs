//! Optional, packaged TurboJPEG for the small off-thread monitor images.
//! Each encode owns its own compressor. Only the library is shared.

use libloading::Library;
use std::{
    ffi::c_void,
    path::{Path, PathBuf},
    sync::LazyLock,
};

// libjpeg-turbo 3.2.2, src/turbojpeg.h. tj3Init() is a macro in 3.2.
const TURBOJPEG_VERSION_NUMBER: i32 = 3_002_000;
const TJINIT_COMPRESS: i32 = 0;
const TJPF_RGBA: i32 = 7;
const TJSAMP_444: i32 = 0;
const TJPARAM_NOREALLOC: i32 = 2;
const TJPARAM_QUALITY: i32 = 3;
const TJPARAM_SUBSAMP: i32 = 4;

type Handle = *mut c_void;
struct Api {
    init: unsafe extern "C" fn(i32, i32) -> Handle,
    set: unsafe extern "C" fn(Handle, i32, i32) -> i32,
    compress: unsafe extern "C" fn(
        Handle,
        *const u8,
        i32,
        i32,
        i32,
        i32,
        *mut *mut u8,
        *mut usize,
    ) -> i32,
    destroy: unsafe extern "C" fn(Handle),
    _library: Library,
}

fn bundled() -> Option<PathBuf> {
    let exe = std::env::current_exe().ok()?;
    let dir = exe.parent()?;
    #[cfg(target_os = "macos")]
    return Some(dir.parent()?.join("Frameworks/libturbojpeg.dylib"));
    #[cfg(windows)]
    return Some(dir.join("turbojpeg.dll"));
    #[cfg(not(any(windows, target_os = "macos")))]
    Some(dir.join("libturbojpeg.so.0"))
}

impl Api {
    fn load(path: &Path) -> Option<Self> {
        if !path.is_absolute() {
            return None;
        }
        // SAFETY: load only our packaged library by absolute path. All four
        // signatures match turbojpeg.h and _library outlives every call.
        unsafe {
            let lib = Library::new(path).ok()?;
            Some(Self {
                init: *lib.get(c"tj3InitVersion").ok()?,
                set: *lib.get(c"tj3Set").ok()?,
                compress: *lib.get(c"tj3Compress8").ok()?,
                destroy: *lib.get(c"tj3Destroy").ok()?,
                _library: lib,
            })
        }
    }
}

static API: LazyLock<Option<Api>> = LazyLock::new(|| Api::load(&bundled()?));

pub(crate) fn rgba(
    pixels: &[u8],
    width: u32,
    height: u32,
    stride: usize,
    quality: u8,
    limit: usize,
) -> Option<Vec<u8>> {
    let api = API.as_ref()?;
    if !(1..=512).contains(&width)
        || !(1..=512).contains(&height)
        || stride < width as usize * 4
        || stride.checked_mul(height as usize)? != pixels.len()
        || limit == 0
    {
        return None;
    }
    let pitch = i32::try_from(stride).ok()?;
    let mut jpeg = Vec::<u8>::with_capacity(limit);
    let mut output = jpeg.as_mut_ptr();
    let mut length = limit;
    // SAFETY: the validated rows cover every pixel, including the last row.
    // NOREALLOC makes the Rust allocation a fixed destination. On overflow
    // 3.2 returns an error. Never publish uninitialized or partial bytes.
    unsafe {
        let handle = (api.init)(TJINIT_COMPRESS, TURBOJPEG_VERSION_NUMBER);
        if handle.is_null() {
            return None;
        }
        let ok = (api.set)(handle, TJPARAM_NOREALLOC, 1) == 0
            && (api.set)(handle, TJPARAM_QUALITY, quality.into()) == 0
            && (api.set)(handle, TJPARAM_SUBSAMP, TJSAMP_444) == 0
            && (api.compress)(
                handle,
                pixels.as_ptr(),
                width as i32,
                pitch,
                height as i32,
                TJPF_RGBA,
                &mut output,
                &mut length,
            ) == 0;
        (api.destroy)(handle);
        if !ok || output != jpeg.as_mut_ptr() || !(1..=limit).contains(&length) {
            return None;
        }
        jpeg.set_len(length);
    }
    jpeg.shrink_to_fit();
    Some(jpeg)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn missing_library_is_optional_and_only_absolute_paths_can_load() {
        assert!(Api::load(Path::new("turbojpeg.dll")).is_none());
        let missing = std::env::current_exe()
            .unwrap()
            .with_file_name("missing-turbojpeg-test");
        assert!(Api::load(&missing).is_none());
    }

    #[test]
    fn packaged_encoder_respects_pitch_alpha_and_output_limit() {
        if !bundled().unwrap().is_file() {
            assert!(API.is_none());
            return;
        }
        let mut rows = vec![0; 512 * 65];
        let encode = |src: &[u8], stride, limit| rgba(src, 97, 65, stride, 72, limit);
        let expected = encode(&rows, 512, 128 * 1024).expect("packaged TurboJPEG must work");
        for row in rows.chunks_exact_mut(512) {
            row[97 * 4..].fill(255);
            for p in row[..97 * 4].chunks_exact_mut(4) {
                p[3] = 255;
            }
        }
        assert_eq!(encode(&rows, 512, 128 * 1024).unwrap(), expected);
        assert!(encode(&rows, 512, 128).is_none());
        assert!(encode(&rows[1..], 512, 128 * 1024).is_none());
        assert!(encode(&rows[..65 * 384], 384, 128 * 1024).is_none());
        assert!(encode(&rows, usize::MAX, 128 * 1024).is_none());
    }
}
