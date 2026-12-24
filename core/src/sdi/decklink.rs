//! The few calls of Blackmagic's DeckLink driver that an output needs. The driver comes with the
//! Desktop Video program of the card, is found while running and is never shipped with myPresenter.
//!
//! Interface version 12.0, which later drivers keep serving. Numbers and the order of the calls are
//! those of DeckLinkAPI.h (Copyright (c) 2021 Blackmagic Design, licence in core/tests/decklink/).
//! core/tests/decklink/driver.cpp is a driver made from that header, so a wrong slot fails a test.

use std::ffi::{c_long, c_void};
use std::ptr::{NonNull, null, null_mut};

type Result = i32;
type Slots = *const *const c_void;
const NO_INTERFACE: Result = if cfg!(windows) { 0x8000_4002_u32 as i32 } else { 0x8000_0004_u32 as i32 };

const ITERATOR: u128 = 0x50FB36CD_3063_4B73_BDBB_958087F2D8BA;
const OUTPUT: u128 = 0xBE2D9020_461E_442F_84B7_E949CB953B9D;
const ATTRIBUTES: u128 = 0x17D4BF8E_4911_473A_80A0_731CF6FF345B;
const KEYER: u128 = 0x89AFCAF5_65F8_421E_98F7_96FE5F5BFBA3;
const CALLBACK: u128 = 0x20AA5225_1958_47CB_820B_80A8D521A6EE;
const UNKNOWN: u128 = 0x00000000_0000_0000_C000_000000000046;

const EXTERNAL_KEYING: u32 = 0x6B65_7965; // 'keye'
const PERSISTENT_ID: u32 = 0x7065_6964; // 'peid'
const DEVICE_HANDLE: u32 = 0x6465_7668; // 'devh'
const CONNECTIONS: u32 = 0x766F_636E; // 'vocn'
const SDI: i64 = 1 | 1 << 2; // coaxial or optical
const BGRA: u32 = 0x4247_5241;
const NO_CONVERSION: u32 = 0x6E6F_6E65; // 'none'
const PROGRESSIVE: u32 = 0x7072_6F67; // 'prog'
const FOR_KEYING: u32 = 1;

/// How each system passes an interface id: Windows by address, the others the sixteen bytes.
#[cfg(windows)]
mod id {
    #[repr(C)]
    #[derive(Clone, Copy, PartialEq)]
    pub struct Id(u32, u16, u16, [u8; 8]);
    pub const fn id(v: u128) -> Id {
        Id((v >> 96) as u32, (v >> 80) as u16, (v >> 64) as u16, (v as u64).to_be_bytes())
    }
    pub type Passed = *const Id;
    pub fn pass(id: &Id) -> Passed { id }
    /// # Safety
    /// `id` is an id that the caller passed.
    pub unsafe fn passed(id: Passed) -> Id { unsafe { *id } }
}
#[cfg(not(windows))]
mod id {
    #[repr(C)]
    #[derive(Clone, Copy, PartialEq)]
    pub struct Id([u8; 16]);
    pub const fn id(v: u128) -> Id { Id(v.to_be_bytes()) }
    pub type Passed = Id;
    pub fn pass(id: &Id) -> Passed { *id }
    /// # Safety
    /// None: the id came by value.
    pub unsafe fn passed(id: Passed) -> Id { id }
}
use id::{Id, Passed, id, pass, passed};

/// One counted reference to an object of the driver.
struct Object(NonNull<Slots>);

// SAFETY: DeckLink objects may be used from any thread (COM's multithreaded apartment on Windows).
unsafe impl Send for Object {}

/// Calls slot `$slot` of an object. The types are those of the header.
macro_rules! call {
    ($object:expr, $slot:expr, ($($kind:ty),*) -> $result:ty, $($value:expr),*) => {{
        let this = $object.0.as_ptr();
        // SAFETY: the object is alive while its reference is, and the slot has this type in DeckLinkAPI.h.
        unsafe {
            let f: extern "system" fn(*mut Slots $(, $kind)*) -> $result = std::mem::transmute(*(*this).add($slot));
            f(this $(, $value)*)
        }
    }};
}

