//! Controllers as keys for the slides: a MIDI foot pedal, pad or keyboard, and OSC messages from the network.
//! The core runs them, so they also work while the operator window is closed. Everything here is off until the
//! settings name a MIDI device or an OSC port.
//!
//! One action is one word, the same for a MIDI key, for OSC (`/mypresenter/<action>`) and in the settings:
//! next, previous, next-card, previous-card, clear-all, clear-text, section/C, slide/3. A MIDI key can also carry
//! `slides`: this key is slide 1, and the ones after it are slides 2, 3 and so on.
//!
//! While the page of the settings is open, keys and messages only show there and change nothing.

use std::net::UdpSocket;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, MutexGuard};
use std::time::{Duration, Instant};

use api::pb::{self, live_command::Cmd};

/// More than any pedal or pad has keys.
pub const MOST: usize = 128;
/// The keys of one row of slides. A keyboard above it is free for other things.
const ROW: u8 = 32;

/// The controllers in the settings (settings.json).
#[derive(serde::Serialize, serde::Deserialize, Clone, Debug, PartialEq)]
#[serde(default)]
pub struct Controllers {
    /// The name of the MIDI device. Empty: none.
    pub midi: String,
    pub keys: Vec<Key>,
    /// Whether OSC messages arrive, on this UDP port.
    pub osc: bool,
    pub osc_port: u16,
}

impl Default for Controllers {
    fn default() -> Self { Self { midi: String::new(), keys: Vec::new(), osc: false, osc_port: 9000 } }
}

#[derive(serde::Serialize, serde::Deserialize, Clone, Debug, Default, PartialEq)]
#[serde(default)]
pub struct Key {
    /// "note:60", "program:5" or "cc:64", as [`Input`] writes it.
    pub input: String,
    pub action: String,
}

/// What a MIDI device sent. The channel does not count.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Input { Note(u8), Program(u8), Control(u8) }

impl std::fmt::Display for Input {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        match self {
            Input::Note(n) => write!(f, "note:{n}"),
            Input::Program(n) => write!(f, "program:{n}"),
            Input::Control(n) => write!(f, "cc:{n}"),
        }
    }
}

impl std::str::FromStr for Input {
    type Err = ();
    fn from_str(s: &str) -> Result<Self, ()> {
        let (kind, number) = s.split_once(':').ok_or(())?;
        let number = number.parse().ok().filter(|n| *n < 128).ok_or(())?;
        match kind {
            "note" => Ok(Input::Note(number)),
            "program" => Ok(Input::Program(number)),
            "cc" => Ok(Input::Control(number)),
            _ => Err(()),
        }
    }
}

/// Turns MIDI messages into key presses.
#[derive(Default)]
struct Presses {
    /// The controls that are down (a bit for each number). A pedal counts once on its way down, whatever it sends between.
    down: u128,
}

impl Presses {
    fn press(&mut self, message: &[u8]) -> Option<Input> {
        match *message {
            [status, note, velocity, ..] if status & 0xF0 == 0x90 && note < 128 => (velocity > 0).then_some(Input::Note(note)),
            [status, program, ..] if status & 0xF0 == 0xC0 && program < 128 => Some(Input::Program(program)),
            // 120 and up are orders to the device, such as "all notes off".
            [status, control, value, ..] if status & 0xF0 == 0xB0 && control < 120 => {
                let bit = 1u128 << control;
                let was = self.down & bit != 0;
                if value >= 64 { self.down |= bit } else { self.down &= !bit }
                (value >= 64 && !was).then_some(Input::Control(control))
            }
            _ => None,
        }
    }
}

