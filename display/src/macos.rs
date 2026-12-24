//! AppKit exclusively owns the windows on the core process's main thread. The render
//! thread has only a layer handle and the current pixel size. It never activates the app.
use super::{
    Monitor, Outputs, Shared, Window,
    routes::{Endpoint, Routes},
};
use block2::RcBlock;
use dispatch2::{DispatchQueue, DispatchTime};
use objc2::{
    MainThreadMarker, MainThreadOnly,
    rc::{Retained, autoreleasepool},
};
use objc2_app_kit::*;
use objc2_core_foundation::{CFData, CFRetained};
use objc2_core_graphics::*;
use objc2_foundation::{
    NSActivityOptions, NSDate, NSDefaultRunLoopMode, NSNotification, NSNotificationCenter,
    NSNumber, NSOperationQueue, NSPoint, NSProcessInfo, NSRect, NSSize, NSString, ns_string,
};
use objc2_quartz_core::{CAMetalLayer, CATransaction};
use std::{
    cell::RefCell,
    ptr::NonNull,
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, AtomicU32, Ordering},
    },
    time::Duration,
};

// The windows of the engine and those of the last pictures (hold) belong to two processes, so only the
// level orders them. A window that opens after a crash waits under the picture.
const UNDER: NSWindowLevel = NSMainMenuWindowLevel;
const PICTURE: NSWindowLevel = NSMainMenuWindowLevel + 1;
const OUTPUT: NSWindowLevel = NSMainMenuWindowLevel + 2;
const LABEL: NSWindowLevel = NSMainMenuWindowLevel + 3;

static RUNNING: AtomicBool = AtomicBool::new(false);
static OPERATOR: AtomicU32 = AtomicU32::new(0);

/// Keep the detached core out of App Nap while presenting, including after a UI crash.
/// Release both assertions as soon as the show is clear. Explicit sleep is still allowed.
pub struct Presentation(
    Retained<objc2::runtime::ProtocolObject<dyn objc2::runtime::NSObjectProtocol>>,
);

impl Presentation {
    pub fn begin() -> Self {
        Self(
            NSProcessInfo::processInfo().beginActivityWithOptions_reason(
                NSActivityOptions::UserInitiated | NSActivityOptions::IdleDisplaySleepDisabled,
                ns_string!("myPresenter Live"),
            ),
        )
    }
}

impl Drop for Presentation {
    fn drop(&mut self) {
        // SAFETY: the token is returned by beginActivity and ended exactly once.
        unsafe { NSProcessInfo::processInfo().endActivity(&self.0) }
    }
}

struct Destination {
    window: Retained<NSWindow>,
    layer: Retained<CAMetalLayer>,
    shared: Arc<Shared>,
    wanted: String,
}

#[derive(Default)]
struct Desktop {
    routes: Routes,
    outputs: Vec<Destination>,
    labels: Vec<Retained<NSWindow>>,
    /// Only in the process that shows the last pictures.
    covers: Vec<Cover>,
    asleep: bool,
}

struct Cover {
    window: Retained<NSWindow>,
    output: u64,
    screen: u32,
}

thread_local! {
    static DESKTOP: RefCell<Desktop> = RefCell::default();
}

fn main_thread() -> MainThreadMarker {
    MainThreadMarker::new().expect("AppKit on the main thread")
}

fn number(s: &NSScreen) -> Option<u32> {
    // NSScreen.CGDirectDisplayID is new. NSScreenNumber also works on older systems.
    s.deviceDescription()
        .objectForKey(ns_string!("NSScreenNumber"))?
        .downcast_ref::<NSNumber>()
        .map(|n| n.unsignedIntValue())
}

fn safe(id: u32) -> bool {
    // tests/last_picture_mac.rs on a Mac with one screen
    #[cfg(debug_assertions)]
    if std::env::var_os("MYPRESENTER_TEST_MAIN_SCREEN").is_some() { return id != 0; }
    id != 0
        && id != OPERATOR.load(Ordering::Acquire)
        && !CGDisplayIsMain(id)
        && !CGDisplayIsBuiltin(id)
        && !CGDisplayIsInMirrorSet(id)
        && CGDisplayIsActive(id)
        && !CGDisplayIsAsleep(id)
}