impl Object {
    fn new(raw: *mut c_void) -> Option<Object> { NonNull::new(raw.cast()).map(Object) }

    fn query(&self, kind: u128) -> Option<Object> {
        let mut found = null_mut();
        (call!(self, 0, (Passed, *mut *mut c_void) -> Result, pass(&id(kind)), &mut found) == 0)
            .then(|| Object::new(found)).flatten()
    }

    fn next(&self) -> Option<Object> {
        let mut found = null_mut();
        (call!(self, 3, (*mut *mut c_void) -> Result, &mut found) == 0).then(|| Object::new(found)).flatten()
    }

    fn text(&self, slot: usize) -> Option<String> {
        let mut text = null_mut();
        (call!(self, slot, (*mut *mut c_void) -> Result, &mut text) == 0 && !text.is_null()).then(|| system::text(text))
    }

    fn flag(&self, what: u32) -> bool {
        let mut on = 0i32; // one byte or four, by system
        call!(self, 3, (u32, *mut i32) -> Result, what, &mut on) == 0 && on != 0
    }

    fn number(&self, what: u32) -> Option<i64> {
        let mut value = 0;
        (call!(self, 4, (u32, *mut i64) -> Result, what, &mut value) == 0).then_some(value)
    }

    fn words(&self, what: u32) -> Option<String> {
        let mut text = null_mut();
        (call!(self, 6, (u32, *mut *mut c_void) -> Result, what, &mut text) == 0 && !text.is_null())
            .then(|| system::text(text))
    }
}

impl Drop for Object {
    fn drop(&mut self) { call!(self, 2, () -> u32,); }
}

/// The cards that the driver lists now. Empty without the driver.
fn devices() -> Vec<Object> {
    let Some(list) = system::iterator() else { return Vec::new() };
    std::iter::from_fn(|| list.next()).take(64).collect()
}

#[derive(Clone, Debug, PartialEq)]
pub struct Card {
    /// The same after a restart of the computer.
    pub id: String,
    pub name: String,
    /// It sends the lyrics on one connector and their key on another.
    pub key_and_fill: bool,
}

fn card(device: &Object) -> Option<(Card, Object)> {
    let output = device.query(OUTPUT)?;
    let about = device.query(ATTRIBUTES)?;
    if about.number(CONNECTIONS).is_some_and(|c| c & SDI == 0) { return None; }
    let name = device.text(4).or_else(|| device.text(3)).filter(|n| !n.trim().is_empty())?;
    let id = about.number(PERSISTENT_ID).map(|n| format!("{n:x}")).or_else(|| about.words(DEVICE_HANDLE)).unwrap_or_else(|| name.clone());
    Some((Card { id, name, key_and_fill: about.flag(EXTERNAL_KEYING) }, output))
}

