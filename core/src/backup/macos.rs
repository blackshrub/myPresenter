//! A single user agent runs the same durable backup queue as Windows. AppKit
//! owns only the status item. Neither an operator window nor a GPU is needed.
use super::{Result, flag, fs, menu_labels, thread};
use objc2::{
    AnyThread, MainThreadMarker, MainThreadOnly, define_class, msg_send, rc::Retained,
    runtime::ProtocolObject, sel,
};
use objc2_app_kit::*;
use objc2_foundation::{NSObject, NSObjectProtocol, NSString, ns_string};
use std::{path::PathBuf, process::Command, time::Duration};

fn dir() -> PathBuf {
    crate::settings::data_dir().join("sync")
}

fn lock() -> std::io::Result<fs::File> {
    fs::create_dir_all(dir())?;
    fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(dir().join("agent.lock"))
}

/// The login agent and a manual launch may arrive at the same time.
pub fn run() -> Result<()> {
    let owner = lock()?;
    match owner.try_lock() {
        Ok(()) => {}
        Err(std::fs::TryLockError::WouldBlock) => return Ok(()),
        Err(std::fs::TryLockError::Error(e)) => return Err(e.into()),
    }
    flag(&dir().join("quit"), false);
    super::run(crate::settings::data_dir())
}

pub fn start() -> Result<()> {
    let file = lock()?;
    match file.try_lock() {
        Ok(()) => drop(file),
        Err(std::fs::TryLockError::WouldBlock) => return Ok(()),
        Err(std::fs::TryLockError::Error(e)) => return Err(e.into()),
    }
    Command::new(std::env::current_exe()?)
        .arg("--sync")
        .spawn()?;
    Ok(())
}

/// UpdateMac must not leave the previous build uploading in the background.
pub fn stop() -> Result<()> {
    let owner = lock()?;
    if owner.try_lock().is_ok() {
        return Ok(());
    }
    fs::write(dir().join("quit"), [])?;
    for _ in 0..100 {
        thread::sleep(Duration::from_millis(50));
        if owner.try_lock().is_ok() {
            return Ok(());
        }
    }
    Err("myPresenter Sync is still running".into())
}

pub(super) fn quit() -> ! {
    flag(&dir().join("heartbeat"), false);
    std::process::exit(0);
}

fn application() -> Option<PathBuf> {
    let executable = std::env::current_exe().ok()?;
    let app = executable.ancestors().nth(3)?;
    (app.extension()? == "app").then(|| app.to_owned())
}

define_class!(
    // SAFETY: NSObject requires no extra initialization. All handlers run on
    // AppKit's main thread and use only the current user's queue.
    #[unsafe(super = NSObject)]
    #[thread_kind = MainThreadOnly]
    struct SyncMenu;

    unsafe impl NSObjectProtocol for SyncMenu {}

    unsafe impl NSMenuDelegate for SyncMenu {
        #[unsafe(method(menuNeedsUpdate:))]
        fn refresh(&self, menu: &NSMenu) {
            let (_, _, labels) = menu_labels(&crate::settings::data_dir());
            for (n, text) in labels.into_iter().enumerate() {
                if let Some(item) = menu.itemAtIndex(n as isize) {
                    item.setTitle(&NSString::from_str(text));
                }
            }
        }
    }

    impl SyncMenu {
        #[unsafe(method(showOperator:))]
        fn show(&self, _: &NSMenuItem) {
            if let Some(app) = application() {
                let _ = Command::new("/usr/bin/open").arg(app).spawn();
            }
        }

        #[unsafe(method(toggleSync:))]
        fn toggle(&self, _: &NSMenuItem) {
            let (path, paused, _) = menu_labels(&crate::settings::data_dir());
            flag(&path, !paused);
        }

        #[unsafe(method(exitSync:))]
        fn exit(&self, _: &NSMenuItem) { quit() }
    }
);

pub(super) fn menu() {
    if std::env::var_os("MYPRESENTER_TEST_PROFILE").is_some() {
        loop {
            thread::park();
        }
    }
    let mtm = MainThreadMarker::new().expect("sync on main thread");
    let app = NSApplication::sharedApplication(mtm);
    app.setActivationPolicy(NSApplicationActivationPolicy::Accessory);
    // SAFETY: SyncMenu inherits NSObject's initializer and lives for the event loop.
    let delegate: Retained<SyncMenu> = unsafe { msg_send![SyncMenu::alloc(mtm), init] };
    let menu = NSMenu::new(mtm);
    menu.setDelegate(Some(ProtocolObject::from_ref(&*delegate)));
    for selector in [sel!(showOperator:), sel!(toggleSync:), sel!(exitSync:)] {
        // SAFETY: each target method takes the sending NSMenuItem and returns void.
        let item = unsafe {
            let item = NSMenuItem::initWithTitle_action_keyEquivalent(
                NSMenuItem::alloc(mtm),
                ns_string!(""),
                Some(selector),
                ns_string!(""),
            );
            item.setTarget(Some(&delegate));
            item
        };
        menu.addItem(&item);
    }
    let item = NSStatusBar::systemStatusBar().statusItemWithLength(NSVariableStatusItemLength);
    if let Some(button) = item.button(mtm) {
        let icon = application().and_then(|app| {
            let path = app.join("Contents/Resources/Sync.svg");
            NSImage::initWithContentsOfFile(NSImage::alloc(), &NSString::from_str(path.to_str()?))
        });
        if let Some(icon) = icon {
            icon.setTemplate(true);
            button.setImage(Some(&icon));
        } else {
            button.setTitle(ns_string!("myPresenter"));
        }
        button.setToolTip(Some(ns_string!("myPresenter Sync")));
    }
    item.setMenu(Some(&menu));
    app.run();
}
