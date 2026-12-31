//! Operator previews: small pictures of outputs in shared memory on this computer, for the UI's
//! monitors (layout and protocol: SetPreviews in api.proto). The frame loop writes them in the GPU
//! wait it already does for NDI; a reader that lags misses frames, the core never waits for one.

use crate::cue::Command;
use crate::show::Show;
use api::pb;
use engine::model::Screen;
use std::{collections::HashMap, sync::{Arc, Mutex, OnceLock, Weak, atomic::{AtomicU64, Ordering}}};

pub const MAGIC: u32 = 0x5650_504D; // "MPPV"
pub const VERSION: u32 = 1;
pub const SLOTS: u32 = 3;
pub const HEADER: u32 = 64;
/// RGBA8, sRGB-encoded, opaque (composited over black).
pub const RGBA8: u32 = 1;
/// Previews one client may hold: bounds the memory a client can make the core map.
const MAX_PER_CLIENT: usize = 16;
pub(crate) const WEB_WIDTH: u32 = 416;
pub(crate) const WEB_HEIGHT: u32 = 256;
// Short feedback window after a cue. Ongoing video returns to two samples per second.
pub(crate) const WEB_CUE_FPS: f32 = 8.0;
const WEB_CUE_WINDOW: f64 = 0.45;

#[derive(Default)]
struct WebFrameData {
    sequence: u64,
    pixels: Vec<u8>,
    ready: Weak<tokio::sync::Notify>,
}

#[derive(Default)]
pub(crate) struct WebFrame {
    latest: Mutex<WebFrameData>,
    /// The browser has drawn a scene over every JPEG up to this sequence.
    covered: AtomicU64,
}

impl WebFrame {
    pub(crate) fn subscribe(
        name: &str,
        capacity: usize,
        ready: &Arc<tokio::sync::Notify>,
    ) -> Option<Arc<Self>> {
        let slot = web_frames().lock().ok()?.get(name)?.upgrade()?;
        let mut frame = slot.latest.lock().ok()?;
        if frame.pixels.capacity() < capacity {
            frame.pixels = Vec::with_capacity(capacity);
        }
        frame.ready = Arc::downgrade(ready);
        if !frame.pixels.is_empty() {
            ready.notify_one();
        }
        drop(frame);
        Some(slot)
    }

    pub(crate) fn copy_after(&self, version: u64, bytes: &mut Vec<u8>) -> Option<u64> {
        let frame = self.latest.lock().ok()?;
        if frame.sequence <= version.max(self.covered.load(Ordering::Acquire)) || frame.pixels.is_empty() {
            return None;
        }
        bytes.clear();
        bytes.extend_from_slice(&frame.pixels);
        Some(frame.sequence)
    }

    fn publish(slot: &Arc<Self>, sequence: u64, bytes: &[u8]) -> bool {
        if Arc::strong_count(slot) <= 1 {
            return false;
        }
        // The render thread always publishes the latest small picture without waiting for a reader.
        if let Ok(mut frame) = slot.latest.try_lock() {
            let covered = slot.covered.load(Ordering::Relaxed);
            if frame.sequence.max(covered) < sequence && frame.pixels.capacity() >= bytes.len() {
                // The opening frame of a dissolve can still be the previous slide.
                // Do not queue an identical JPEG or make the decoder display it twice.
                if frame.sequence > covered && frame.pixels == bytes {
                    return false;
                }
                frame.sequence = sequence;
                frame.pixels.clear();
                frame.pixels.extend_from_slice(bytes);
                let ready = frame.ready.upgrade();
                drop(frame);
                if let Some(ready) = ready {
                    ready.notify_one();
                }
                return true;
            }
        }
        false
    }
}

fn web_frames() -> &'static Mutex<HashMap<String, Weak<WebFrame>>> {
    static FRAMES: OnceLock<Mutex<HashMap<String, Weak<WebFrame>>>> = OnceLock::new();
    FRAMES.get_or_init(Mutex::default)
}

// Darwin leaves named regions behind if the writer is killed. Only the next
// owner of the same profile may remove its markers. Never touch frame data on disk.
#[cfg(target_os = "macos")]
static REGION_DIR: OnceLock<std::path::PathBuf> = OnceLock::new();