pub fn cards() -> Vec<Card> { devices().iter().filter_map(card).map(|(c, _)| c).collect() }

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Format {
    pub width: u32,
    pub height: u32,
    pub fps: f64,
    /// The key goes out on the second connector.
    pub key: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Problem {
    NotConnected,
    InUse,
    /// The card cannot send this size at this rate.
    Format,
    NoKey,
}

/// Counts the frames that the card is done with. The driver keeps a reference of its own.
#[repr(C)]
struct Callback {
    slots: *const [*const c_void; 7],
    references: std::sync::atomic::AtomicU32,
    done: std::sync::mpsc::Sender<()>,
}

struct Table([*const c_void; 7]);
// SAFETY: only addresses of functions.
unsafe impl Sync for Table {}
// The last two are the destructor's places in the header's class. Nobody calls them.
static CALLBACKS: Table = Table([
    asked as *const c_void, kept as *const c_void, released as *const c_void,
    completed as *const c_void, stopped as *const c_void, null(), null(),
]);

extern "system" fn asked(this: *mut Callback, kind: Passed, out: *mut *mut c_void) -> Result {
    // SAFETY: the driver passes its own arguments.
    unsafe {
        let kind: Id = passed(kind);
        if kind != id(UNKNOWN) && kind != id(CALLBACK) {
            *out = null_mut();
            return NO_INTERFACE;
        }
        kept(this);
        *out = this.cast();
    }
    0
}
extern "system" fn kept(this: *mut Callback) -> u32 {
    // SAFETY: a caller holds a reference.
    unsafe { (*this).references.fetch_add(1, std::sync::atomic::Ordering::Relaxed) + 1 }
}
extern "system" fn released(this: *mut Callback) -> u32 {
    // SAFETY: a caller gives its reference back. The last one frees the object.
    unsafe {
        let left = (*this).references.fetch_sub(1, std::sync::atomic::Ordering::AcqRel) - 1;
        if left == 0 { drop(Box::from_raw(this)); }
        left
    }
}
extern "system" fn completed(this: *mut Callback, _frame: *mut c_void, _result: u32) -> Result {
    // SAFETY: the object is alive while the driver can call it.
    unsafe { let _ = (*this).done.send(()); }
    0
}
extern "system" fn stopped(_this: *mut Callback) -> Result { 0 }

/// Frames between a picture and the connector. One less stutters when Windows is late once.
const AHEAD: usize = 3;

/// A card that sends pictures, at the pace of its own clock.
pub struct Playing {
    output: Object,
    keyer: Option<Object>,
    frames: Vec<(Object, u64)>,
    done: std::sync::mpsc::Receiver<()>,
    /// The next frame to fill; they go round, because the card finishes them in order.
    at: usize,
    time: i64,
    duration: i64,
    scale: i64,
    row: usize,
    height: usize,
    /// "1080p59.94"
    pub signal: String,
}

impl Playing {
    /// Opens card `id` and starts it with black frames.
    pub fn start(id: &str, f: Format) -> std::result::Result<Playing, Problem> {
        let (card, output) = devices().iter().filter_map(card).find(|(c, _)| c.id == id).ok_or(Problem::NotConnected)?;
        if f.key && !card.key_and_fill { return Err(Problem::NoKey); }
        let mode = modes(&output, f).ok_or(Problem::Format)?;
        // the driver answers "access denied" when another program has the card
        if call!(output, 7, (u32, u32) -> Result, mode.id, 0) != 0 { return Err(Problem::InUse); }
        let (to, done) = std::sync::mpsc::channel();
        let callback = Object::new(Box::into_raw(Box::new(Callback {
            slots: &CALLBACKS.0, references: 1.into(), done: to,
        })).cast()).expect("a new object");
        call!(output, 14, (*mut Slots) -> Result, callback.0.as_ptr());
        // from here Drop stops the card again
        let mut playing = Playing {
            keyer: output.query(KEYER), output, frames: Vec::new(), done, at: 0, time: 0,
            duration: mode.duration, scale: mode.scale, row: f.width as usize * 4, height: f.height as usize,
            signal: format!("{}p{}", f.height, trimmed(mode.scale as f64 / mode.duration as f64)),
        };
        if let Some(keyer) = &playing.keyer {
            let ok = if f.key {
                call!(keyer, 3, (i32) -> Result, 1) == 0 && call!(keyer, 4, (u8) -> Result, 255) == 0
            } else {
                call!(keyer, 7, () -> Result,);
                true
            };
            if !ok { return Err(Problem::NoKey); }
        } else if f.key {
            return Err(Problem::NoKey);
        }
        for _ in 0..AHEAD {
            let mut frame = null_mut();
            let (w, h) = (f.width as i32, f.height as i32);
            call!(playing.output, 10, (i32, i32, i32, u32, u32, *mut *mut c_void) -> Result, w, h, w * 4, BGRA, 0, &mut frame);
            playing.frames.push((Object::new(frame).ok_or(Problem::InUse)?, u64::MAX));
        }
        let mut black = vec![0; playing.row * playing.height];
        if !f.key { black.iter_mut().skip(3).step_by(4).for_each(|a| *a = 255); }
        for _ in 0..AHEAD { playing.fill(0, &black)?; }
        if call!(playing.output, 25, (i64, i64, f64) -> Result, 0, playing.scale, 1.0) != 0 { return Err(Problem::InUse); }
        Ok(playing)
    }

    /// Waits until the card needs a frame. An error: the card stopped or was unplugged.
    pub fn wait(&self) -> std::result::Result<(), Problem> {
        self.done.recv_timeout(std::time::Duration::from_secs(2)).map_err(|_| Problem::NotConnected)
    }

    /// Gives the card its next frame: `picture` as BGRA rows. `version` tells which picture it is,
    /// so one that does not change is copied once for each frame.
    pub fn fill(&mut self, version: u64, picture: &[u8]) -> std::result::Result<(), Problem> {
        let (frame, holds) = &mut self.frames[self.at];
        if *holds != version {
            let mut bytes: *mut c_void = null_mut();
            let row = call!(frame, 5, () -> c_long,) as usize;
            call!(frame, 8, (*mut *mut c_void) -> Result, &mut bytes);
            if bytes.is_null() || row < self.row || picture.len() != self.row * self.height { return Err(Problem::InUse); }
            for (y, from) in picture.chunks_exact(self.row).enumerate() {
                // SAFETY: the frame has `height` rows of `row` bytes, and the card is done with it.
                unsafe { std::ptr::copy_nonoverlapping(from.as_ptr(), bytes.cast::<u8>().add(y * row), self.row); }
            }
            *holds = version;
        }
        let frame = frame.0.as_ptr();
        if call!(self.output, 13, (*mut Slots, i64, i64, i64) -> Result, frame, self.time, self.duration, self.scale) != 0 {
            return Err(Problem::NotConnected);
        }
        self.time += self.duration;
        self.at = (self.at + 1) % AHEAD;
        Ok(())
    }
}

impl Drop for Playing {
    fn drop(&mut self) {
        call!(self.output, 26, (i64, *mut i64, i64) -> Result, 0, null_mut(), 0);
        call!(self.output, 14, (*mut Slots) -> Result, null_mut());
        if let Some(keyer) = &self.keyer { call!(keyer, 7, () -> Result,); }
        call!(self.output, 8, () -> Result,);
    }
}

#[derive(Clone, Copy)]
struct Mode { id: u32, duration: i64, scale: i64 }

/// The card's mode for this format, or the one at half the rate for a card that ends at 30 fps.
fn modes(output: &Object, f: Format) -> Option<Mode> {
    let mut list = null_mut();
    call!(output, 5, (*mut *mut c_void) -> Result, &mut list);
    let list = Object::new(list)?;
    let fits: Vec<Mode> = std::iter::from_fn(|| list.next()).take(500).filter_map(|m| {
        let size = (call!(m, 5, () -> c_long,), call!(m, 6, () -> c_long,));
        let (mut duration, mut scale) = (0, 0);
        call!(m, 7, (*mut i64, *mut i64) -> Result, &mut duration, &mut scale);
        let progressive = call!(m, 8, () -> u32,) == PROGRESSIVE;
        (progressive && duration > 0 && size == (f.width as c_long, f.height as c_long))
            .then(|| Mode { id: call!(m, 4, () -> u32,), duration, scale })
    }).collect();
    let supported = |m: &&Mode| {
        let mut yes = 0i32;
        call!(output, 3, (u32, u32, u32, u32, u32, *mut u32, *mut i32) -> Result,
            0, m.id, BGRA, NO_CONVERSION, if f.key { FOR_KEYING } else { 0 }, null_mut(), &mut yes) == 0 && yes != 0
    };
    [f.fps, f.fps / 2.].into_iter().filter(|r| *r > 23.).find_map(|r| {
        fits.iter().filter(|m| (m.scale as f64 / m.duration as f64 - r).abs() < 0.01).find(supported).copied()
    })
}

/// 59.94, 60
fn trimmed(rate: f64) -> String {
    let text = format!("{rate:.2}");
    text.trim_end_matches('0').trim_end_matches('.').to_owned()
}

#[cfg(windows)]
mod system {
    use super::*;
    use windows_sys::Win32::System::Com::{CLSCTX_ALL, COINIT_MULTITHREADED, CoCreateInstance, CoInitializeEx};
    const LIST: u128 = 0xBA6C6F44_6DA5_4DCE_94AA_EE2D1372A676;

    pub fn iterator() -> Option<Object> {
        let mut list = null_mut();
        let (class, kind) = (id(LIST), id(ITERATOR));
        // SAFETY: the class and the interface belong together (DeckLinkAPI.idl). COM stays on for this thread.
        unsafe {
            CoInitializeEx(null(), COINIT_MULTITHREADED as u32);
            (CoCreateInstance((&raw const class).cast(), null_mut(), CLSCTX_ALL, (&raw const kind).cast(), &mut list) == 0)
                .then(|| Object::new(list)).flatten()
        }
    }

    pub fn text(text: *mut c_void) -> String {
        // SAFETY: a BSTR that the driver gave away.
        unsafe {
            let text: *mut u16 = text.cast();
            let length = (0..).take_while(|&i| *text.add(i) != 0).count();
            let words = String::from_utf16_lossy(std::slice::from_raw_parts(text, length));
            windows_sys::Win32::Foundation::SysFreeString(text);
            words
        }
    }
}

#[cfg(not(windows))]
mod system {
    use super::*;
    const LIBRARY: &str = if cfg!(target_os = "macos") { "/Library/Frameworks/DeckLinkAPI.framework/DeckLinkAPI" } else { "libDeckLinkAPI.so" };

    pub fn iterator() -> Option<Object> {
        static DRIVER: std::sync::Mutex<Option<libloading::Library>> = std::sync::Mutex::new(None);
        let mut driver = DRIVER.lock().ok()?;
        if driver.is_none() {
            let path = std::env::var_os("MYPRESENTER_DECKLINK").unwrap_or_else(|| LIBRARY.into()); // tests: a simulated driver
            // SAFETY: Blackmagic's driver, installed by the administrator. It stays loaded.
            *driver = unsafe { libloading::Library::new(path).ok() };
        }
        // SAFETY: the function takes nothing and gives a new object (DeckLinkAPIDispatch.cpp).
        unsafe {
            let make = driver.as_ref()?.get::<extern "C" fn() -> *mut c_void>(b"CreateDeckLinkIteratorInstance_0004").ok()?;
            Object::new(make())
        }.filter(|list| list.query(ITERATOR).is_some())
    }

    #[cfg(not(target_os = "macos"))]
    pub fn text(text: *mut c_void) -> String {
        // SAFETY: a C string from malloc that the driver gave away.
        unsafe {
            let words = std::ffi::CStr::from_ptr(text.cast()).to_string_lossy().into_owned();
            libc::free(text);
            words
        }
    }

    #[cfg(target_os = "macos")]
    pub fn text(text: *mut c_void) -> String {
        #[link(name = "CoreFoundation", kind = "framework")]
        unsafe extern "C" {
            fn CFStringGetCString(text: *const c_void, to: *mut std::ffi::c_char, size: isize, encoding: u32) -> u8;
            fn CFRelease(object: *const c_void);
        }
        let mut words = [0; 1024];
        // SAFETY: a CFString that the driver gave away; 0x08000100 is UTF-8.
        unsafe {
            CFStringGetCString(text, words.as_mut_ptr(), words.len() as isize, 0x0800_0100);
            CFRelease(text);
            std::ffi::CStr::from_ptr(words.as_ptr()).to_string_lossy().into_owned()
        }
    }
}
