//! The short path between an operator's browser and this booth (gateway/access.py, remote.rs).
//!
//! The gateway stands in one country, and the relay through it costs a browser in another one two long
//! trips for each press. So browser and booth also open a WebRTC data channel, straight over the church's
//! network or through both routers. The gateway carries the offer and the answer, and stays in charge of
//! who may connect.
//!
//! The relay keeps carrying every frame. The channel only brings copies, so nothing has to switch over and
//! nothing is lost when a router closes the path or never opens it. Both sides count the binary frames of
//! the relay. A copy starts with that number, and `InOrder` hands out each number once, in order, from
//! whichever path brought it first. A frame that the channel cannot take goes over the relay alone.

use std::collections::BTreeMap;
use std::net::UdpSocket;
use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::mpsc::{RecvTimeoutError, Sender, channel};
use std::sync::Arc;
use std::time::{Duration, Instant};

use str0m::change::SdpOffer;
use str0m::channel::ChannelId;
use str0m::net::{Protocol, Receive};
use str0m::{Candidate, Event, IceConnectionState, Input, Output, Rtc, RtcConfig};
use tokio::sync::mpsc;
use tokio_tungstenite::tungstenite::Bytes;

use crate::laptop::{Datagram, Turn, lan_sockets, listen, public_address};

/// The largest frame with a copy. Chrome and str0m both take a message of this size.
const MAX_COPY: usize = 60 * 1024;
/// Copies that wait for an earlier frame of the relay. More are dropped: the relay brings them too.
const MAX_HELD: usize = 256;
/// The path ends after this long without a packet. ICE sends its checks every few seconds.
const GONE: Duration = Duration::from_secs(10);
/// The wait for the first packet, as long as the browser waits: Chrome may ask its user about the local network.
const FIRST: Duration = Duration::from_secs(30);

/// Puts the frames of the relay and their copies back into one order, each once.
#[derive(Default)]
pub struct InOrder {
    /// Frames that came over the relay.
    relayed: u32,
    /// The next number to hand out.
    next: u32,
    held: BTreeMap<u32, Bytes>,
}

impl InOrder {
    pub fn relayed(&mut self, frame: Bytes) {
        let number = self.relayed;
        self.relayed += 1;
        if number >= self.next {
            self.held.insert(number, frame);
        }
    }

    pub fn copied(&mut self, number: u32, frame: Bytes) {
        if number >= self.next && self.held.len() < MAX_HELD {
            self.held.entry(number).or_insert(frame);
        }
    }

    pub fn pop(&mut self) -> Option<Bytes> {
        let frame = self.held.remove(&self.next)?;
        self.next += 1;
        Some(frame)
    }
}

enum Wake {
    Packet(Datagram),
    Copy(u32, Bytes),
}

/// One path to one browser. It ends when either half is dropped.
pub struct Direct(Sending, Receiving);

impl Direct {
    pub fn split(self) -> (Option<Sending>, Option<Receiving>) {
        (Some(self.0), Some(self.1))
    }
}

pub struct Sending {
    wake: Sender<Wake>,
    open: Arc<AtomicBool>,
    _end: End,
}

impl Sending {
    pub fn is_open(&self) -> bool {
        self.open.load(Relaxed)
    }

    /// Sends a copy of frame `number` of the relay, when the path is open and the frame fits.
    pub fn copy(&self, number: u32, frame: &Bytes) {
        if self.open.load(Relaxed) && frame.len() <= MAX_COPY {
            let _ = self.wake.send(Wake::Copy(number, frame.clone()));
        }
    }
}

pub struct Receiving {
    copies: mpsc::Receiver<(u32, Bytes)>,
    _end: End,
}

impl Receiving {
    /// The next copy from the browser; None when the path has ended.
    pub async fn next(&mut self) -> Option<(u32, Bytes)> {
        self.copies.recv().await
    }
}

struct End(Arc<AtomicBool>);