#[cfg(target_os = "macos")]
pub fn recover_regions(profile: &std::path::Path) -> std::io::Result<()> {
    let dir = profile.join("previews");
    std::fs::create_dir_all(&dir)?;
    for entry in std::fs::read_dir(&dir)?.flatten() {
        let file = entry.file_name();
        let Some(suffix) = file.to_str().and_then(|s| s.strip_prefix("mpp-")) else { continue };
        if suffix.len() != 24 || !suffix.bytes().all(|b| b.is_ascii_hexdigit()) {
            continue;
        }
        let name = std::ffi::CString::new(format!("/mpp-{suffix}")).unwrap();
        // SAFETY: the name is a validated, terminated myPresenter object name.
        unsafe { libc::shm_unlink(name.as_ptr()); }
        let _ = std::fs::remove_file(entry.path());
    }
    let _ = REGION_DIR.set(dir);
    Ok(())
}

// POSIX shared memory names on Darwin must fit in 31 bytes. Never reuse a stale block
// after a crash. Readers keep their own mappings alive after the writer has closed it.
#[cfg(any(target_os = "macos", all(test, unix)))]
struct PosixName(std::ffi::CString);

#[cfg(any(target_os = "macos", all(test, unix)))]
impl PosixName {
    fn create() -> std::io::Result<(Self, std::fs::File)> {
        use std::os::fd::FromRawFd;
        let mut bytes = [0u8; 12];
        getrandom::fill(&mut bytes).map_err(|_| std::io::Error::other("preview name"))?;
        let mut name = String::from("/mpp-");
        for b in bytes {
            use std::fmt::Write;
            write!(&mut name, "{b:02x}").unwrap();
        }
        let name = std::ffi::CString::new(name).unwrap();
        // SAFETY: the name is terminated and the descriptor is exclusively owned on success.
        let fd = unsafe {
            libc::shm_open(name.as_ptr(), libc::O_RDWR | libc::O_CREAT | libc::O_EXCL, 0o600u32)
        };
        if fd < 0 {
            return Err(std::io::Error::last_os_error());
        }
        let owner = Self(name);
        // SAFETY: shm_open returned a new, exclusively owned descriptor.
        let file = unsafe { std::fs::File::from_raw_fd(fd) };
        #[cfg(target_os = "macos")]
        if let Some(dir) = REGION_DIR.get() {
            std::fs::File::create_new(dir.join(&owner.0.to_str().unwrap()[1..]))?;
        }
        Ok((owner, file))
    }
}

#[cfg(any(target_os = "macos", all(test, unix)))]
impl Drop for PosixName {
    fn drop(&mut self) {
        // SAFETY: only unlink the object exclusively created above.
        unsafe { libc::shm_unlink(self.0.as_ptr()); }
        #[cfg(target_os = "macos")]
        if let Some(dir) = REGION_DIR.get() {
            let _ = std::fs::remove_file(dir.join(&self.0.to_str().unwrap()[1..]));
        }
    }
}

/// One named shared block: the header, then SLOTS frames of `stride * height` bytes.
pub struct Shm {
    pub name: String,
    ptr: *mut u8,
    frame_bytes: usize,
    written: u64,
    content_sequence: u64,
    web: Option<Arc<WebFrame>>,
    web_changed: bool,
    #[cfg(windows)]
    handle: windows_sys::Win32::Foundation::HANDLE,
    #[cfg(not(windows))]
    _map: (memmap2::MmapMut, std::fs::File),
    #[cfg(target_os = "macos")]
    _posix: PosixName,
}

// SAFETY: Shm owns the mapping. Other processes only read the frames.
// The Windows reader communicates through the two aligned atomic header words.
unsafe impl Send for Shm {}

// Windows preview_textures.cpp uses these spare header words. A zero
// request leaves old readers, web previews and the CPU sequence untouched.
#[cfg(any(windows, test))]
impl Shm {
    fn gpu_state(&self) -> &AtomicU64 {
        // SAFETY: page-aligned memory, offset 40 is inside the 64-byte header.
        unsafe { &*self.ptr.add(40).cast::<AtomicU64>() }
    }

    fn gpu_handle(&self) -> &AtomicU64 {
        // SAFETY: same alignment and bounds as gpu_state.
        unsafe { &*self.ptr.add(48).cast::<AtomicU64>() }
    }

    fn publish_gpu(&self, handle: u64) {
        self.gpu_handle().store(handle, Ordering::Relaxed);
        // A concurrent fallback to CPU always wins over GPU completion.
        let _ = self.gpu_state().compare_exchange(1, 2, Ordering::Release, Ordering::Relaxed);
    }
}