/// The live command of an action, or None when it is not one.
pub fn command(action: &str) -> Option<Cmd> {
    let clear = |layer: pb::Layer| Cmd::Clear(layer as i32);
    Some(match action {
        "next" => Cmd::Next(pb::Empty {}),
        "previous" => Cmd::Previous(pb::Empty {}),
        "next-card" => Cmd::NextItem(pb::Empty {}),
        "previous-card" => Cmd::PreviousItem(pb::Empty {}),
        "clear-all" => clear(pb::Layer::All),
        "clear-text" => clear(pb::Layer::Slide),
        _ => match action.split_once('/')? {
            ("section", name) if !name.trim().is_empty() && name.chars().count() <= 80 && !name.chars().any(char::is_control) =>
                Cmd::GoSection(name.trim().to_owned()),
            ("slide", number) => Cmd::GoNumber(number.parse().ok().filter(|n| (1..=9999).contains(n))?),
            _ => return None,
        },
    })
}

/// A key of the settings that can be saved.
pub fn valid(key: &Key) -> bool {
    key.input.parse::<Input>().is_ok() && (key.action == "slides" || command(&key.action).is_some())
}

/// What a key does. Its own action comes before a row of slides that starts below it.
fn action(keys: &[Key], pressed: Input) -> Option<String> {
    let own = pressed.to_string();
    if let Some(key) = keys.iter().find(|k| k.input == own && k.action != "slides") { return Some(key.action.clone()); }
    let first = |key: &Key| match (key.input.parse(), pressed) {
        (Ok(Input::Note(a)), Input::Note(b)) | (Ok(Input::Program(a)), Input::Program(b))
            | (Ok(Input::Control(a)), Input::Control(b)) if a <= b && b - a < ROW => Some(b - a + 1),
        _ => None,
    };
    // The nearest row below: two rows can stand on one keyboard.
    keys.iter().filter(|k| k.action == "slides").filter_map(first).min().map(|n| format!("slide/{n}"))
}

/// The commands in one OSC packet. Buttons of OSC apps send 1 when pressed and 0 when released: 0 does nothing.
fn osc(packet: &[u8], out: &mut Vec<Cmd>, depth: u8) {
    if packet.starts_with(b"#bundle\0") {
        let mut rest = packet.get(16..).unwrap_or_default();
        while let (true, Some((size, after))) = (depth < 4 && out.len() < 16, rest.split_first_chunk::<4>()) {
            let size = u32::from_be_bytes(*size) as usize;
            let Some(element) = after.get(..size) else { return };
            osc(element, out, depth + 1);
            rest = &after[size..];
        }
        return;
    }
    // A text ends with a zero, and fills up to four bytes.
    fn text(bytes: &[u8]) -> Option<(&str, &[u8])> {
        let end = bytes.iter().position(|b| *b == 0)?;
        Some((std::str::from_utf8(&bytes[..end]).ok()?, bytes.get(end / 4 * 4 + 4..)?))
    }
    let Some((address, rest)) = text(packet) else { return };
    let Some(wanted) = address.strip_prefix("/mypresenter/") else { return };
    // Some senders omit the type list. A partial value is never a press.
    let (types, rest) = if rest.is_empty() { (",", rest) } else if let Some(pair) = text(rest) { pair } else { return };
    if !types.starts_with(',') { return; }
    let rounded = |n: f64| n.is_finite().then(|| (n.round() as i64).to_string());
    let value = match types.as_bytes().get(1) {
        Some(b'i') => rest.first_chunk().map(|n| i32::from_be_bytes(*n).to_string()),
        Some(b'h') => rest.first_chunk().map(|n| i64::from_be_bytes(*n).to_string()),
        Some(b'f') => rest.first_chunk().and_then(|n| rounded(f32::from_be_bytes(*n) as f64)),
        Some(b'd') => rest.first_chunk().and_then(|n| rounded(f64::from_be_bytes(*n))),
        Some(b's') => text(rest).map(|(s, _)| s.to_owned()),
        None | Some(b'T' | b'I') => return out.extend(command(wanted)),
        _ => return,
    };
    let Some(value) = value else { return };
    out.extend(match wanted {
        "slide" | "section" => command(&format!("{wanted}/{value}")),
        _ if value == "0" => None,
        _ => command(wanted),
    });
}

