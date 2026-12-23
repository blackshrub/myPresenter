//! Watches NDI for the real-core tests (ui/test/integration/hot_apply_test.dart):
//!   ndi_watch sources <seconds>        one line "sources: a | b" each time the list changes
//!   ndi_watch frames <needle> <seconds>  receives that source and ends with "frames: <n>, largest
//!                                      gap <ms> ms, largest timecode step <frames>". Counts
//!                                      missing timecodes at the sender's advertised rate and
//!                                      reports arrival gaps separately.
//! Needs the NDI runtime.

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let ndi = renderer::ndi::Ndi::load().unwrap_or_else(|e| {
        eprintln!("{e}");
        std::process::exit(2)
    });
    let seconds = |i: usize| args.get(i).and_then(|s| s.parse::<f64>().ok()).unwrap_or(10.0);
    match args.first().map(String::as_str) {
        Some("sources") => {
            let end = std::time::Instant::now() + std::time::Duration::from_secs_f64(seconds(1));
            let (mut finder, mut last) = (None, None);
            while std::time::Instant::now() < end {
                let mut now = ndi.sources(&mut finder, 250);
                now.sort();
                if last.as_ref() != Some(&now) {
                    println!("sources: {}", now.join(" | "));
                    last = Some(now);
                }
            }
        }
        Some("frames") => {
            let needle = args.get(1).cloned().unwrap_or_default();
            let (mut n, mut gap, mut at) = (0u64, 0f64, None::<std::time::Instant>);
            let (mut step, mut last, mut missing) = (0f64, None, 0u64);
            let mut discontinuities = 0u64;
            let r = ndi.receive(&needle, (seconds(2) * 1000.0) as u32, |f| {
                if let renderer::ndi::Received::Video { timecode, rate, .. } = f {
                    let now = std::time::Instant::now();
                    if let Some(a) = at {
                        gap = gap.max((now - a).as_secs_f64() * 1e3);
                    }
                    if let Some((previous, previous_rate)) = last
                        && rate == previous_rate
                    {
                        if let Some(frames) = timecode_step(previous, timecode, rate) {
                            step = step.max(frames);
                            missing += (frames.round() as u64).saturating_sub(1);
                        } else {
                            discontinuities += 1;
                        }
                    }
                    (n, at, last) = (n + 1, Some(now), Some((timecode, rate)));
                }
                true
            });
            if let Err(e) = r {
                eprintln!("{e}");
                std::process::exit(2);
            }
            if n == 0 {
                eprintln!("No video frame arrived before the timeout.");
                std::process::exit(2);
            }
            println!("frames: {n}, largest gap {gap:.1} ms, largest timecode step {step:.2}, missing timecodes {missing}, discontinuities {discontinuities}");
        }
        _ => {
            eprintln!("usage: ndi_watch sources <seconds> | frames <needle> <seconds>");
            std::process::exit(1)
        }
    }
}

fn timecode_step(previous: i64, current: i64, (n, d): (i32, i32)) -> Option<f64> {
    let ticks = current.checked_sub(previous)?;
    if ticks <= 0 || n <= 0 || d <= 0 {
        return None;
    }
    Some(ticks as f64 * f64::from(n) / (10_000_000.0 * f64::from(d)))
}

#[cfg(test)]
mod tests {
    use super::timecode_step;

    #[test]
    fn the_first_gap_uses_the_advertised_ntsc_rate() {
        let rate = (30_000, 1001);
        let gap = timecode_step(0, 667_333, rate).unwrap();
        assert!((gap - 2.0).abs() < 0.00001);
        assert!(timecode_step(12, 12, rate).is_none());
        assert!(timecode_step(12, 11, rate).is_none());
    }
}
