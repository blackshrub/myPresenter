//! A single, hidden window owns the notification icon. No renderer, outputs or operator UI.
use super::*;
use std::ptr::null_mut;
use windows_sys::Win32::{
    Foundation::{HWND, LPARAM, LRESULT, POINT, WPARAM},
    System::LibraryLoader::GetModuleHandleW,
    UI::{Shell::*, WindowsAndMessaging::*},
};

const CLASS: &str = "myPresenterBackupWindow";
const CALLBACK: u32 = WM_APP + 7;
/// IDI_APP_ICON in ui/windows/runner/resource.h: windows.ps1 links Runner.rc into this program.
const APP_ICON: usize = 101;

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain([0]).collect()
}

pub fn stop_tray() {
    unsafe {
        let win = FindWindowW(wide(CLASS).as_ptr(), std::ptr::null());
        if !win.is_null() {
            let mut result = 0;
            SendMessageTimeoutW(win, WM_CLOSE, 0, 0, SMTO_ABORTIFHUNG, 2000, &mut result);
        }
    }
}

fn open() {
    if let Ok(exe) = std::env::current_exe() {
        let _ = std::process::Command::new(exe).spawn();
    }
}

fn menu(hwnd: HWND) {
    let base = crate::settings::data_dir();
    let (path, pause, labels) = menu_labels(&base);
    unsafe {
        let menu = CreatePopupMenu();
        if menu.is_null() {
            return;
        }
        for (i, text) in labels.iter().enumerate() {
            AppendMenuW(menu, MF_STRING, i + 1, wide(text).as_ptr());
        }
        let mut pos = POINT::default();
        GetCursorPos(&mut pos);
        SetForegroundWindow(hwnd);
        let item = TrackPopupMenu(
            menu,
            TPM_RETURNCMD | TPM_RIGHTBUTTON,
            pos.x,
            pos.y,
            0,
            hwnd,
            std::ptr::null(),
        );
        DestroyMenu(menu);
        PostMessageW(hwnd, WM_NULL, 0, 0);
        match item {
            1 => open(),
            2 => flag(&path, !pause),
            3 => {
                DestroyWindow(hwnd);
            }
            _ => {}
        }
    }
}

fn icon(hwnd: HWND, command: u32) {
    unsafe {
        let mut data = NOTIFYICONDATAW::default();
        data.cbSize = std::mem::size_of_val(&data) as u32;
        data.hWnd = hwnd;
        data.uID = 1;
        data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
        data.uCallbackMessage = CALLBACK;
        // The tray's own size (16 px at 100 %, 24 px at 150 %): the icon file holds each size.
        let (cx, cy) = (GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON));
        data.hIcon = LoadImageW(GetModuleHandleW(std::ptr::null()), APP_ICON as _, IMAGE_ICON, cx, cy, LR_SHARED);
        if data.hIcon.is_null() {
            data.hIcon = LoadIconW(null_mut(), IDI_APPLICATION);
        }
        let tip = wide("myPresenter Sync");
        data.szTip[..tip.len()].copy_from_slice(&tip);
        Shell_NotifyIconW(command, &data);
    }
}

unsafe extern "system" fn event(win: HWND, msg: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    match msg {
        CALLBACK => match l as u32 {
            WM_LBUTTONDBLCLK => open(),
            WM_RBUTTONUP | WM_CONTEXTMENU => menu(win),
            _ => {}
        },
        WM_DESTROY => unsafe {
            icon(win, NIM_DELETE);
            PostQuitMessage(0);
        },
        _ => return unsafe { DefWindowProcW(win, msg, w, l) },
    }
    0
}

pub fn run() {
    unsafe {
        // Without this, Windows reports 16 px at every scale and stretches the icon until it blurs.
        SetProcessDPIAware();
        let class = wide(CLASS);
        let module = GetModuleHandleW(std::ptr::null());
        let wc = WNDCLASSW {
            lpfnWndProc: Some(event),
            hInstance: module,
            lpszClassName: class.as_ptr(),
            ..Default::default()
        };
        if RegisterClassW(&wc) == 0 {
            return;
        }
        let hwnd = CreateWindowExW(
            0,
            class.as_ptr(),
            class.as_ptr(),
            0,
            0,
            0,
            0,
            0,
            null_mut(),
            null_mut(),
            module,
            std::ptr::null(),
        );
        if hwnd.is_null() {
            return;
        }
        icon(hwnd, NIM_ADD);
        let restart = RegisterWindowMessageW(wide("TaskbarCreated").as_ptr());
        let mut msg = MSG::default();
        while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
            if msg.message == restart {
                icon(hwnd, NIM_ADD);
            }
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
}