/// Gives a command to the core.
pub type Send = Arc<dyn Fn(Cmd) + std::marker::Send + Sync>;

#[derive(Default)]
struct State {
    set: Controllers,
    /// Ends the thread of the MIDI device and of the OSC port when it goes.
    midi: Option<Running>,
    osc: Option<Running>,
    osc_error: String,
    /// The last key and how many there were, for the page that learns keys.
    last: String,
    count: u32,
    /// The address of the last OSC message, and whether it is one of ours.
    message: (String, bool),
    /// While any window learns, keys and messages do nothing else.
    learning: Vec<(u64, Instant)>,
    /// The devices, and when they were looked for: a learning page asks several times a second.
    devices: Option<(Instant, Option<Vec<String>>)>,
}

impl State {
    fn learns(&self) -> bool { self.learning.iter().any(|(_, at)| at.elapsed() < LEARN) }
}

struct Running(Arc<AtomicBool>);
impl Drop for Running {
    fn drop(&mut self) { self.0.store(false, Ordering::Relaxed); }
}

static STATE: Mutex<Option<State>> = Mutex::new(None);
fn state() -> MutexGuard<'static, Option<State>> { STATE.lock().unwrap_or_else(|e| e.into_inner()) }

/// A frozen window eventually lets go. Allow a full five-second lookup and the next poll.
const LEARN: Duration = Duration::from_secs(7);

/// Takes the settings. Only what changed starts again.
pub fn set(next: &Controllers, send: &Send) {
    let mut guard = state();
    let state = guard.get_or_insert_default();
    let old = std::mem::replace(&mut state.set, next.clone());
    if (old.osc, old.osc_port) != (next.osc, next.osc_port) {
        state.osc = None;
        state.osc_error.clear();
        state.message = Default::default();
        if next.osc {
            match listen(next.osc_port, send.clone(), &mut state.osc_error) {
                Ok(running) => state.osc = Some(running),
                Err(e) => {
                    eprintln!("OSC port {}: {e}", next.osc_port);
                    state.osc_error = e.to_string();
                }
            }
        }
    }
    if old.midi != next.midi {
        state.last.clear();
        state.midi = (!next.midi.is_empty()).then(|| ports::open(next.midi.clone(), send.clone()));
    }
}

fn listen(port: u16, send: Send, error: &mut String) -> std::io::Result<Running> {
    fn bind(port: u16) -> std::io::Result<UdpSocket> {
        let socket = UdpSocket::bind(("0.0.0.0", port))?;
        socket.set_read_timeout(Some(Duration::from_millis(200)))?;
        Ok(socket)
    }
    // A free port must accept the very first key. A retiring listener may still be in recv_from.
    let mut socket = bind(port);
    if let Err(e) = &socket { *error = e.to_string(); }
    let on = Arc::new(AtomicBool::new(true));
    let running = Running(on.clone());
    std::thread::Builder::new().name("osc".into()).spawn(move || {
        crate::system::awaited_thread();
        // Only this worker waits for the old port. The caller is drawing Live frames.
        if socket.is_err() {
            for _ in 0..4 {
                if !matches!(&socket, Err(e) if e.kind() == std::io::ErrorKind::AddrInUse) { break; }
                std::thread::sleep(Duration::from_millis(60));
                if !on.load(Ordering::Relaxed) { return; }
                socket = bind(port);
            }
            let mut guard = state();
            let Some(state) = guard.as_mut() else { return };
            if !on.load(Ordering::Relaxed) { return; }
            state.osc_error = socket.as_ref().err().map(ToString::to_string).unwrap_or_default();
        }
        let socket = match socket {
            Ok(socket) => socket,
            Err(e) => { eprintln!("OSC port {port}: {e}"); return; }
        };
        let mut packet = [0; 4096];
        while on.load(Ordering::Relaxed) {
            // Windows reports an answer that nobody took as an error of the next read.
            let Ok((size, _)) = socket.recv_from(&mut packet) else { continue };
            let packet = &packet[..size];
            let mut commands = Vec::new();
            osc(packet, &mut commands, 0);
            if let Some(state) = state().as_mut() {
                // Settings can retire this port while recv_from is waiting.
                if !on.load(Ordering::Relaxed) { break; }
                let end = packet.iter().position(|b| *b == 0).unwrap_or(size);
                let address = String::from_utf8_lossy(&packet[..end]).chars().filter(|c| !c.is_control()).take(80).collect::<String>();
                let released = commands.is_empty() && address.strip_prefix("/mypresenter/").is_some_and(|a| command(a).is_some());
                if !released { state.message = (address, !commands.is_empty()); }
                if state.learns() { continue; }
            }
            commands.into_iter().for_each(|c| send(c));
        }
    })?;
    Ok(running)
}

