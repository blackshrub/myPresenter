---
title: "Output windows are plain Win32 on their own thread and find their monitor by device id, never by name alone"
author: Blackshrub
date: 2026-12-10
branch: output-windows
id: l-a9ff6fa3
scope: repo
status: active
src: agent
touches:
  - engine/src/import/propresenter.rs
  - core/src/bin/mypresenter.rs
---

## Decided
- Display outputs use Win32 directly (windows-sys), not winit or SDL3: WS_POPUP covering the
  monitor exactly (lets Windows use independent flip), WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW |
  WS_EX_TOPMOST, no pointer (WM_SETCURSOR), WM_CLOSE ignored. The windows live on their own
  thread with its message loop; the frame clock thread presents to them.
- A screen finds its monitor by the device interface path ProPresenter stores as render_id
  (\\?\DISPLAY#SECA11A#...#{e6f07b5f-...}), which is what EnumDisplayDevicesW returns with
  EDD_GET_DEVICE_INTERFACE_NAME. A name ("Generic PnP Monitor") is used only when exactly one
  non-primary monitor has it; the primary (operator) monitor is never picked by name. No match,
  no window.
- On WM_DISPLAYCHANGE each window re-covers its monitor, or hides when the monitor is gone, so a
  stage output never drops onto the operator's screen.
- Swapchain: Mailbox when offered, else Fifo; desired_maximum_frame_latency 1; Opaque. The output
  (linear premultiplied) is drawn through an sRGB view of the swapchain, scaled to the monitor.

## Tried and ruled out
- winit: its event loop wants to own the main thread and has no WS_EX_NOACTIVATE.
- Immediate present: tears on the projector.

## Watch out
- WM_DISPLAYCHANGE is sent, not posted, so GetMessage never returns for it: the window
  procedure posts WM_APP+1 to wake the loop.
- In wgpu 30 a frame is presented with queue.present(frame), not frame.present().
- pp_import takes the Documents\ProPresenter folder; given the data-copy root it writes an empty
  library over the old one.

In the code: display/src/lib.rs (find, open), renderer/src/present.rs, engine/src/import/propresenter.rs (screen output), core/src/bin/mypresenter.rs (--displays).
