//! Crash check shared by the tests and store_check, for any backend: a writer process saves in a
//! loop and is killed at a random moment; the store must then reopen holding exactly the state of
//! the last save the writer acknowledged, or of the one after it (committed, not yet acknowledged).
//! A process kill tests atomicity and recovery; power-loss safety rests on the backend's fsyncs.

use super::{Result, Store, Tree};
use crate::model::Library;
use std::io::{BufRead, BufReader, Write};
use std::process::{Child, ChildStdout};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::time::Duration;

const EXTRA: &str = "crash-extra";

/// Step `i` (from 1) is one store call: rename presentation 0, add the extra presentation, rename
/// playlist 0, delete the extra. Steps only rename copies, so they come out the same from any
/// state of the loop.
fn step(lib: &Library, i: u64, store: &mut dyn Store) -> Result<()> {
    match i % 4 {
        1 => {
            let mut p = lib.presentations[0].clone();
            p.name = format!("crashmark{i}");
            store.save_presentation(&p)
        }
        2 => {
            let mut p = lib.presentations[1].clone();
            p.id = EXTRA.into();
            p.name = format!("crashextra{i}");
            store.save_presentation(&p)
        }
        3 => {
            let mut n = lib.playlists[0].clone();
            n.name = format!("crashlist{i}");
            store.save_playlist(Tree::Library, &n)
        }
        _ => store.delete_presentation(EXTRA),
    }
}

fn last(k: u64, r: u64) -> Option<u64> {
    (1..=k).rev().take(4).find(|i| i % 4 == r)
}

/// The library after steps 1..=k, computed in memory.
pub fn expected(base: &Library, k: u64) -> Library {
    let mut lib = base.clone();
    if let Some(i) = last(k, 1) {
        lib.presentations[0].name = format!("crashmark{i}");
    }
    if matches!(k % 4, 2 | 3) {
        let mut p = base.presentations[1].clone();
        p.id = EXTRA.into();
        p.name = format!("crashextra{}", last(k, 2).unwrap());
        lib.presentations.push(p);
    }
    if let Some(i) = last(k, 3) {
        lib.playlists[0].name = format!("crashlist{i}");
    }
    lib
}

/// The writer process: runs steps from `from` until killed, printing "ack <i>" after each returns,
/// or "failed ..." if a step fails (a writer that dies on its own must not pass as killed).
pub fn write_forever(mut store: Box<dyn Store>, from: u64) -> Result<()> {
    let lib = store.load()?;
    let mut out = std::io::stdout().lock();
    writeln!(out, "ready")?;
    for i in from.. {
        if let Err(e) = step(&lib, i, store.as_mut()) {
            writeln!(out, "failed at step {i}: {e}")?;
            return Err(e);
        }
        writeln!(out, "ack {i}")?;
        out.flush()?;
    }
    Ok(())
}

pub struct Report {
    pub kills: u32,
    pub steps: u64,
    /// Kills that landed after a commit but before its acknowledgement: proof they hit mid-call.
    pub committed_unacked: u32,
}

/// Runs `kills` rounds. `base` is what the store held before step 1; `spawn(from)` starts a writer
/// with stdout piped; `open` reopens the store after the kill.
pub fn crash_loop(base: &Library, kills: u32, spawn: &dyn Fn(u64) -> std::io::Result<Child>, open: &dyn Fn() -> Result<Box<dyn Store>>) -> Result<Report> {
    let mut k = 0;
    let mut report = Report { kills, steps: 0, committed_unacked: 0 };
    let mut rng = 0x9E37_79B9_7F4A_7C15u64;
    for round in 0..kills {
        let mut child = spawn(k + 1)?;
        let mut lines = BufReader::new(child.stdout.take().ok_or("writer stdout not piped")?).lines();
        // The test harness prints its own lines first; wait for the writer's.
        loop {
            match lines.next().transpose()? {
                Some(line) if line == "ready" => break,
                Some(_) => {}
                None => return Err(format!("round {round}: writer exited before ready: {:?}", child.wait()?).into()),
            }
        }
        let acked = Arc::new(AtomicU64::new(k));
        let reader = std::thread::spawn({
            let acked = acked.clone();
            move || read_acks(lines, &acked)
        });
        rng ^= rng << 13;
        rng ^= rng >> 7;
        rng ^= rng << 17;
        std::thread::sleep(Duration::from_micros(rng % 40_000));
        child.kill()?;
        child.wait()?;
        if let Some(failed) = reader.join().map_err(|_| "ack reader panicked")? {
            return Err(format!("round {round}: writer {failed}").into());
        }
        let acked = acked.load(Ordering::SeqCst);

        let mut store = open()?;
        store.verify().map_err(|e| format!("round {round}: verify after kill: {e}"))?;
        let got = serde_json::to_vec(&store.load()?)?;
        let state = [acked, acked + 1]
            .into_iter()
            .find(|&s| serde_json::to_vec(&expected(base, s)).ok().as_deref() == Some(&got[..]))
            .ok_or_else(|| format!("round {round}: store matches neither acknowledged step {acked} nor the next"))?;
        if let Some(i) = last(state, 1) {
            let hits = store.search(&format!("crashmark{i}"), 5)?;
            if hits.first().map(|h| &h.id) != Some(&base.presentations[0].id) {
                return Err(format!("round {round}: search misses the saved title crashmark{i}: {hits:?}").into());
            }
        }
        report.committed_unacked += (state > acked) as u32;
        report.steps = state;
        k = state;
    }
    Ok(report)
}

fn read_acks(lines: std::io::Lines<BufReader<ChildStdout>>, acked: &AtomicU64) -> Option<String> {
    for line in lines.map_while(|l| l.ok()) {
        if let Some(i) = line.strip_prefix("ack ").and_then(|i| i.parse().ok()) {
            acked.store(i, Ordering::SeqCst);
        } else if line.starts_with("failed") {
            return Some(line);
        }
    }
    None
}