struct Screen {
    number: u32,
    rect: NSRect,
    scale: f64,
    monitor: Monitor,
}

impl Desktop {
    fn screens(&mut self) -> Vec<Screen> {
        let screens = NSScreen::screens(main_thread());
        let devices: Vec<_> = screens
            .iter()
            .filter_map(|s| {
                let id = number(&s)?;
                Some(Endpoint {
                    number: id,
                    vendor: CGDisplayVendorNumber(id),
                    model: CGDisplayModelNumber(id),
                    serial: CGDisplaySerialNumber(id),
                    protected: self.asleep || !safe(id),
                })
            })
            .collect();
        self.routes.update(&devices);
        let operator = OPERATOR.load(Ordering::Acquire);
        let operator = if devices.iter().any(|d| d.number == operator) {
            operator
        } else {
            CGMainDisplayID()
        };
        screens
            .iter()
            .filter_map(|s| {
                let n = number(&s)?;
                // Include the operator in Setup's numbering. It has no destination ID.
                let id = if n == operator {
                    String::new()
                } else {
                    self.routes.id(n)?.to_owned()
                };
                let rect = s.frame();
                let scale = s.backingScaleFactor();
                let pixels = s.convertRectToBacking(rect).size;
                let monitor = Monitor {
                    id,
                    name: s.localizedName().to_string(),
                    device: n.to_string(),
                    primary: n == operator,
                    rect: [
                        (rect.origin.x * scale).round() as i32,
                        (rect.origin.y * scale).round() as i32,
                        pixels.width.round() as i32,
                        pixels.height.round() as i32,
                    ],
                };
                Some(Screen {
                    number: n,
                    rect,
                    scale,
                    monitor,
                })
            })
            .collect()
    }

    fn clear_labels(&mut self) {
        for label in self.labels.drain(..) {
            label.close();
        }
    }

    fn refresh(&mut self) {
        let screens = self.screens();
        let asleep = self.asleep;
        // AppKit moves a window to another screen when its own one goes. That can be the operator's.
        self.covers.retain(|c| {
            let stays = !asleep && safe(c.screen)
                && screens.iter().any(|s| s.number == c.screen && s.rect == c.window.frame());
            if !stays { c.window.close(); }
            stays
        });
        for dst in &self.outputs {
            // Only our exact ID. Never fall back to a display name or a connector.
            let found = screens
                .iter()
                .find(|s| !s.monitor.primary && s.monitor.id == dst.wanted);
            let mut active = dst.shared.monitor.lock().expect("monitor");
            if let Some(s) = found {
                if active
                    .as_ref()
                    .is_some_and(|m| m.rect == s.monitor.rect && m.device == s.monitor.device)
                    && dst.window.frame() == s.rect
                    && dst.window.screen().and_then(|w| number(&w)) == Some(s.number)
                {
                    continue;
                }
                dst.window.orderOut(None);
                dst.layer.setContentsScale(s.scale);
                dst.window.setFrame_display(s.rect, true);
                *active = Some(s.monitor.clone());
            } else {
                dst.window.orderOut(None);
                *active = None;
            }
            dst.shared.changed.store(true, Ordering::Release);
        }
    }
}

/// The screens of the process that shows the last pictures.
pub(crate) struct Covers;

impl crate::hold::Screens for Covers {
    fn show(&mut self, header: crate::hold::Header, pixels: Vec<u8>) {
        DispatchQueue::main().exec_sync(|| {
            DESKTOP.with_borrow_mut(|d| {
                if d.cover(header, &pixels).is_none() { d.uncover(None, header.screen); }
            })
        });
    }

    fn hide(&mut self, output: Option<u64>, screen: u32) {
        DispatchQueue::main().exec_sync(|| DESKTOP.with_borrow_mut(|d| d.uncover(output, screen)));
    }