impl Shm {
    /// A new block; `serial` makes its name unique within this process.
    pub fn create(serial: u64, width: u32, height: u32, stride: u32) -> std::io::Result<Self> {
        if width == 0 || height == 0 || stride / 4 < width {
            return Err(std::io::Error::other("invalid preview dimensions"));
        }
        let frame_bytes = stride as usize * height as usize;
        let len = frame_bytes.checked_mul(SLOTS as usize)
            .and_then(|n| n.checked_add(HEADER as usize))
            .ok_or_else(|| std::io::Error::other("preview size overflow"))?;
        #[cfg(windows)]
        let (name, ptr, handle) = {
            let name = format!("Local\\myPresenter-preview-{}-{serial}", std::process::id());
            use windows_sys::Win32::Foundation::{CloseHandle, INVALID_HANDLE_VALUE};
            use windows_sys::Win32::System::Memory::*;
            let wide: Vec<u16> = name.encode_utf16().chain([0]).collect();
            // SAFETY: plain Win32 calls; the name is NUL-terminated and both results are checked.
            unsafe {
                let h = CreateFileMappingW(
                    INVALID_HANDLE_VALUE, // backed by the paging file, never by a disk file
                    std::ptr::null(),
                    PAGE_READWRITE,
                    (len as u64 >> 32) as u32,
                    len as u32,
                    wide.as_ptr(),
                );
                if h.is_null() {
                    return Err(std::io::Error::last_os_error());
                }
                let view = MapViewOfFile(h, FILE_MAP_ALL_ACCESS, 0, 0, len);
                if view.Value.is_null() {
                    let e = std::io::Error::last_os_error();
                    CloseHandle(h);
                    return Err(e);
                }
                (name, view.Value as *mut u8, h)
            }
        };
        // Linux (tests on the server): a memfd, which goes away with the process however it ends;
        // readers open it through /proc.
        #[cfg(target_os = "linux")]
        let (name, file) = {
            use std::os::fd::{AsRawFd, FromRawFd};
            let _ = serial;
            // SAFETY: memfd_create with a NUL-terminated name; the result is checked.
            let fd =
                unsafe { libc::memfd_create(c"myPresenter-preview".as_ptr(), libc::MFD_CLOEXEC) };
            if fd < 0 {
                return Err(std::io::Error::last_os_error());
            }
            // SAFETY: `fd` is a new descriptor owned by nothing else.
            let file = unsafe { std::fs::File::from_raw_fd(fd) };
            let name = format!("/proc/{}/fd/{}", std::process::id(), file.as_raw_fd());
            (name, file)
        };
        #[cfg(target_os = "macos")]
        let (name, file, posix) = {
            let _ = serial;
            let (posix, file) = PosixName::create()?;
            (posix.0.to_str().unwrap().to_owned(), file, posix)
        };
        #[cfg(unix)]
        let (ptr, map) = {
            file.set_len(len as u64)?;
            // SAFETY: a new file only this process writes; readers map it read-only.
            let mut map = unsafe { memmap2::MmapOptions::new().len(len).map_mut(&file)? };
            (map.as_mut_ptr(), map)
        };
        // SAFETY: the mapping is `len` bytes, at least HEADER; it starts zeroed (sequence 0).
        unsafe {
            let header = [MAGIC, VERSION, width, height, stride, RGBA8, SLOTS, HEADER];
            std::ptr::copy_nonoverlapping(header.as_ptr() as *const u8, ptr, 32);
        }
        let web = (width <= WEB_WIDTH && height <= WEB_HEIGHT).then(|| Arc::new(WebFrame::default()));
        if let Some(slot) = &web {
            if let Ok(mut frames) = web_frames().lock() {
                frames.insert(name.clone(), Arc::downgrade(slot));
            }
        }
        Ok(Shm {
            name,
            ptr,
            frame_bytes,
            written: 0,
            content_sequence: 0,
            web,
            web_changed: false,
            #[cfg(windows)]
            handle,
            #[cfg(not(windows))]
            _map: (map, file),
            #[cfg(target_os = "macos")]
            _posix: posix,
        })
    }

    fn sequence(&self) -> &AtomicU64 {
        // SAFETY: offset 32 is 8-aligned (mappings are page-aligned) and inside the header.
        unsafe { &*(self.ptr.add(32) as *const AtomicU64) }
    }

    /// A new subscription must not see the previous JPEG, even while a reader holds the slot.
    pub fn scene_started(&self) {
        if let Some(web) = &self.web {
            web.covered.store(self.written, Ordering::Release);
        }
    }

