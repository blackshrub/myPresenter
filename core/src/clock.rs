//! Master frame clock for every output. Frame n is due exactly n * den / num seconds after start
//! (integer nanoseconds, so 30000/1001 never drifts). Waiting sleeps on a high-resolution waitable
//! timer on Windows (plain sleeps snap to the 15.6 ms system tick there) until shortly before the
//! deadline, then spins the last fraction of a millisecond.

use std::time::{Duration, Instant};

/// How early the sleep ends before the deadline; the rest is a short spin.
const SPIN: Duration = Duration::from_micros(750);

pub struct FrameClock {
    num: u64,
    den: u64,
    start: Instant,
    /// The rate in force from frame `base` on, which was due `base_at` after the start (a rate
    /// changed while running keeps the frame numbers and the clock time going).
    base: u64,
    base_at: Duration,
    next: u64,
    /// Frames skipped because the loop fell more than a frame behind.
    pub skipped: u64,
    /// When each skip happened (clock seconds of the frame resumed at) and how many frames it lost.
    pub skips: std::collections::VecDeque<(f64, u64)>,
    timer: Timer,
}

impl FrameClock {
    /// `num / den` frames per second, e.g. 30000 / 1001.
    pub fn new(num: u64, den: u64) -> Self {
        Self {
            num,
            den,
            start: Instant::now(),
            base: 0,
            base_at: Duration::ZERO,
            next: 0,
            skipped: 0,
            skips: std::collections::VecDeque::new(),
            timer: Timer::new(),
        }
    }

    pub fn fps(&self) -> f64 {
        self.num as f64 / self.den as f64
    }

    /// When frame 0 was due: audio devices time their samples from the same instant.
    pub fn start(&self) -> Instant {
        self.start
    }

    /// When frame `n` is due, relative to the start (`n` from the last rate change on).
    pub fn due(&self, n: u64) -> Duration {
        let k = n.saturating_sub(self.base) as u128;
        self.base_at
            + Duration::from_nanos((k * self.den as u128 * 1_000_000_000 / self.num as u128) as u64)
    }

    /// The frame due at or before `elapsed`.
    fn frame_at(&self, elapsed: Duration) -> u64 {
        let since = elapsed.saturating_sub(self.base_at).as_nanos();
        // due() rounds down to a nanosecond. A fractional deadline before
        // the next nanosecond therefore belongs to this instant too.
        let last = (since + 1) * self.num as u128 - 1;
        self.base + (last / (self.den as u128 * 1_000_000_000)) as u64
    }

    /// Runs at `num / den` from the next frame on: frame numbers and clock time go on, only the
    /// spacing changes. Call between frames.
    pub fn retime(&mut self, num: u64, den: u64) {
        self.base_at = self.due(self.next);
        self.base = self.next;
        (self.num, self.den) = (num, den);
    }

    /// Waits for the next frame and returns its number and time in seconds. A loop that fell more
    /// than a frame behind jumps to the current frame instead of rushing to catch up.
    pub fn tick(&mut self) -> (u64, f64) {
        let mut n = self.next;
        let elapsed = self.start.elapsed();
        if elapsed > self.due(n + 1) {
            let current = self.frame_at(elapsed);
            self.skipped += current - n;
            if self.skips.len() == 256 {
                self.skips.pop_front();
            }
            self.skips.push_back((self.due(current).as_secs_f64(), current - n));
            n = current;
        }
        let deadline = self.start + self.due(n);
        loop {
            let now = Instant::now();
            if now >= deadline {
                break;
            }
            let left = deadline - now;
            if left > SPIN * 2 {
                self.timer.sleep(left - SPIN);
            } else {
                std::hint::spin_loop();
            }
        }
        self.next = n + 1;
        (n, self.due(n).as_secs_f64())
    }

    /// The frame the next tick waits for.
    pub fn next_frame(&self) -> u64 {
        self.next
    }

    /// Time until the next frame is due: what is left for background work this frame.
    pub fn time_left(&self) -> Duration {
        (self.start + self.due(self.next)).saturating_duration_since(Instant::now())
    }