impl Drop for End {
    fn drop(&mut self) {
        self.0.store(true, Relaxed);
    }
}

/// Answers a browser's offer. `near`: browser and booth share a public address, so the addresses of this PC
/// inside its network go into the answer. Anybody else gets only the public one, and a browser far away does
/// not ask its user about the local network. It blocks for up to 0.6 s for each server of `turn`.
pub fn answer(sdp: &str, near: bool, turn: Option<&Turn>) -> Result<(String, Direct), &'static str> {
    let offer = SdpOffer::from_sdp_string(sdp).map_err(|_| "bad")?;
    let mut sockets = lan_sockets();
    let public = turn.into_iter().flat_map(Turn::servers).find_map(|server| public_address(server, &mut sockets));
    let mut rtc = RtcConfig::new().clear_codecs().build(Instant::now());
    let mut hosts = false;
    for socket in &sockets {
        if let Some(candidate) = socket.local_addr().ok().and_then(|a| Candidate::host(a, "udp").ok()) {
            hosts |= rtc.add_local_candidate(candidate).is_some();
        }
    }
    let mut reachable = hosts && near;
    if let Some((public, local)) = public {
        // A PC with a public address of its own: that host candidate is the public one.
        reachable = true;
        if public != local {
            Candidate::server_reflexive(public, local, "udp").ok().and_then(|c| rtc.add_local_candidate(c));
        }
    }
    if !hosts || !reachable {
        return Err("off");
    }
    let answer = rtc.sdp_api().accept_offer(offer).map_err(|_| "bad")?.to_sdp_string();
    let own = public.filter(|(public, local)| public == local).map(|(public, _)| format!(" {} {} typ host", public.ip(), public.port()));
    let answer = answer.split_inclusive("\r\n")
        .filter(|line| near || !line.contains(" typ host") || own.as_ref().is_some_and(|own| line.contains(own)))
        .collect();
    let (wake, wakes) = channel();
    let (to, copies) = mpsc::channel(MAX_HELD);
    let (open, stop) = (Arc::new(AtomicBool::new(false)), Arc::new(AtomicBool::new(false)));
    let sockets: Vec<Arc<UdpSocket>> = sockets.into_iter().map(Arc::new).collect();
    // Stop the listeners even if the worker cannot start.
    let end = End(stop.clone());
    listen(&sockets, &stop, &wake, Wake::Packet);
    let (opened, stopped) = (open.clone(), stop.clone());
    std::thread::Builder::new()
        .name("direct".into())
        .spawn(move || {
            crate::system::awaited_thread();
            carry(rtc, &sockets, &stopped, &opened, &wakes, &to);
            opened.store(false, Relaxed);
            stopped.store(true, Relaxed);
        })
        .map_err(|_| "off")?;
    Ok((answer, Direct(Sending { wake, open, _end: end }, Receiving { copies, _end: End(stop) })))
}