    /// Writes one frame (`stride * height` bytes) into the next slot, then publishes it.
    pub fn write(&mut self, rows: &[u8]) {
        let slot = (self.written % SLOTS as u64) as usize;
        let n = rows.len().min(self.frame_bytes);
        // SAFETY: the slot lies inside the mapping; readers never write.
        unsafe {
            let dst = self.ptr.add(HEADER as usize + slot * self.frame_bytes);
            std::ptr::copy_nonoverlapping(rows.as_ptr(), dst, n);
        }
        self.written += 1;
        self.content_sequence = self.written;
        self.sequence().store(self.written, Ordering::Release);
        if let Some(slot) = &self.web {
            self.web_changed = WebFrame::publish(slot, self.content_sequence, &rows[..n]);
        }
    }
    /// Publish a still picture again without waking the GPU or the readback queue.
    pub fn repeat(&mut self) -> bool {
        if self.written == 0 {
            return false;
        }
        let frame_bytes = self.frame_bytes;
        let slot = (self.written % u64::from(SLOTS)) as usize;
        let previous = ((self.written - 1) % u64::from(SLOTS)) as usize;
        // SAFETY: this writer owns both slots. The previous slot stays read-only.
        unsafe {
            let source = self.ptr.add(HEADER as usize + previous * frame_bytes);
            // Once this still fills the ring, only the heartbeat sequence changes.
            // A real write resets content_sequence and starts filling it again.
            if self.written - self.content_sequence < u64::from(SLOTS) - 1 {
                let destination = self.ptr.add(HEADER as usize + slot * frame_bytes);
                std::ptr::copy_nonoverlapping(source, destination, frame_bytes);
            }
            self.written += 1;
            self.sequence().store(self.written, Ordering::Release);
            if let Some(web) = &self.web {
                WebFrame::publish(web, self.content_sequence, std::slice::from_raw_parts(source, frame_bytes));
            }
        }
        true
    }

}

impl Drop for Shm {
    fn drop(&mut self) {
        if self.web.is_some() {
            if let Ok(mut frames) = web_frames().lock() {
                frames.remove(&self.name);
            }
        }
        #[cfg(windows)]
        // SAFETY: the view and handle came from create; a reader's own view keeps the block alive.
        unsafe {
            use windows_sys::Win32::System::Memory::{MEMORY_MAPPED_VIEW_ADDRESS, UnmapViewOfFile};
            UnmapViewOfFile(MEMORY_MAPPED_VIEW_ADDRESS {
                Value: self.ptr as *mut _,
            });
            windows_sys::Win32::Foundation::CloseHandle(self.handle);
        }
    }
}

/// A rendered audience screen can feed many simultaneous monitors. Reuse
/// only pixels produced on this tick for the same screen and exact size.
/// Never combine Next monitors, which can have different pending commands.
#[derive(Default)]
pub struct Readbacks {
    live: Vec<((usize, u32, u32), usize)>,
    count: usize,
}

impl Readbacks {
    /// Returns the shared readback index and whether to draw this picture.
    pub fn assign(&mut self, screen: usize, width: u32, height: u32, next: bool) -> (usize, bool) {
        let key = (screen, width, height);
        if !next {
            if let Some((_, index)) = self.live.iter().find(|(k, _)| *k == key) {
                return (*index, false);
            }
            self.live.push((key, self.count));
        }
        self.count += 1;
        (self.count - 1, true)
    }
}

/// A preview a client asked for.
pub struct Preview {
    pub client: u64,
    /// Index into the core's screens.
    pub screen: usize,
    /// Empty: the screen itself, scaled down. Else the screen as these commands would leave the show
    /// (the Next monitor), drawn offscreen at the preview's size.
    pub next: Vec<Command>,
    pub show: Option<Show>,
    /// The screen at the preview's size, for drawing the Next.
    pub small: Screen,
    pub out: renderer::Output,
    pub shm: Shm,
    #[cfg(windows)]
    shared: Option<renderer::SharedPreview>,
    min_gap: f64,
    last: f64,
    cue_at: f64,
    /// What the Next showed when last written; its screen changed since (screen previews); when
    /// it was last written. An unchanged preview is written twice a second, not at its full rate.
    pub drawn: Option<crate::show::Drawn>,
    pub stale: bool,
    pub written: f64,
    /// For a browser that draws the screen itself, and when a Next was last looked at for it.
    pub scene: Option<crate::web_scene::Stream>,
    pub scene_at: f64,
}

#[cfg(windows)]
impl Preview {
    /// Poll even between scheduled draws, so the raster thread can start its
    /// copy before the next preview is due. Never wait on the Flutter process.
    pub fn finish_shared(&mut self, r: &renderer::Renderer) {
        if let Some(slot) = self.shared.as_mut() {
            if let Some(handle) = slot.completed(r) {
                self.shm.publish_gpu(handle);
            }
        }
    }

