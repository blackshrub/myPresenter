//! Memory in use by this process, for long-run (soak) reports.

/// Working set (resident memory) in MB.
pub fn resident_mb() -> Option<u64> {
    #[cfg(windows)]
    {
        use windows_sys::Win32::System::ProcessStatus::{
            K32GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS,
        };
        use windows_sys::Win32::System::Threading::GetCurrentProcess;
        // SAFETY: the counters struct is sized and owned here; GetCurrentProcess needs no closing.
        unsafe {
            let mut c: PROCESS_MEMORY_COUNTERS = std::mem::zeroed();
            c.cb = std::mem::size_of::<PROCESS_MEMORY_COUNTERS>() as u32;
            (K32GetProcessMemoryInfo(GetCurrentProcess(), &mut c, c.cb) != 0)
                .then(|| (c.WorkingSetSize / (1024 * 1024)) as u64)
        }
    }
    #[cfg(target_os = "macos")]
    {
        let mut task = std::mem::MaybeUninit::<libc::proc_taskinfo>::uninit();
        let size = std::mem::size_of::<libc::proc_taskinfo>() as i32;
        // SAFETY: only read the result when the complete structure was returned.
        unsafe {
            let n = libc::proc_pidinfo(libc::getpid(), libc::PROC_PIDTASKINFO, 0,
                task.as_mut_ptr().cast(), size);
            (n == size).then(|| task.assume_init().pti_resident_size / (1024 * 1024))
        }
    }
    #[cfg(target_os = "linux")]
    {
        let status = std::fs::read_to_string("/proc/self/status").ok()?;
        let kb: u64 = status
            .lines()
            .find(|l| l.starts_with("VmRSS:"))?
            .split_whitespace()
            .nth(1)?
            .parse()
            .ok()?;
        Some(kb / 1024)
    }
}

/// Private commit and handle count, sampled with the other long-run counters on Windows.
#[cfg(windows)]
pub fn private_mb_and_handles() -> Option<(u64, u32)> {
    use windows_sys::Win32::System::ProcessStatus::{
        K32GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS, PROCESS_MEMORY_COUNTERS_EX,
    };
    use windows_sys::Win32::System::Threading::{GetCurrentProcess, GetProcessHandleCount};
    // The counters' prefix matches PROCESS_MEMORY_COUNTERS. Windows reads cb to select the
    // extended layout. The process pseudohandle is valid for both calls.
    unsafe {
        let process = GetCurrentProcess();
        let mut counters: PROCESS_MEMORY_COUNTERS_EX = std::mem::zeroed();
        counters.cb = std::mem::size_of_val(&counters) as u32;
        let mut handles = 0;
        let measured = K32GetProcessMemoryInfo(
            process, std::ptr::from_mut(&mut counters).cast::<PROCESS_MEMORY_COUNTERS>(), counters.cb,
        ) != 0;
        (measured && GetProcessHandleCount(process, &mut handles) != 0)
            .then_some(((counters.PrivateUsage / (1024 * 1024)) as u64, handles))
    }
}