    fn shown(&mut self) -> Vec<u32> {
        let mut shown = vec![];
        DispatchQueue::main().exec_sync(|| {
            shown = DESKTOP.with_borrow(|d| d.covers.iter().map(|c| c.screen).collect());
        });
        shown
    }
}

impl Desktop {
    /// None: that screen is asleep, gone or the operator's.
    fn cover(&mut self, header: crate::hold::Header, pixels: &[u8]) -> Option<()> {
        if self.asleep || !safe(header.screen) { return None; }
        let screen = NSScreen::screens(main_thread()).iter().find(|s| number(s) == Some(header.screen))?;
        let (width, height) = (header.width as usize, header.height as usize);
        let data = CGDataProvider::with_cf_data(Some(&CFData::from_bytes(pixels)))?;
        // The engine's layer has no colour space, so its numbers reach the screen as they are.
        let space = screen.colorSpace()?.CGColorSpace()?;
        // SAFETY: width * height pixels of four bytes, as the header says. The provider owns the copy.
        let image = unsafe {
            CGImage::new(width, height, 8, 32, width * 4, Some(&space),
                CGBitmapInfo(CGImageAlphaInfo::NoneSkipLast.0), Some(&data), std::ptr::null(), false,
                CGColorRenderingIntent::RenderingIntentDefault)?
        };
        let rect = screen.frame();
        let at = self.covers.iter().position(|c| c.screen == header.screen).unwrap_or_else(|| {
            let window = window(rect);
            window.setLevel(PICTURE);
            window.contentView().expect("content view").setWantsLayer(true);
            self.covers.push(Cover { window, output: header.output, screen: header.screen });
            self.covers.len() - 1
        });
        let cover = &mut self.covers[at];
        cover.output = header.output;
        if cover.window.frame() != rect { cover.window.setFrame_display(rect, true); }
        let layer = cover.window.contentView()?.layer()?;
        CATransaction::begin();
        CATransaction::setDisableActions(true); // no fade
        // SAFETY: a CGImage is an object that a layer accepts as its contents.
        unsafe { layer.setContents(Some(&*(CFRetained::as_ptr(&image).as_ptr() as *const objc2::runtime::AnyObject))) };
        CATransaction::commit();
        cover.window.orderFrontRegardless();
        Some(())
    }

    fn uncover(&mut self, output: Option<u64>, screen: u32) {
        self.covers.retain(|c| {
            let stays = c.screen != screen || output.is_some_and(|o| o != c.output);
            if !stays { c.window.close(); }
            stays
        });
    }
}

fn window(rect: NSRect) -> Retained<NSWindow> {
    // SAFETY: on AppKit's thread. Retained owns the window even when it closes.
    let w = unsafe {
        let w = NSWindow::initWithContentRect_styleMask_backing_defer(
            NSWindow::alloc(main_thread()),
            rect,
            NSWindowStyleMask::Borderless,
            NSBackingStoreType::Buffered,
            false,
        );
        w.setReleasedWhenClosed(false);
        w
    };
    w.setHasShadow(false);
    w.setIgnoresMouseEvents(true);
    w.setHidesOnDeactivate(false);
    w.setBackgroundColor(Some(&NSColor::blackColor()));
    w.setLevel(OUTPUT);
    w.setCollectionBehavior(
        NSWindowCollectionBehavior::CanJoinAllSpaces
            | NSWindowCollectionBehavior::Stationary
            | NSWindowCollectionBehavior::IgnoresCycle
            | NSWindowCollectionBehavior::FullScreenAuxiliary,
    );
    w
}

pub fn monitors() -> Vec<Monitor> {
    let mut monitors = vec![];
    if RUNNING.load(Ordering::Acquire) {
        DispatchQueue::main().exec_sync(|| {
            monitors =
                DESKTOP.with_borrow_mut(|d| d.screens().into_iter().map(|s| s.monitor).collect());
        });
    }
    monitors
}

