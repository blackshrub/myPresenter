//! The process's GPU scheduling priority class (Windows), the one OBS raises so its frames keep their
//! deadline when other programs load the GPU.

/// Asks Windows for GPU priority class `class` ("high" or "realtime") for this process and says
/// what it got.
pub fn set_priority(class: &str) -> String {
    #[cfg(windows)]
    {
        use windows_sys::Wdk::Graphics::Direct3D::{
            D3DKMT_SCHEDULINGPRIORITYCLASS_HIGH, D3DKMT_SCHEDULINGPRIORITYCLASS_REALTIME,
            D3DKMTGetProcessSchedulingPriorityClass, D3DKMTSetProcessSchedulingPriorityClass,
        };
        use windows_sys::Win32::System::Threading::GetCurrentProcess;
        let wanted = match class {
            "realtime" => D3DKMT_SCHEDULINGPRIORITYCLASS_REALTIME,
            _ => D3DKMT_SCHEDULINGPRIORITYCLASS_HIGH,
        };
        // SAFETY: plain calls on our own process handle (a pseudo handle, never closed).
        let (status, now) = unsafe {
            let status = D3DKMTSetProcessSchedulingPriorityClass(GetCurrentProcess(), wanted);
            let mut now = -1;
            D3DKMTGetProcessSchedulingPriorityClass(GetCurrentProcess(), &mut now);
            (status, now)
        };
        let names = [
            "idle",
            "below normal",
            "normal",
            "above normal",
            "high",
            "realtime",
        ];
        let name = |c: i32| names.get(c as usize).copied().unwrap_or("?");
        format!(
            "GPU priority: asked {}, status {status:#x}, now {}",
            name(wanted),
            name(now)
        )
    }
    #[cfg(not(windows))]
    {
        format!("GPU priority {class}: Windows only")
    }
}