/// A MIDI message of the chosen device.
fn received(message: &[u8], presses: &mut Presses, send: &Send, on: &AtomicBool) {
    let Some(input) = presses.press(message) else { return };
    let command = {
        let mut guard = state();
        let Some(state) = guard.as_mut() else { return };
        // A callback from the old device must never use the new device's keys.
        if !on.load(Ordering::Relaxed) { return; }
        state.last = input.to_string();
        state.count = state.count.wrapping_add(1);
        if state.learns() { return; }
        action(&state.set.keys, input).and_then(|a| command(&a))
    };
    if let Some(command) = command { send(command); }
}

/// This computer on the network. Nothing is sent: the system only says which address it would use.
fn address() -> Option<String> {
    let socket = UdpSocket::bind(("0.0.0.0", 0)).ok()?;
    socket.connect(("192.0.2.1", 9)).ok()?; // an address for documents, never a real computer
    socket.local_addr().ok().map(|a| a.ip()).filter(|ip| !ip.is_loopback() && !ip.is_unspecified()).map(|ip| ip.to_string())
}

/// Do this before enumerating the devices. A slow driver must never reopen a window that has closed.
pub fn learning(client: u64, learn: bool) {
    let mut guard = state();
    let windows = &mut guard.get_or_insert_default().learning;
    windows.retain(|(id, at)| *id != client && at.elapsed() < LEARN);
    if learn { windows.push((client, Instant::now())); }
}

/// The answer to FindControllers, off the frame thread.
pub fn find() -> pb::ControllerList {
    crate::system::awaited_thread();
    let known = state().as_ref().and_then(|s| s.devices.clone()).filter(|(at, _)| at.elapsed() < Duration::from_millis(1500));
    let (at, devices) = known.unwrap_or_else(|| (Instant::now(), ports::names()));
    let mut guard = state();
    let state = guard.get_or_insert_default();
    state.devices = Some((at, devices.clone()));
    let osc = state.set.osc;
    let mut list = pb::ControllerList {
        midi_available: devices.is_some(),
        devices: devices.unwrap_or_default(),
        last_input: state.last.clone(),
        count: state.count,
        osc_error: state.osc_error.clone(),
        last_message: state.message.0.clone(),
        message_known: state.message.1,
        address: String::new(),
        last_action: state.last.parse().ok().and_then(|input| action(&state.set.keys, input)).unwrap_or_default(),
    };
    drop(guard);
    if osc { list.address = address().unwrap_or_default(); }
    list
}

/// The MIDI devices of Windows and macOS.
#[cfg(any(windows, target_os = "macos"))]
mod ports {
    use super::*;
    use midir::{Ignore, MidiInput, MidiInputConnection};

    fn input() -> Option<MidiInput> {
        let mut input = MidiInput::new("myPresenter").map_err(|e| eprintln!("MIDI: {e}")).ok()?;
        input.ignore(Ignore::All); // the clock and system messages are not keys
        Some(input)
    }

    pub fn names() -> Option<Vec<String>> {
        let input = input()?;
        let mut names: Vec<String> = input.ports().iter().filter_map(|p| input.port_name(p).ok()).collect();
        names.sort();
        names.dedup();
        Some(names)
    }

