# First-run setup and Settings

Use the same Flutter screens on each supported platform. The booth core
reports the capabilities of the connected computer. Web control does not
grant permission to configure hardware or read local credentials.

## What follows the library

| Scope | Examples | Storage |
| --- | --- | --- |
| Operator | Language, slide click, shortcuts, text size, contrast and motion | Operator settings on this computer |
| Computer | Display mapping, audio device, local API, startup and update source | Local settings and platform services |
| Service | Looks, stage layouts, rundown, presentations, notes and timers | Library and its backups |

Windows uses `%LOCALAPPDATA%\myPresenter`. Mac uses
`~/Library/Application Support/myPresenter`. The [installation guide](../install/README.md)
explains backups, account access and recovery. Check the display and audio
mapping when moving a library. Do not use an unavailable Windows device as
the default device on another computer.

## First run

1. Select the language and library. Start empty or import from ProPresenter
   when available. To move an existing booth, select **Restore or move from
   another PC**. Only the internal test channel offers a church test library.
2. Assign outputs. The import path can use the imported output configuration.
   Check each destination in **Screens** before the service.
3. Select the audio device and channels. Confirm the sound level before you
   use a test tone.
4. Check access to the local API. Keep the default local address unless a
   program on the network needs access.
5. Review the result. Use **Readiness** to check the rundown and devices.

To repeat setup, use **Settings → General** after Live ends.

## Settings

Select the gear, or press **Ctrl+,** on Windows or **Command+,** on Mac.
Use the command palette to open the same pages directly.

| Page | Operator task |
| --- | --- |
| General | Select English or Bahasa Indonesia. Set the click action. Choose whether to open the operator app at sign-in. |
| Shortcuts | Change the Live and Edit toggle or group jump letters. Restore defaults. Review the protected keys that clear output. |
| Appearance | Use system text size, 115% or 130%. Increase contrast or reduce motion. These choices affect the operator UI. |
| Audio | Select the device and channels. Set delay, gain and NDI sound. Test the output while idle. |
| Outputs | Open **Screens** to set display and NDI destinations. |
| Studio | Configure OBS and vMix connections when available. |
| Booth access | Manage access to this booth. |
| Local API | Select the listen address and port. Manage the network token. |
| Import and backups | Import a library, recover it, or move it to another computer. Review local and cloud backups. |
| Updates | Check for a new version. Restart when the verified update is ready. |

Press **Control+Tab** on either desktop to switch between Live and Edit.
Turn this shortcut off in **Shortcuts** if needed. **F12** also switches
modes. **Command+Tab** remains the macOS application switcher.
Use **Ctrl** on Windows or **Command** on Mac with **1** for Live, **2** for
the rundown, **3** for lyrics, or **4** for Screens. The browser keeps
its own tab shortcuts. Switching workspaces keeps the current output.

Changes are saved in order. Audio and connection changes that affect a
service require a review while Live is active. Check the result before
you close Settings. On Mac, review login item approval in System Settings.
The background sync service has its own login item.

## The API token

Programs on this computer can use the local API. Network clients need
a token. To show or copy the masked token, enable network access and wait
for confirmation. Use **Settings → Local API** to replace the token after
the service. Reconnect programs that used the previous token.

## Audio device settings in daily use

If the output is missing, use **Audio settings** on the finding in
**Readiness** or in the audio panel of Live. Confirm the
device and channel selection. For a mono device the engine mixes the two
channels. Check the destination again when reconnecting a stereo device.

## What the core must provide for this

The `GetSetup` response provides displays, audio devices, import sources,
backup information, update state and capabilities. Windows uses WASAPI.
Mac uses Core Audio. Keep the accepted settings across page changes.
The shared save queue must recheck the service state before applying a
change. The core must refuse an update if the operator confirmed a
different version or Live position.

## Every setting applies while running

Nothing in Settings, Screens, the first run or the system health panel needs myPresenter to close and open again. The core applies each change between two frames, after the frame before it went out:

- **Outputs:** only the output that changed gets a new render target (size), NDI sender (name) or window (monitor); the others keep sending and draw nothing new. The NDI thread (core::ndi_out) retires the old sender and takes the new one; making a sender (about 30 ms) and destroying one (about 6 ms) run on short helper threads it starts, so neither the frame thread nor the other outputs' sends wait. On the server, renaming one of two NDI outputs took about 2 ms of the frame thread, skipped no frame, and the other output's timecodes went on without a gap.
- **Remote control address:** the new address is bound while the old one still listens; connected programs get their answers, then close with the new address (close code 4001), and the app connects there by itself. If the address cannot be bound, the old one stays and Settings says why.
- **NDI sound, backup folder and count, the automatic looks:** at once.
- **Frame rate:** the master clock, the sound and NDI run at the new rate from the next frame; frame numbers and clock time go on, and no frame is skipped. A video already playing keeps the timing it was opened with until it plays again. The system health's fix "set myPresenter to vMix's master frame rate" changes it the same way: on the server the clock ran at 30 fps about 0.3 s after the click, and the panel showed Fixed about 0.1 s later.
- **System health:** after any change the core sends its side (rate, outputs, looks) to the health thread, which checks again at once. Our fixes show Fixed without a restart. OBS's audio sample rate still applies only when OBS starts again (OBS's rule), and the panel says so.
- **Library (import from ProPresenter, restore a backup):** the store thread backs up the library first, then the new one replaces it. What is on air stays until the operator moves on; the app gets the new library at once.

Not live: the GPU the core renders with (chosen when the core starts; changing it means a new renderer for every output, and the core has no setting for it), and settings.json's `ndi.still_every_frame`, which no screen of the app changes and the core reads at start. The NDI runtime is loaded the first time an output sends NDI; installing NDI Tools while running works for outputs set up afterwards. Outside myPresenter, other programs keep their own rules: OBS takes a new audio sample rate when it starts again, and changing vMix's master frame rate makes vMix's own outputs flicker.

