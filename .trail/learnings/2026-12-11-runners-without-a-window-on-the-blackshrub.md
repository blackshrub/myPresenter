---
title: Runners without a window on the presentation PC
author: Blackshrub
date: 2026-12-11
branch: runner-windowless
id: l-74d6215c
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/runner-windowless.yml"
  - tools/pc/windowless.ps1
  - tools/pc/runner-watchdog.ps1
  - tools/pc/start-runner.ps1
  - tools/pc/keepalive-proxy.ps1
  - tools/pc/runner-windows.ps1
---

## Decided
- Both runners on the presentation PC start from scheduled tasks in \myPresenter\ (runner, light runner,
  runner watchdog). They run only when the user is logged on (Interactive, Limited), so jobs keep the
  desktop session (session 3, WinSta0\Default) and the GPU. The action is conhost.exe --headless <program>.
  Each task has a logon trigger and a time trigger that repeats every minute for ever, with IgnoreNew: a
  running task is left alone, a stopped one starts again within a minute. The time trigger is what restarts
  a task registered in the middle of a session (a logon trigger only fires at the next logon). Priority 4
  (normal; the default 7 is below normal and the jobs would inherit it), no time limit (the default stops a
  task after 72 hours).
- The launcher was measured on the PC (build 26300) with a WinEvent hook on window create and show events,
  checked against a 1x1 offscreen window and a hidden console: conhost --headless creates no console window
  (only a hidden PseudoConsoleWindow); a wscript/VBS shim still creates a hidden console window.
- Stopping a runner on purpose is disabling its task: the watchdog stops a runner whose task is disabled
  once its job has ended. Stop-ScheduledTask alone ends conhost and leaves the program under it running.
  Read "disabled" from Settings.Enabled: State says Disabled only when no instance runs, so a disabled task
  whose runner still runs reports Running (the first disable test failed on that).
- The light runner is changed only from a gpu job and the gpu runner only from a light job, so one runner
  always stays reachable.

## Measured
- Killing Runner.Listener: the task started a new listener after 31 s (light) and 38 s (gpu); GitHub let it
  listen for jobs after 165 s and 106 s. The gap is GitHub, not the PC: a killed listener leaves its broker
  session open, and the new one gets "A session for this runner already exists" and retries every 30 s.
- Watchdog killed: its task started it again after 48 s and 24 s. Light task disabled: the watchdog stopped
  the runner on its next pass, it stayed stopped through a minute trigger, and 42 s after the task was
  enabled again it was listening for jobs.

## Watch out
- Processes started while a runner ran elevated (the proxy loop from 2026-12-10 23:53 and a watchdog from
  02:40) cannot be read or stopped by a job, which runs at medium integrity. They end at the next sign-in.
- AutoAdminLogon is not set and Windows Hello only sign-in is on: after a reboot nothing runs until someone
  signs in at the PC.