    fn connect(device: &str, send: Send, on: Arc<AtomicBool>) -> Option<MidiInputConnection<()>> {
        let input = input()?;
        let port = input.ports().into_iter().find(|p| input.port_name(p).is_ok_and(|name| name == device))?;
        let mut presses = Presses::default();
        input.connect(&port, "keys", move |_, message, _| received(message, &mut presses, &send, &on), ())
            .map_err(|e| eprintln!("MIDI device {device}: {e}")).ok()
    }

    /// Holds the device open, and opens it again after it was unplugged.
    pub fn open(device: String, send: Send) -> Running {
        let on = Arc::new(AtomicBool::new(true));
        let running = Running(on.clone());
        let _ = std::thread::Builder::new().name("midi".into()).spawn(move || {
            crate::system::awaited_thread();
            let mut open = None;
            while on.load(Ordering::Relaxed) {
                let there = names().is_some_and(|names| names.contains(&device));
                if !there { open = None; } else if open.is_none() { open = connect(&device, send.clone(), on.clone()); }
                for _ in 0..10 {
                    if on.load(Ordering::Relaxed) { std::thread::sleep(Duration::from_millis(200)); }
                }
            }
        });
        running
    }
}

/// Only for tests: with MYPRESENTER_MIDI_TEST, MIDI messages that arrive on that UDP port come from a "Test pedal".
#[cfg(not(any(windows, target_os = "macos")))]
mod ports {
    use super::*;

    fn port() -> Option<u16> { std::env::var("MYPRESENTER_MIDI_TEST").ok()?.parse().ok() }

    pub fn names() -> Option<Vec<String>> { port().map(|_| vec!["Test pedal".into()]) }

