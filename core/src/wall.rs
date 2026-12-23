//! Local wall-clock time in the PC's own short time format, so the stage clock reads like the
//! Windows clock ("07.05" under an Indonesian locale, "7:05 AM" under US English).

#[cfg(target_os = "linux")]
const WIB_MINUTES: i32 = 7 * 60;

/// Local hours, minutes, seconds.
pub fn now() -> (u32, u32, u32) {
    #[cfg(windows)]
    {
        // SAFETY: GetLocalTime fills the struct it is given.
        let t = unsafe {
            let mut t = std::mem::zeroed::<windows_sys::Win32::Foundation::SYSTEMTIME>();
            windows_sys::Win32::System::SystemInformation::GetLocalTime(&mut t);
            t
        };
        (t.wHour as u32, t.wMinute as u32, t.wSecond as u32)
    }
    #[cfg(target_os = "macos")]
    {
        let seconds = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH).unwrap_or_default().as_secs();
        local_time(seconds).map_or((0, 0, 0), |t| (t.tm_hour as u32, t.tm_min as u32, t.tm_sec as u32))
    }
    #[cfg(target_os = "linux")]
    {
        // Server checks use WIB, UTC+7.
        let s = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |d| d.as_secs())
            + WIB_MINUTES as u64 * 60;
        (
            (s / 3600 % 24) as u32,
            (s / 60 % 60) as u32,
            (s % 60) as u32,
        )
    }
}

/// Resolve each saved version at its own date. Today's offset (or comparing
/// two clocks without dates) cannot handle daylight saving or midnight.
#[cfg(target_os = "linux")]
pub fn offset_minutes_at(_unix_ms: u64) -> Option<i32> {
    Some(WIB_MINUTES)
}

#[cfg(target_os = "macos")]
fn local_time(seconds: u64) -> Option<libc::tm> {
    let seconds = libc::time_t::try_from(seconds).ok()?;
    let mut out = std::mem::MaybeUninit::uninit();
    // SAFETY: localtime_r fills this caller-owned struct on success.
    unsafe {
        (!libc::localtime_r(&seconds, out.as_mut_ptr()).is_null()).then(|| out.assume_init())
    }
}

#[cfg(target_os = "macos")]
pub fn offset_minutes_at(unix_ms: u64) -> Option<i32> {
    (local_time(unix_ms / 1000)?.tm_gmtoff / 60).try_into().ok()
}

#[cfg(windows)]
pub fn offset_minutes_at(unix_ms: u64) -> Option<i32> {
    use windows_sys::Win32::Foundation::{FILETIME, SYSTEMTIME};
    use windows_sys::Win32::System::Time::{
        FileTimeToSystemTime, SystemTimeToFileTime, SystemTimeToTzSpecificLocalTimeEx,
    };
    // FILETIME counts 100 ns ticks since 1601. Express the local calendar
    // fields in the same units so subtraction also handles a change of date.
    let ticks = unix_ms.checked_add(11_644_473_600_000)?.checked_mul(10_000)?;
    let file = FILETIME { dwLowDateTime: ticks as u32, dwHighDateTime: (ticks >> 32) as u32 };
    let (mut utc, mut local, mut shifted) = (SYSTEMTIME::default(), SYSTEMTIME::default(), FILETIME::default());
    // SAFETY: all buffers are initialized, separate and live for each call.
    // Null selects the booth PC's current time zone with its historical rules.
    let ok = unsafe {
        FileTimeToSystemTime(&file, &mut utc) != 0
            && SystemTimeToTzSpecificLocalTimeEx(std::ptr::null(), &utc, &mut local) != 0
            && SystemTimeToFileTime(&local, &mut shifted) != 0
    };
    if !ok {
        return None;
    }
    let local_ticks = u64::from(shifted.dwHighDateTime) << 32 | u64::from(shifted.dwLowDateTime);
    i32::try_from((i128::from(local_ticks) - i128::from(ticks)) / 600_000_000).ok()
}