    pub fn shared_frame(&mut self, r: &mut renderer::Renderer, src: &renderer::Output)
        -> Option<renderer::SharedFrame>
    {
        use renderer::SharedFrame;
        match self.shm.gpu_state().load(Ordering::Acquire) {
            1 => {
                let slot = self.shared.get_or_insert_with(|| renderer::SharedPreview::open(r, &self.out));
                match slot.frame(r, &self.out, src, self.stale) {
                    SharedFrame::Opening => return None,
                    SharedFrame::Unsupported => self.shm.gpu_state().store(3, Ordering::Release),
                    other => return Some(other),
                }
            }
            2 => return Some(SharedFrame::Busy),
            _ => {}
        }
        // The detached window, a diagnostic reader, or an incompatible
        // adapter needs fresh CPU pixels even when the screen is still.
        if self.shared.take().is_some() {
            self.stale = true;
        }
        None
    }
}

impl Preview {
    /// A queued copy is not yet a picture on the operator's monitor. A failed
    /// read must retry even a still frame, for both Live and Next.
    pub fn readback(&mut self, t: f64) -> (&renderer::Output, impl FnMut(&[u8]) -> bool + '_) {
        let Self { out, shm, stale, drawn, written, .. } = self;
        (out, move |rows: &[u8]| {
            if rows.len() != shm.frame_bytes {
                *stale = true;
                *drawn = None;
                return false;
            }
            shm.write(rows);
            *stale = false;
            *written = t;
            true
        })
    }

    /// Reserve a turn at clock time `t` and master `rate`. Only a successful copy advances `written`.
    pub fn due(&mut self, t: f64, rate: f64) -> bool {
        // Web bridges subscribe per client and screen. Native textures keep their requested cadence.
        let web = self.shm.web.as_ref().is_some_and(|slot| Arc::strong_count(slot) > 1);
        let gap = preview_gap(self.min_gap, web, t - self.cue_at);
        // One retry on the next rendered frame if the cue opened on the old
        // picture. Then resume the normal cap, even for a second duplicate.
        let retry = web && self.stale && self.last == self.cue_at && !self.shm.web_changed;
        if retry || t - self.last >= gap - 0.5 / rate {
            // A repeated still keeps native readers alive. It does not consume a Web frame
            // slot or postpone the first changed picture after a quiet interval.
            if !web || self.stale || !self.next.is_empty() {
                self.last = t;
            }
            return true;
        }
        false
    }
}

fn preview_gap(min_gap: f64, web: bool, since_cue: f64) -> f64 {
    if web && since_cue > WEB_CUE_WINDOW {
        min_gap.max(0.5)
    } else {
        min_gap
    }
}

/// The largest size within `w` x `h` with the screen's aspect, never above the screen's own.
fn fit(screen: &Screen, w: u32, h: u32) -> (u32, u32) {
    let (sw, sh) = (screen.width as f64, screen.height as f64);
    let k = (w as f64 / sw).min(h as f64 / sh).min(1.0);
    (
        ((sw * k).round() as u32).max(16),
        ((sh * k).round() as u32).max(16),
    )
}

#[derive(Default)]
pub struct Previews {
    pub list: Vec<Preview>,
    made: u64,
}