fn carry(mut rtc: Rtc, sockets: &[Arc<UdpSocket>], stop: &AtomicBool, open: &AtomicBool,
         wakes: &std::sync::mpsc::Receiver<Wake>, to: &mpsc::Sender<(u32, Bytes)>) {
    let mut channel: Option<ChannelId> = None;
    let mut heard = Instant::now();
    let mut joined = false;
    while !stop.load(Relaxed) && heard.elapsed() < if joined { GONE } else { FIRST } {
        let timeout = match rtc.poll_output() {
            Ok(Output::Timeout(t)) => t,
            Ok(Output::Transmit(t)) => {
                if let Some(socket) = sockets.iter().find(|s| s.local_addr().ok() == Some(t.source)) {
                    let _ = socket.send_to(&t.contents, t.destination);
                }
                continue;
            }
            Ok(Output::Event(event)) => {
                match event {
                    Event::IceConnectionStateChange(IceConnectionState::Connected | IceConnectionState::Completed) => joined = true,
                    Event::IceConnectionStateChange(IceConnectionState::Disconnected) if joined => return,
                    Event::ChannelOpen(id, _) if channel.is_none() => {
                        channel = Some(id);
                        open.store(true, Relaxed);
                    }
                    Event::ChannelClose(id) if channel == Some(id) => return,
                    Event::ChannelData(d) if channel == Some(d.id) && d.binary => {
                        if let Some((number, frame)) = d.data.split_first_chunk::<4>() {
                            // Full: the relay brings this frame.
                            let _ = to.try_send((u32::from_be_bytes(*number), Bytes::copy_from_slice(frame)));
                        }
                    }
                    _ => {}
                }
                continue;
            }
            Err(_) => return,
        };
        let now = Instant::now();
        // A quarter of a second at most, to notice that the relay has ended.
        let input = match timeout.checked_duration_since(now).filter(|d| !d.is_zero()) {
            None => Input::Timeout(now),
            Some(wait) => match wakes.recv_timeout(wait.min(Duration::from_millis(250))) {
                Ok(Wake::Copy(number, frame)) => {
                    if let Some(mut channel) = channel.and_then(|id| rtc.channel(id)) {
                        let mut message = Vec::with_capacity(4 + frame.len());
                        message.extend_from_slice(&number.to_be_bytes());
                        message.extend_from_slice(&frame);
                        // Refused while its buffer is full: the relay brings this frame.
                        if channel.write(true, &message).is_err() {
                            return;
                        }
                    }
                    continue;
                }
                Ok(Wake::Packet(d)) => {
                    heard = Instant::now();
                    let Ok(contents) = d.data.as_slice().try_into() else { continue }; // not STUN or DTLS
                    if rtc.handle_input(Input::Receive(heard, Receive { proto: Protocol::Udp, source: d.source, destination: d.destination, contents })).is_err() {
                        return;
                    }
                    continue;
                }
                Err(RecvTimeoutError::Timeout) => Input::Timeout(Instant::now()),
                Err(RecvTimeoutError::Disconnected) => return,
            },
        };
        if rtc.handle_input(input).is_err() {
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn frame(text: &str) -> Bytes { Bytes::copy_from_slice(text.as_bytes()) }

    fn drain(order: &mut InOrder) -> String {
        std::iter::from_fn(|| order.pop()).map(|b| String::from_utf8_lossy(&b).into_owned()).collect()
    }

    #[test]
    fn each_frame_counts_once_and_in_order_whichever_path_brings_it_first() {
        let mut order = InOrder::default();
        order.relayed(frame("a"));
        assert_eq!(drain(&mut order), "a");
        order.copied(1, frame("b"));
        order.copied(2, frame("c"));
        assert_eq!(drain(&mut order), "bc");
        order.relayed(frame("b"));
        order.relayed(frame("c"));
        assert_eq!(drain(&mut order), "", "the relay brings what the copy already did");
        // Frame 3 was too large for the channel: its successors wait for the relay.
        order.copied(4, frame("e"));
        assert_eq!(drain(&mut order), "");
        order.relayed(frame("d"));
        assert_eq!(drain(&mut order), "de");
        // The path died: the relay goes on alone.
        order.relayed(frame("e"));
        order.relayed(frame("f"));
        assert_eq!(drain(&mut order), "f");
    }

    #[test]
    fn copies_far_ahead_of_the_relay_do_not_pile_up() {
        let mut order = InOrder::default();
        for number in 1..=2 * MAX_HELD as u32 {
            order.copied(number, frame("x"));
        }
        assert_eq!(order.held.len(), MAX_HELD);
        order.relayed(frame("x"));
        assert_eq!(drain(&mut order).len(), MAX_HELD + 1);
        for _ in 0..2 * MAX_HELD { order.relayed(frame("y")); }
        assert_eq!(drain(&mut order).len(), MAX_HELD, "the relay brings the rest");
    }

    #[test]
    fn an_offer_that_is_none_is_refused() {
        assert_eq!(answer("v=0", true, None).err(), Some("bad"));
    }
}