    /// How late the current frame started compared with its deadline.
    pub fn lateness(&self, n: u64) -> Duration {
        self.start.elapsed().saturating_sub(self.due(n))
    }
}

#[cfg(windows)]
struct Timer(windows_sys::Win32::Foundation::HANDLE);

#[cfg(windows)]
impl Timer {
    fn new() -> Self {
        use windows_sys::Win32::System::Threading::{
            CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, CreateWaitableTimerExW, TIMER_ALL_ACCESS,
        };
        // SAFETY: plain Win32 call; a null handle falls back to thread::sleep in sleep().
        Self(unsafe {
            CreateWaitableTimerExW(
                std::ptr::null(),
                std::ptr::null(),
                CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,
                TIMER_ALL_ACCESS,
            )
        })
    }

    fn sleep(&self, d: Duration) {
        use windows_sys::Win32::System::Threading::{
            INFINITE, SetWaitableTimer, WaitForSingleObject,
        };
        if self.0.is_null() {
            return std::thread::sleep(d);
        }
        let due = -((d.as_nanos() / 100) as i64); // negative: relative, in 100 ns units
        // SAFETY: the handle is a waitable timer we own.
        unsafe {
            SetWaitableTimer(self.0, &due, 0, None, std::ptr::null(), 0);
            WaitForSingleObject(self.0, INFINITE);
        }
    }
}

#[cfg(windows)]
impl Drop for Timer {
    fn drop(&mut self) {
        if !self.0.is_null() {
            // SAFETY: we own the handle.
            unsafe { windows_sys::Win32::Foundation::CloseHandle(self.0) };
        }
    }
}

#[cfg(not(windows))]
struct Timer;

#[cfg(not(windows))]
impl Timer {
    fn new() -> Self {
        Timer
    }

    fn sleep(&self, d: Duration) {
        std::thread::sleep(d); // high-resolution on Linux
    }
}

#[cfg(test)]
mod tests {
    // The clock schedules every frame sent to vMix: a drift would drop or repeat frames there.
    #[test]
    fn ntsc_schedule_is_exact() {
        let c = super::FrameClock::new(30000, 1001);
        assert_eq!(c.due(30000).as_secs(), 1001); // 30000 frames take exactly 1001 s
        assert_eq!(c.due(30000).subsec_nanos(), 0);
        assert_eq!(c.due(1).as_nanos(), 33_366_666); // 33.3667 ms, rounded down
    }

    #[test]
    fn each_deadline_belongs_to_the_new_frame_even_after_a_rate_change() {
        let mut clock = super::FrameClock::new(30, 1);
        for rate in crate::rate::FrameRate::ALL {
            let (num, den) = rate.ratio();
            clock.retime(num, den);
            for frame in clock.base + 1..=clock.base + 120 {
                let deadline = clock.due(frame);
                assert_eq!(clock.frame_at(deadline), frame, "{rate}");
                assert_eq!(clock.frame_at(deadline - std::time::Duration::from_nanos(1)), frame - 1, "{rate}");
            }
            clock.next += 121;
        }
    }

    // vMix's rate changed while the show runs: frames keep their numbers and the clock its time,
    // and from the change on the frames are spaced at the new rate.
    #[test]
    fn a_new_rate_goes_on_from_the_next_frame() {
        let mut c = super::FrameClock::new(30000, 1001);
        c.next = 300; // as if 300 frames had been ticked
        let at = c.due(300);
        c.retime(60, 1);
        assert_eq!((c.due(300), c.due(299)), (at, at)); // nothing before the change moves back
        assert_eq!(c.due(360) - at, std::time::Duration::from_secs(1));
        assert_eq!(c.frame_at(at + std::time::Duration::from_millis(500)), 330);
        c.next = 360;
        c.retime(30000, 1001);
        assert_eq!(
            c.due(30360) - c.due(360),
            std::time::Duration::from_secs(1001)
        );
    }
}