impl Previews {
    /// Replaces `client`'s previews with `wanted`. A preview of the same screen, kind and size keeps
    /// its shared block (and name); the others are dropped. `screens` are the core's, in order.
    pub fn set(
        &mut self,
        client: u64,
        wanted: &[pb::PreviewRequest],
        screens: &[&Screen],
        r: &renderer::Renderer,
    ) -> Result<pb::PreviewsInfo, String> {
        if wanted.len() > MAX_PER_CLIENT {
            return Err(format!("at most {MAX_PER_CLIENT} previews"));
        }
        // Reserve every new block before taking a running monitor away. A refused
        // request leaves the previous subscription and its still pictures intact.
        enum Block { Keep(usize), New(Shm) }
        let mut available: Vec<_> = self.list.iter().filter(|p| p.client == client).collect();
        let mut asked = Vec::new();
        for w in wanted {
            // a screen this computer does not draw (output "none", or not set up here): no picture
            let Some(screen) = screens.iter().position(|s| s.id == w.screen_id) else {
                asked.push(None);
                continue;
            };
            if w.width == 0 || w.height == 0 || !w.max_fps.is_finite() || w.max_fps < 0.0 {
                return Err("a preview needs a width, a height and a max_fps of 0 or more".into());
            }
            let next = w
                .next
                .iter()
                .cloned()
                .map(crate::control::live)
                .collect::<Result<Vec<_>, _>>()?;
            let (width, height) = fit(screens[screen], w.width, w.height);
            let scene = w.scene == renderer::wire::SCENE_FORMAT;
            let block = if let Some(k) = available.iter().position(|p| {
                p.screen == screen
                    && p.next.is_empty() == next.is_empty()
                    && (p.out.width, p.out.height) == (width, height)
                    && p.scene.is_some() == scene
            }) {
                available.remove(k);
                Block::Keep(k)
            } else {
                self.made += 1;
                Block::New(Shm::create(self.made, width, height, renderer::padded_row(width))
                    .map_err(|e| format!("shared memory for a preview: {e}"))?)
            };
            asked.push(Some((screen, next, width, height, w.max_fps, scene, block)));
        }
        let mut old: Vec<Preview> = Vec::new();
        let mut i = 0;
        while i < self.list.len() {
            if self.list[i].client == client {
                old.push(self.list.remove(i));
            } else {
                i += 1;
            }
        }
        let mut info = Vec::new();
        for a in asked {
            let Some((screen, next, width, height, fps, scene, block)) = a else {
                info.push(pb::PreviewInfo::default());
                continue;
            };
            let mut p = match block {
                Block::Keep(k) => old.remove(k),
                Block::New(shm) => {
                    let shm_name = shm.name.clone();
                    Preview {
                        client,
                        screen,
                        next: Vec::new(),
                        show: None,
                        small: Screen {
                            width,
                            height,
                            ..screens[screen].clone()
                        },
                        out: r.offscreen_output(width, height),
                        shm,
                        #[cfg(windows)]
                        shared: None,
                        min_gap: 0.0,
                        last: f64::NEG_INFINITY,
                        cue_at: f64::NEG_INFINITY,
                        drawn: None,
                        stale: true,
                        written: f64::NEG_INFINITY,
                        scene: scene.then(|| crate::web_scene::Stream::open(&shm_name)),
                        scene_at: f64::NEG_INFINITY,
                    }
                }
            };
            p.next = next;
            p.show = None; // look_ahead fills it
            p.min_gap = if fps > 0.0 { 1.0 / fps as f64 } else { 0.0 };
            info.push(pb::PreviewInfo {
                name: p.shm.name.clone(),
                width,
                height,
                stride: renderer::padded_row(width),
                format: RGBA8,
                slots: SLOTS,
                header_bytes: HEADER,
                scene: if scene { renderer::wire::SCENE_FORMAT } else { 0 },
            });
            self.list.push(p);
        }
        Ok(pb::PreviewsInfo { previews: info })
    }

    /// The core's screens changed while running: each preview finds its screen again by id (and
    /// draws it at once); one whose screen is gone stops, and its client asks again for the new list.
    pub fn remap(&mut self, screens: &[&Screen]) {
        self.list.retain_mut(|p| {
            let Some(i) = screens.iter().position(|s| s.id == p.small.id) else {
                return false;
            };
            p.screen = i;
            p.small = Screen {
                width: p.small.width,
                height: p.small.height,
                ..screens[i].clone()
            };
            (p.stale, p.show, p.drawn) = (true, None, None);
            true
        });
    }

    /// Lays out every Next monitor again from the live show (after a change, or a new request).
    pub fn look_ahead(&mut self, cue: &crate::cue::Cue, now: f64) {
        for p in &mut self.list {
            p.cue_at = now;
            if !p.next.is_empty() {
                p.show = cue.ahead(&p.next, now).ok(); // a command that no longer applies: no picture
            }
        }
    }
}

#[cfg(all(test, not(windows)))]
mod tests {
    use super::*;

    #[test]
    fn concurrent_monitors_share_only_matching_live_pixels() {
        let mut batch = Readbacks::default();
        assert_eq!(batch.assign(3, 400, 225, false), (0, true));
        assert_eq!(batch.assign(3, 400, 225, true), (1, true));
        assert_eq!(batch.assign(3, 400, 225, true), (2, true));
        assert_eq!(batch.assign(3, 400, 225, false), (0, false));
        assert_eq!(batch.assign(3, 640, 360, false), (3, true));
        assert_eq!(batch.assign(4, 400, 225, false), (4, true));
        assert_eq!(batch.assign(3, 640, 360, false), (3, false));
    }