pub fn open(wanted: &[(String, u32, u32)]) -> Outputs {
    let mut windows = vec![];
    DispatchQueue::main().exec_sync(|| {
        DESKTOP.with_borrow_mut(|desktop| {
            for (id, width, height) in wanted {
                let rect = NSRect::new(
                    NSPoint::new(0., 0.),
                    NSSize::new(*width as f64, *height as f64),
                );
                let w = window(rect);
                if crate::COVERED.load(Ordering::Relaxed) { w.setLevel(UNDER); }
                let layer = CAMetalLayer::new();
                let view = w.contentView().expect("content view");
                view.setLayer(Some(&layer));
                view.setWantsLayer(true);
                let shared = Arc::new(Shared {
                    monitor: Mutex::new(None),
                    changed: AtomicBool::new(true),
                });
                windows.push(Some(Window {
                    layer: Retained::as_ptr(&layer) as usize,
                    shared: shared.clone(),
                }));
                desktop.outputs.push(Destination {
                    window: w,
                    layer,
                    shared,
                    wanted: id.clone(),
                });
            }
            desktop.refresh();
        })
    });
    Outputs {
        windows,
        thread: None,
    }
}

impl Window {
    /// Brings a window that opened under the last picture ([`crate::COVERED`]) to the front.
    pub fn raise(&self) {
        let shared = self.shared.clone();
        DispatchQueue::main().exec_async(move || {
            DESKTOP.with_borrow(|d| {
                if let Some(dst) = d.outputs.iter().find(|dst| Arc::ptr_eq(&dst.shared, &shared)) {
                    dst.window.setLevel(OUTPUT);
                }
            })
        });
    }

    /// Do not uncover a stale picture on return from sleep, or show a window AppKit relocated.
    pub fn reveal(&self) {
        let shared = self.shared.clone();
        DispatchQueue::main().exec_async(move || {
            DESKTOP.with_borrow(|d| {
                if let Some(dst) = d
                    .outputs
                    .iter()
                    .find(|dst| Arc::ptr_eq(&dst.shared, &shared))
                {
                    let active = shared.monitor.lock().expect("monitor");
                    if let Some(n) = dst.window.screen().and_then(|s| number(&s))
                        && safe(n)
                        && active.as_ref().is_some_and(|m| m.device == n.to_string())
                        && !shared.changed.load(Ordering::Acquire)
                    {
                        dst.window.orderFrontRegardless();
                    }
                }
            })
        });
    }
}

impl Drop for Window {
    fn drop(&mut self) {
        DispatchQueue::main().exec_sync(|| {
            DESKTOP.with_borrow_mut(|d| {
                if let Some(i) = d
                    .outputs
                    .iter()
                    .position(|dst| Arc::ptr_eq(&dst.shared, &self.shared))
                {
                    d.outputs.remove(i).window.close();
                }
            })
        });
    }
}

pub fn identify(secs: u32) {
    if !RUNNING.load(Ordering::Acquire) {
        return;
    }
    DispatchQueue::main().exec_async(move || {
        DESKTOP.with_borrow_mut(|d| {
            d.clear_labels();
            for (i, screen) in d.screens().iter().enumerate() {
                let r = screen.rect;
                let size = NSSize::new(160., 140.);
                let point = NSPoint::new(
                    r.origin.x + (r.size.width - size.width) / 2.,
                    r.origin.y + (r.size.height - size.height) / 2.,
                );
                let w = window(NSRect::new(point, size));
                w.setLevel(LABEL);
                let label = NSTextField::labelWithString(
                    &NSString::from_str(&(i + 1).to_string()),
                    main_thread(),
                );
                label.setTextColor(Some(&NSColor::whiteColor()));
                label.setFont(Some(&NSFont::boldSystemFontOfSize(84.)));
                label.sizeToFit();
                let l = label.frame().size;
                label.setFrameOrigin(NSPoint::new(
                    (size.width - l.width) / 2.,
                    (size.height - l.height) / 2.,
                ));
                w.contentView().expect("view").addSubview(&label);
                w.orderFrontRegardless();
                d.labels.push(w);
            }
            let when =
                DispatchTime::try_from(Duration::from_secs(secs.into())).expect("short timer");
            let _ = DispatchQueue::main()
                .after(when, || DESKTOP.with_borrow_mut(Desktop::clear_labels));
        })
    });
}

