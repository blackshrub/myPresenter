//! Shared between the core thread (writer) and the server thread (readers): the event sequence with
//! its replay ring, the latest library snapshot and the latest telemetry.

use crate::library::Library;
use crate::pb;
use crate::server::TelemetryFrame;
use std::collections::VecDeque;
use std::sync::{Arc, Mutex};
use tokio::sync::{broadcast, watch};

/// Events kept for clients that reconnect; older gaps get a snapshot instead.
pub const RING: usize = 1000;

pub(crate) struct Hub {
    pub session: String,
    state: Mutex<State>,
    events: broadcast::Sender<Arc<pb::Event>>,
    telemetry: watch::Sender<Option<Arc<TelemetryFrame>>>,
    /// Bumped when the whole library was replaced: every client gets a fresh snapshot.
    reloads: watch::Sender<u64>,
}

struct State {
    seq: u64,
    ring: VecDeque<Arc<pb::Event>>,
    library: Library,
}

/// How a client's event stream starts.
pub(crate) enum Start {
    /// The events after the client's resume point, then live ones.
    Replay(Vec<Arc<pb::Event>>),
    /// The client's resume point is gone (or it is new): the library as of `seq`, then live events.
    Snapshot(Library, u64),
}

/// Keep an idle client quiet. A muted video or timed slide still needs one update
/// per displayed second, even when there is no audio meter or timer running.
fn same_state(a: &pb::Telemetry, b: &mut pb::Telemetry) -> bool {
    if let Some(end) = b.advance_at {
        let remaining = |time: f64| (end - time).max(0.).ceil();
        if remaining(a.time) != remaining(b.time) { return false; }
    }
    if let (Some(start), Some(end)) = (b.video_start, b.video_end) {
        let elapsed = |time: f64| ((time.min(end) - start).floor(), time >= end);
        if elapsed(a.time) != elapsed(b.time) { return false; }
    }
    // Borrow the previous clock for the comparison instead of copying every string,
    // monitor and rundown mark twice per frame. Only b is private to this publisher.
    let now = (b.frame, b.time, b.wall_clock_ms);
    (b.frame, b.time, b.wall_clock_ms) = (a.frame, a.time, a.wall_clock_ms);
    let same = a == b;
    (b.frame, b.time, b.wall_clock_ms) = now;
    same
}

impl Hub {
    pub fn new(library: Library) -> Self {
        let nanos = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_nanos();
        Hub {
            session: format!("{:x}-{:x}", std::process::id(), nanos),
            state: Mutex::new(State { seq: 0, ring: VecDeque::with_capacity(RING), library }),
            // one more than the ring, so a client the ring could still serve is never told it lagged
            events: broadcast::channel(RING + 1).0,
            telemetry: watch::channel(None).0,
            reloads: watch::channel(0).0,
        }
    }

    /// The whole library replaced (an import, a restored backup, outputs set up again): clients
    /// connected now get it as a snapshot, and a client that reconnects can no longer replay events
    /// from before it.
    pub fn reload(&self, library: &Library) {
        let mut st = self.state.lock().unwrap();
        st.library = library.clone();
        // Occupy a sequence number with a snapshot-only change. A client
        // that missed it cannot resume from the last event before the reload.
        st.seq += 1;
        st.ring.clear();
        self.reloads.send_modify(|n| *n += 1);
    }

    fn emit_locked(&self, st: &mut State, kind: pb::event::Kind) -> u64 {
        st.seq += 1;
        let ev = Arc::new(pb::Event { seq: st.seq, kind: Some(kind) });
        if st.ring.len() == RING {
            st.ring.pop_front();
        }
        st.ring.push_back(ev.clone());
        let _ = self.events.send(ev); // no clients is fine
        st.seq
    }

    pub fn emit(&self, kind: pb::event::Kind) -> u64 {
        let mut st = self.state.lock().unwrap();
        self.emit_locked(&mut st, kind)
    }

    /// New library snapshot and, when it came from an edit, its event: both under one lock, so a
    /// client never sees a snapshot that disagrees with its seq.
    pub fn library(&self, library: &Library, changes: impl IntoIterator<Item = pb::event::Kind>) -> u64 {
        let mut st = self.state.lock().unwrap();
        st.library = library.clone();
        let mut seq = st.seq;
        for kind in changes {
            seq = self.emit_locked(&mut st, kind);
        }
        seq
    }

    pub fn snapshot(&self) -> (Library, u64) {
        let st = self.state.lock().unwrap();
        (st.library.clone(), st.seq)
    }

    /// Where a (re)connecting client starts. The receiver is created under the same lock that
    /// emitting takes, so nothing is missed or sent twice between the replay and live events.
    pub fn subscribe(&self, session: &str, after: Option<u64>) -> (u64, Start, broadcast::Receiver<Arc<pb::Event>>, watch::Receiver<u64>) {
        let st = self.state.lock().unwrap();
        let rx = self.events.subscribe();
        let first = st.ring.front().map_or(st.seq + 1, |e| e.seq);
        let start = match after {
            Some(after) if session == self.session && after <= st.seq && after + 1 >= first => {
                Start::Replay(st.ring.iter().filter(|e| e.seq > after).cloned().collect())
            }
            _ => Start::Snapshot(st.library.clone(), st.seq),
        };
        (st.seq, start, rx, self.reloads.subscribe())
    }

    /// Per frame from the core; clients are woken only when something besides the clock changed.
    pub fn telemetry(&self, mut t: pb::Telemetry) {
        self.telemetry.send_if_modified(|cur| {
            if cur.as_deref().is_some_and(|c| same_state(c, &mut t)) {
                return false;
            }
            *cur = Some(Arc::new(TelemetryFrame::new(t)));
            true
        });
    }

    pub fn watch_telemetry(&self) -> watch::Receiver<Option<Arc<TelemetryFrame>>> {
        self.telemetry.subscribe()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn silent_playback_ticks_at_displayed_seconds_then_stops() {
        let at = |time| pb::Telemetry {
            frame: (time * 30.) as u64, time, video_start: Some(10.3), video_end: Some(12.6),
            ..Default::default()
        };
        assert!(same_state(&at(10.3), &mut at(11.2)));
        let mut next = at(11.31);
        assert!(!same_state(&at(10.3), &mut next));
        assert_eq!(next, at(11.31));
        assert!(!same_state(&at(12.5), &mut at(12.61)));
        assert!(same_state(&at(12.61), &mut at(45.)));
        let countdown = |time| pb::Telemetry { time, advance_at: Some(50.3), ..Default::default() };
        assert!(!same_state(&countdown(49.29), &mut countdown(49.31)));
        assert!(same_state(&countdown(49.31), &mut countdown(50.)));
    }
}