    #[test]
    #[cfg(target_pointer_width = "64")]
    fn a_refused_preview_batch_keeps_the_existing_monitors() {
        let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf");
        let r = renderer::Renderer::for_slide_check(font.to_vec(), false);
        let screen = Screen { id: "a".into(), width: 64, height: 32, ..Screen::default() };
        // The ring size overflows in checked_mul before any allocation.
        let oversized = Screen { id: "b".into(), width: 1_000_000_000, height: 2_000_000_000, ..Screen::default() };
        let screens = [&screen, &oversized];
        let ask = |id: &str, width, height| pb::PreviewRequest {
            screen_id: id.into(), width, height, ..Default::default()
        };
        let full = ask("a", 64, 32);
        let small = ask("a", 32, 16);
        let mut monitors = Previews::default();
        let first = monitors.set(1, &[full.clone(), small.clone()], &screens, &r).unwrap();
        monitors.set(2, std::slice::from_ref(&full), &screens, &r).unwrap();
        let fail = ask("b", oversized.width, oversized.height);
        let error = monitors.set(1, &[small.clone(), ask("a", 48, 24), fail], &screens, &r).unwrap_err();
        assert!(error.contains("preview size overflow"));
        assert_eq!(monitors.list.len(), 3);
        assert_eq!(monitors.list[0].shm.name, first.previews[0].name);
        assert_eq!(monitors.list[1].shm.name, first.previews[1].name);
        assert_eq!(monitors.list[2].client, 2);
        let switched = monitors.set(1, &[small, full], &screens, &r).unwrap();
        assert_eq!(switched.previews[0], first.previews[1]);
        assert_eq!(switched.previews[1], first.previews[0]);
    }

    #[test]
    fn a_failed_monitor_copy_never_publishes_a_slot_or_suppresses_the_retry() {
        let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf");
        let r = renderer::Renderer::for_slide_check(font.to_vec(), false);
        let screen = Screen { id: "a".into(), width: 64, height: 32, ..Screen::default() };
        let request = pb::PreviewRequest { screen_id: screen.id.clone(), width: 64, height: 32, ..Default::default() };
        let mut monitors = Previews::default();
        monitors.set(1, &[request], &[&screen], &r).unwrap();
        let p = &mut monitors.list[0];
        let frame = vec![1; p.shm.frame_bytes];
        assert!(p.readback(1.).1(&frame));
        p.drawn = crate::show::Frame::blank().drawn(&r);
        assert!(p.drawn.is_some());
        assert!(!p.readback(2.).1(&[]));
        assert!(p.stale && p.drawn.is_none());
        assert_eq!((p.shm.written, p.written), (1, 1.));
        assert!(p.readback(3.).1(&frame));
        assert!(!p.stale);
        assert_eq!((p.shm.written, p.written), (2, 3.));
    }

    #[test]
    fn only_web_returns_to_low_rate_after_a_cue() {
        let gap = 1.0 / f64::from(WEB_CUE_FPS);
        assert_eq!(preview_gap(gap, true, 0.0), gap);
        assert_eq!(preview_gap(gap, true, 0.4), gap);
        assert_eq!(preview_gap(gap, true, 0.6), 0.5);
        assert_eq!(preview_gap(1.0, true, 0.6), 1.0);
        assert_eq!(preview_gap(1.0 / 30.0, false, 20.0), 1.0 / 30.0);
    }

    #[test]
    fn heartbeats_keep_every_slot_current_after_a_new_picture() {
        let mut shm = Shm::create(222, 2, 2, 8).unwrap();
        let mut sequence = 0;
        for colour in [7u8, 99, 12] {
            shm.write(&[colour; 16]);
            sequence += 1;
            for _ in 0..2 * SLOTS {
                assert!(shm.repeat());
                sequence += 1;
                assert_eq!(shm.sequence().load(Ordering::Acquire), sequence);
                let slot = ((sequence - 1) % u64::from(SLOTS)) as usize;
                // SAFETY: read the published slot from this test's own mapping.
                let bytes = unsafe { std::slice::from_raw_parts(shm.ptr.add(HEADER as usize + slot * 16), 16) };
                assert_eq!(bytes, [colour; 16]);
            }
        }
    }

    #[test]
    fn a_return_to_booth_pictures_delivers_the_same_still_once_after_a_web_scene() {
        let mut shm = Shm::create(224, 2, 2, 8).unwrap();
        let ready = Arc::new(tokio::sync::Notify::new());
        let source = WebFrame::subscribe(&shm.name, 16, &ready).unwrap();
        let mut pixels = Vec::new();
        shm.write(&[7; 16]);
        let first = source.copy_after(0, &mut pixels).unwrap();
        // The browser draws another slide on top of this one, then needs the still again.
        shm.scene_started();
        shm.repeat();
        assert!(source.copy_after(0, &mut pixels).is_none());
        shm.write(&[7; 16]);
        let again = source.copy_after(first, &mut pixels).expect("return to the booth");
        assert_eq!(pixels, [7; 16]);
        shm.write(&[7; 16]);
        assert_eq!(source.copy_after(again, &mut pixels), None);
    }