/// The time as the user's short time format shows it.
pub fn short_time(h: u32, m: u32, s: u32) -> String {
    let (pattern, am, pm) = locale();
    format(&pattern, h, m, s, &am, &pm)
}

#[cfg(windows)]
fn locale() -> (String, String, String) {
    use windows_sys::Win32::Globalization::{
        GetLocaleInfoEx, LOCALE_S1159, LOCALE_S2359, LOCALE_SSHORTTIME,
    };
    let get = |kind: u32, default: &str| {
        let mut buf = [0u16; 80];
        // SAFETY: a null locale name means the user default; buf holds 80 UTF-16 units.
        let n =
            unsafe { GetLocaleInfoEx(std::ptr::null(), kind, buf.as_mut_ptr(), buf.len() as i32) };
        if n > 1 {
            String::from_utf16_lossy(&buf[..n as usize - 1])
        } else {
            default.to_owned()
        }
    };
    (
        get(LOCALE_SSHORTTIME, "HH:mm"),
        get(LOCALE_S1159, "AM"),
        get(LOCALE_S2359, "PM"),
    )
}

#[cfg(not(windows))]
fn locale() -> (String, String, String) {
    ("HH:mm".into(), "AM".into(), "PM".into())
}

/// Windows time pattern: H/HH 24-hour, h/hh 12-hour, m/mm, s/ss, t/tt AM-PM, 'quoted' literals.
fn format(pattern: &str, h: u32, m: u32, s: u32, am: &str, pm: &str) -> String {
    let mut out = String::new();
    let chars: Vec<char> = pattern.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if c == '\'' {
            let end = chars[i + 1..]
                .iter()
                .position(|&x| x == '\'')
                .map_or(chars.len(), |p| i + 1 + p);
            out.extend(&chars[i + 1..end]);
            i = end + 1;
            continue;
        }
        let run = chars[i..].iter().take_while(|&&x| x == c).count();
        let two = run >= 2;
        let num = |v: u32| {
            if two {
                format!("{v:02}")
            } else {
                v.to_string()
            }
        };
        match c {
            'H' => out.push_str(&num(h)),
            'h' => out.push_str(&num(if h % 12 == 0 { 12 } else { h % 12 })),
            'm' => out.push_str(&num(m)),
            's' => out.push_str(&num(s)),
            't' => {
                let d = if h < 12 { am } else { pm };
                out.push_str(if two {
                    d
                } else {
                    &d[..d.chars().next().map_or(0, char::len_utf8)]
                });
            }
            _ => out.extend(std::iter::repeat_n(c, run)),
        }
        i += run;
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn preset_offset_tracks_the_stage_clock() {
        let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap();
        let offset = super::offset_minutes_at(now.as_millis() as u64).unwrap();
        let seconds = (now.as_secs() as i64 + i64::from(offset) * 60).rem_euclid(86400);
        let (h, m, s) = super::now();
        let drift = (i64::from(3600 * h + 60 * m + s) - seconds).rem_euclid(86400);
        assert!(drift <= 1 || drift == 86399, "stage and history clocks differ by {drift} seconds");
    }

    #[cfg(windows)]
    #[test]
    fn invalid_filetime_cannot_wrap_to_another_date() {
        assert_eq!(super::offset_minutes_at(u64::MAX), None);
    }

    // The clock the preacher reads must match the PC's own format.
    #[test]
    fn windows_time_patterns() {
        let f = |p: &str, h: u32, m: u32| super::format(p, h, m, 9, "AM", "PM");
        assert_eq!(f("HH:mm", 7, 5), "07:05");
        assert_eq!(f("H.mm", 7, 5), "7.05"); // Indonesian
        assert_eq!(f("h:mm tt", 13, 5), "1:05 PM");
        assert_eq!(f("h:mm tt", 0, 30), "12:30 AM");
        assert_eq!(f("HH 'h' mm", 19, 0), "19 h 00");
    }
}