    pub fn open(_: String, send: Send) -> Running {
        let on = Arc::new(AtomicBool::new(true));
        let running = Running(on.clone());
        let Some(socket) = port().and_then(|p| UdpSocket::bind(("127.0.0.1", p)).ok()) else { return running };
        let _ = socket.set_read_timeout(Some(Duration::from_millis(100)));
        std::thread::spawn(move || {
            crate::system::awaited_thread();
            let (mut presses, mut message) = (Presses::default(), [0; 16]);
            while on.load(Ordering::Relaxed) {
                if let Ok(size) = socket.recv(&mut message) { received(&message[..size], &mut presses, &send, &on); }
            }
        });
        running
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(input: &str, action: &str) -> Key { Key { input: input.into(), action: action.into() } }
    fn padded(s: &str) -> Vec<u8> {
        let mut out = s.as_bytes().to_vec();
        out.resize(s.len() / 4 * 4 + 4, 0);
        out
    }
    fn message(address: &str, types: &str, data: &[u8]) -> Vec<u8> { [padded(address), padded(types), data.to_vec()].concat() }
    fn read(packet: &[u8]) -> Vec<Cmd> { let mut out = Vec::new(); osc(packet, &mut out, 0); out }

    #[test]
    fn a_key_counts_once_when_it_goes_down() {
        let mut p = Presses::default();
        assert_eq!(p.press(&[0x90, 60, 100]), Some(Input::Note(60)));
        assert_eq!(p.press(&[0x90, 60, 0]), None, "this is how many keyboards release a key");
        assert_eq!(p.press(&[0x80, 60, 64]), None);
        assert_eq!(p.press(&[0xC3, 5]), Some(Input::Program(5)), "on any channel");
        let pedal: Vec<_> = [10, 70, 127, 90, 20, 127].iter().map(|v| p.press(&[0xB0, 64, *v])).collect();
        assert_eq!(pedal, [None, Some(Input::Control(64)), None, None, None, Some(Input::Control(64))]);
        for noise in [&[][..], &[0xF8], &[0x90], &[0xB0, 123, 127], &[0xE0, 0, 64], &[0x90, 200, 1]] { assert_eq!(p.press(noise), None); }
    }

    #[test]
    fn keys_do_what_the_settings_say_and_nothing_else() {
        let keys = [key("note:36", "slides"), key("note:40", "clear-text"), key("note:60", "slides"), key("cc:64", "next"), key("program:7", "section/C")];
        assert!(keys.iter().all(valid));
        let does = |input| action(&keys, input).unwrap_or_default();
        assert_eq!(does(Input::Note(36)), "slide/1");
        assert_eq!(does(Input::Note(39)), "slide/4");
        assert_eq!(does(Input::Note(40)), "clear-text", "a key with its own action");
        assert_eq!(does(Input::Note(61)), "slide/2", "the nearest row below");
        assert_eq!((does(Input::Note(91)), does(Input::Note(92))), ("slide/32".into(), String::new()), "a row ends");
        assert_eq!(does(Input::Note(35)), "");
        assert_eq!(does(Input::Control(64)), "next");
        assert_eq!(does(Input::Program(7)), "section/C");
        assert_eq!(does(Input::Program(8)), "", "a program change does nothing until it is set");
        for bad in [key("note:128", "next"), key("note", "next"), key("key:1", "next"), key("cc:1", ""), key("cc:1", "slide/0"),
            key("cc:1", "slide/x"), key("cc:1", "section/"), key("cc:1", "quit")] { assert!(!valid(&bad), "{bad:?}"); }
    }

    #[test]
    fn osc_messages_run_the_same_actions() {
        let next = vec![Cmd::Next(pb::Empty {})];
        assert_eq!(read(&message("/mypresenter/next", ",", &[])), next);
        assert_eq!(read(&padded("/mypresenter/next")), next, "without the list of types");
        assert_eq!(read(&message("/mypresenter/next", ",f", &1f32.to_be_bytes())), next);
        assert_eq!(read(&message("/mypresenter/next", ",f", &0f32.to_be_bytes())), [], "a button that is released");
        for (tag, one) in [(",d", 1f64.to_be_bytes()), (",h", 1i64.to_be_bytes())] {
            assert_eq!(read(&message("/mypresenter/next", tag, &one)), next);
            assert_eq!(read(&message("/mypresenter/next", tag, &[0; 8])), [], "release with {tag}");
        }
        assert_eq!(read(&message("/mypresenter/next", ",i", &[])), []);
        assert_eq!(read(&message("/mypresenter/next", ",f", &f32::NAN.to_be_bytes())), []);
        assert_eq!(read(&message("/mypresenter/section", ",F", &[])), []);
        assert_eq!(read(&message("/mypresenter/slide/3", ",", &[])), [Cmd::GoNumber(3)]);
        assert_eq!(read(&message("/mypresenter/slide/3", ",i", &0i32.to_be_bytes())), []);
        assert_eq!(read(&message("/mypresenter/slide", ",i", &12i32.to_be_bytes())), [Cmd::GoNumber(12)]);
        assert_eq!(read(&message("/mypresenter/section", ",s", &padded("Verse 2"))), [Cmd::GoSection("Verse 2".into())]);
        let element = |m: Vec<u8>| [(m.len() as u32).to_be_bytes().to_vec(), m].concat();
        let bundle = [b"#bundle\0".to_vec(), vec![0; 8], element(message("/mypresenter/clear-all", ",", &[])),
            element(message("/mypresenter/section/B", ",T", &[]))].concat();
        assert_eq!(read(&bundle), [command("clear-all").unwrap(), Cmd::GoSection("B".into())]);
        for bad in [&b""[..], b"/mypresenter/next", b"/other/next\0", b"#bundle\0", &[b"#bundle\0".as_slice(), &[0; 8], &[255; 4]].concat(),
            &message("/mypresenter/quit", ",", &[]), &message("/mypresenter/slide", ",i", &[0]), &[0xFF; 64]] { assert_eq!(read(bad), []); }
    }

    #[test]
    fn a_port_listens_only_while_it_is_set_and_a_learned_key_changes_nothing() {
        let (tx, rx) = std::sync::mpsc::channel();
        let send: Send = Arc::new(move |c| { let _ = tx.send(c); });
        // The sender first: the free port that comes after it cannot be its own.
        let client = UdpSocket::bind("127.0.0.1:0").unwrap();
        let port = UdpSocket::bind("127.0.0.1:0").unwrap().local_addr().unwrap().port();
        let press = || client.send_to(&message("/mypresenter/next", ",", &[]), ("127.0.0.1", port)).unwrap();
        set(&Controllers { osc: true, osc_port: port, ..Default::default() }, &send);
        press();
        assert_eq!(rx.recv_timeout(Duration::from_secs(5)), Ok(Cmd::Next(pb::Empty {})));
        learning(1, true);
        learning(2, true);
        learning(2, false);
        press();
        client.send_to(&message("/other", ",", &[]), ("127.0.0.1", port)).unwrap();
        assert!(rx.recv_timeout(Duration::from_millis(300)).is_err(), "the page is open");
        let seen = find();
        learning(1, false);
        assert_eq!((seen.last_message.as_str(), seen.message_known), ("/other", false));
        press();
        assert_eq!(rx.recv_timeout(Duration::from_secs(5)), Ok(Cmd::Next(pb::Empty {})));
        assert!(find().message_known);
        // A receiver may already be waiting on the socket when it is switched off.
        set(&Controllers::default(), &send);
        press();
        assert!(rx.recv_timeout(Duration::from_millis(300)).is_err(), "the port was just disabled");
        let taken = UdpSocket::bind("0.0.0.0:0").unwrap();
        let busy = taken.local_addr().unwrap().port();
        let active = Controllers { osc: true, osc_port: busy, ..Default::default() };
        set(&active, &send);
        assert!(!find().osc_error.is_empty(), "another program has this port");
        assert!(find().last_message.is_empty(), "a new port has not received the previous port's message");
        // The port only becomes available after set returns to the Live thread.
        drop(taken);
        let ready = || {
            let until = Instant::now() + Duration::from_secs(3);
            while !find().osc_error.is_empty() {
                assert!(Instant::now() < until, "the port was released");
                std::thread::sleep(Duration::from_millis(10));
            }
            client.send_to(&message("/mypresenter/next", ",", &[]), ("127.0.0.1", busy)).unwrap();
            assert_eq!(rx.recv_timeout(Duration::from_secs(5)), Ok(Cmd::Next(pb::Empty {})));
        };
        ready();
        set(&Controllers::default(), &send);
        set(&active, &send);
        ready();
        let taken = UdpSocket::bind("0.0.0.0:0").unwrap();
        set(&Controllers { osc: true, osc_port: taken.local_addr().unwrap().port(), ..Default::default() }, &send);
        set(&Controllers::default(), &send);
        assert!(rx.recv_timeout(Duration::from_millis(300)).is_err());
        assert!(find().osc_error.is_empty(), "a retired worker must not report an error for the old port");

        let (mut presses, pedal) = (Presses::default(), Controllers { keys: vec![key("note:60", "next")], ..Default::default() });
        set(&pedal, &send);
        let on = Arc::new(AtomicBool::new(true));
        let running = Running(on.clone());
        learning(1, true);
        let before = find().count;
        learning(2, false);
        received(&[0x90, 60, 100], &mut presses, &send, &on);
        assert!(rx.try_recv().is_err(), "the page learns");
        let learned = find();
        learning(1, false);
        assert_eq!((learned.last_input.as_str(), learned.count), ("note:60", before + 1));
        received(&[0x90, 60, 100], &mut presses, &send, &on);
        received(&[0x90, 61, 100], &mut presses, &send, &on);
        assert_eq!(rx.try_iter().collect::<Vec<_>>(), [Cmd::Next(pb::Empty {})], "the page is closed, and note 61 has no action");
        drop(running);
        received(&[0x90, 60, 100], &mut presses, &send, &on);
        assert!(rx.try_recv().is_err(), "the last callback of a disabled device has no action");
    }
}