pub fn set_operator_screen(id: u32) {
    if OPERATOR.swap(id, Ordering::AcqRel) != id && RUNNING.load(Ordering::Acquire) {
        DispatchQueue::main().exec_async(|| DESKTOP.with_borrow_mut(Desktop::refresh));
    }
}

unsafe extern "C-unwind" fn reconfigured(
    id: u32,
    flags: CGDisplayChangeSummaryFlags,
    _: *mut std::ffi::c_void,
) {
    // Core Graphics callbacks can arrive off-thread. Do not call AppKit from the callback.
    if flags.contains(CGDisplayChangeSummaryFlags::BeginConfigurationFlag) {
        return;
    }
    DispatchQueue::main().exec_async(move || {
        DESKTOP.with_borrow_mut(|d| {
            if flags.intersects(
                CGDisplayChangeSummaryFlags::RemoveFlag | CGDisplayChangeSummaryFlags::DisabledFlag,
            ) {
                d.routes.remove(id);
            }
            d.clear_labels();
            d.refresh();
        })
    });
}

pub fn run(work: fn()) {
    let app = NSApplication::sharedApplication(main_thread());
    app.setActivationPolicy(NSApplicationActivationPolicy::Accessory);
    app.finishLaunching();
    let workspace = NSWorkspace::sharedWorkspace().notificationCenter();
    let center = NSNotificationCenter::defaultCenter();
    let mut observers = Vec::new();
    // SAFETY: process-lifetime static names. All callbacks are delivered on the main queue.
    unsafe {
        CGDisplayRegisterReconfigurationCallback(Some(reconfigured), std::ptr::null_mut());
        for (center, name, sleep) in [
            (
                &center,
                NSApplicationDidChangeScreenParametersNotification,
                None,
            ),
            (&center, NSWindowDidChangeScreenNotification, None),
            (&workspace, NSWorkspaceWillSleepNotification, Some(true)),
            (
                &workspace,
                NSWorkspaceScreensDidSleepNotification,
                Some(true),
            ),
            (&workspace, NSWorkspaceDidWakeNotification, Some(false)),
            (
                &workspace,
                NSWorkspaceScreensDidWakeNotification,
                Some(false),
            ),
        ] {
            let block = RcBlock::new(move |_: NonNull<NSNotification>| {
                DESKTOP.with(|d| {
                    // setFrame can synchronously deliver another screen change.
                    if let Ok(mut desktop) = d.try_borrow_mut() {
                        if let Some(sleep) = sleep {
                            desktop.asleep = sleep;
                        }
                        desktop.clear_labels();
                        desktop.refresh();
                    }
                })
            });
            let token = center.addObserverForName_object_queue_usingBlock(
                Some(name),
                None,
                Some(&NSOperationQueue::mainQueue()),
                &block,
            );
            observers.push((center, token));
        }
    }
    RUNNING.store(true, Ordering::Release);
    let worker = std::thread::Builder::new()
        .name("render".into())
        .stack_size(8 << 20)
        .spawn(work)
        .expect("render thread");
    while !worker.is_finished() {
        autoreleasepool(|_| {
            let until = NSDate::dateWithTimeIntervalSinceNow(0.1);
            if let Some(event) = app.nextEventMatchingMask_untilDate_inMode_dequeue(
                NSEventMask::Any,
                Some(&until),
                unsafe { NSDefaultRunLoopMode },
                true,
            ) {
                app.sendEvent(&event);
            }
            app.updateWindows();
        });
    }
    RUNNING.store(false, Ordering::Release);
    unsafe {
        CGDisplayRemoveReconfigurationCallback(Some(reconfigured), std::ptr::null_mut());
        for (center, token) in observers {
            center.removeObserver((*token).as_ref());
        }
    }
    worker.join().expect("render thread");
}