    #[test]
    fn a_duplicate_cue_frame_does_not_wake_a_web_decoder_or_consume_its_next_picture() {
        let mut shm = Shm::create(221, 2, 2, 8).unwrap();
        let ready = Arc::new(tokio::sync::Notify::new());
        let source = WebFrame::subscribe(&shm.name, 16, &ready).unwrap();
        let mut pixels = Vec::new();
        shm.write(&[7; 16]);
        let first = source.copy_after(0, &mut pixels).unwrap();
        assert!(shm.web_changed);
        shm.write(&[7; 16]);
        assert!(!shm.web_changed);
        assert_eq!(source.copy_after(first, &mut pixels), None);
        assert_eq!(shm.written, 2); // the local preview always receives its frame
        shm.write(&[8; 16]);
        assert!(shm.web_changed);
        assert!(source.copy_after(first, &mut pixels).is_some());
        assert_eq!(pixels, [8; 16]);
    }

    /// The layout a reader relies on: header fields, the sequence, and the latest frame's slot.
    #[test]
    fn shared_texture_acknowledgement_cannot_revive_a_closed_reader() {
        let mut shm = Shm::create(223, 2, 2, 8).unwrap();
        shm.write(&[42; 16]);
        assert_eq!(shm.gpu_state().load(Ordering::Acquire), 0);
        shm.gpu_state().store(1, Ordering::Release);
        shm.publish_gpu(1234);
        assert_eq!(shm.gpu_state().load(Ordering::Acquire), 2);
        assert_eq!(shm.gpu_handle().load(Ordering::Relaxed), 1234);
        assert_eq!(shm.sequence().load(Ordering::Acquire), 1);
        shm.gpu_state().store(3, Ordering::Release);
        shm.publish_gpu(1234);
        assert_eq!(shm.gpu_state().load(Ordering::Acquire), 3);
        assert!(shm.repeat());
        assert_eq!(shm.sequence().load(Ordering::Acquire), 2);
    }

    #[test]
    fn frames_rotate_through_the_slots() {
        let mut shm = Shm::create(1, 2, 2, 8).unwrap();
        assert!(!shm.repeat());
        let name = shm.name.clone();
        for n in 1..=4u8 {
            shm.write(&[n; 16]);
        }
        assert!(shm.repeat());
        #[cfg(target_os = "linux")]
        let b = std::fs::read(&name).unwrap();
        #[cfg(target_os = "macos")]
        let b = read_posix(&shm._posix.0, 64 + 3 * 16).unwrap();
        let u32_at = |o: usize| u32::from_le_bytes(b[o..o + 4].try_into().unwrap());
        assert_eq!(
            (0..8).map(|i| u32_at(i * 4)).collect::<Vec<_>>(),
            [MAGIC, 1, 2, 2, 8, RGBA8, SLOTS, HEADER]
        );
        let seq = u64::from_le_bytes(b[32..40].try_into().unwrap());
        assert_eq!(seq, 5);
        let slot = ((seq - 1) % SLOTS as u64) as usize;
        let at = HEADER as usize + slot * 16;
        assert_eq!(&b[at..at + 16], &[4u8; 16]);
        #[cfg(target_os = "linux")]
        {
            use std::os::unix::fs::MetadataExt;
            let inode = std::fs::metadata(&name).unwrap().ino();
            drop(shm);
            // Another test can open an unrelated file using this fd number before the assertion.
            assert!(std::fs::metadata(&name).map_or(true, |next| next.ino() != inode));
        }
        #[cfg(target_os = "macos")]
        {
            drop(shm);
            assert!(read_posix(&std::ffi::CString::new(name).unwrap(), 112).is_err());
        }
    }

    fn read_posix(name: &std::ffi::CStr, len: usize) -> std::io::Result<memmap2::Mmap> {
        use std::os::fd::FromRawFd;
        let fd = unsafe { libc::shm_open(name.as_ptr(), libc::O_RDONLY, 0u32) };
        if fd < 0 { return Err(std::io::Error::last_os_error()); }
        let file = unsafe { std::fs::File::from_raw_fd(fd) };
        unsafe { memmap2::MmapOptions::new().len(len).map(&file) }
    }

    #[test]
    fn a_posix_reader_can_finish_its_frame_after_unlink() {
        let (owner, file) = PosixName::create().unwrap();
        let name = owner.0.clone();
        assert!(name.as_bytes().len() <= 31);
        file.set_len(4096).unwrap();
        let mut writer = unsafe { memmap2::MmapMut::map_mut(&file).unwrap() };
        let reader = read_posix(&name, 4096).unwrap();
        writer[55] = 123;
        drop((owner, writer, file));
        assert!(read_posix(&name, 4096).is_err());
        assert_eq!(reader[55], 123);
    }
}
