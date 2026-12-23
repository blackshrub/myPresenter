//! Activity is separate from the verified attachment index and the render loop.
use api::pb;
use std::io::{self, Read};
use std::sync::{
    Arc,
    atomic::{AtomicU32, Ordering},
};

#[derive(Default)]
pub(super) struct Status {
    pub queue: Vec<pb::PlanTransfer>,
    download: Option<Meter>,
    upload: Option<Meter>,
}

struct Meter {
    file: pb::PlanTransfer,
    copied: Arc<AtomicU32>,
}

pub(super) struct Counter(Arc<AtomicU32>);

pub(super) struct Counting<'a, R>(pub R, pub &'a Counter);

impl<R: Read> Read for Counting<'_, R> {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        let n = self.0.read(buf)?;
        self.1.0.fetch_add(n as u32, Ordering::Relaxed);
        Ok(n)
    }
}

impl Drop for Counter {
    fn drop(&mut self) {
        self.0.store(u32::MAX, Ordering::Relaxed);
    }
}

impl Meter {
    fn current(&self) -> Option<pb::PlanTransfer> {
        let n = self.copied.load(Ordering::Relaxed);
        (n != u32::MAX).then(|| pb::PlanTransfer {
            active: true,
            transferred: n.min(self.file.bytes),
            ..self.file.clone()
        })
    }
}

impl Status {
    pub fn begin(&mut self, file: pb::PlanTransfer) -> Counter {
        let counter = Counter(Arc::default());
        let slot = if file.outgoing {
            &mut self.upload
        } else {
            &mut self.download
        };
        *slot = Some(Meter {
            file,
            copied: counter.0.clone(),
        });
        counter
    }

    pub fn active(&self) -> Vec<pb::PlanTransfer> {
        [&self.download, &self.upload]
            .into_iter()
            .flatten()
            .filter_map(Meter::current)
            .collect()
    }

    pub fn snapshot(&self, connected: bool, paused: bool) -> pb::PlanSync {
        let mut files = self.queue.clone();
        if connected && !paused {
            for active in self.active() {
                if active.outgoing {
                    // Keep internal original keys and digests inside the agent connection.
                    files.push(pb::PlanTransfer {
                        id: String::new(),
                        version: String::new(),
                        ..active
                    });
                } else if let Some(row) = files.iter_mut().find(|row| {
                    row.id == active.id && row.version == active.version && !row.received
                }) {
                    row.transferred = active.transferred;
                    row.active = true;
                    row.retrying = false;
                }
            }
        }
        pb::PlanSync {
            files,
            connected,
            paused,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn byte_counts_never_confirm_a_file_or_follow_a_replacement() {
        let file = pb::PlanTransfer {
            id: "a".into(),
            version: "v1".into(),
            bytes: 4,
            selected: true,
            ..Default::default()
        };
        let mut status = Status {
            queue: vec![file.clone()],
            ..Default::default()
        };
        let counter = status.begin(file.clone());
        let back = status.begin(pb::PlanTransfer {
            outgoing: true,
            ..file
        });
        let mut buf = [0; 2];
        let mut input = Counting(&b"abcd"[..], &counter);
        input.read_exact(&mut buf).unwrap();
        let shot = status.snapshot(true, false);
        assert_eq!(shot.files[0].transferred, 2);
        assert!(shot.files[1].id.is_empty() && shot.files[1].version.is_empty());
        assert!(!status.snapshot(true, true).files[0].active);
        input.read_exact(&mut buf).unwrap();
        assert!(!status.snapshot(true, false).files[0].received);
        status.queue[0].version = "v2".into();
        drop(back);
        let shot = status.snapshot(true, false);
        assert_eq!(shot.files.len(), 1);
        assert_eq!(shot.files[0].transferred, 0);
        drop(counter);
        assert!(status.active().is_empty());
    }
}
