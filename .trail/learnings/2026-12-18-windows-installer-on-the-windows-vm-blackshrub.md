---
title: Windows installer on the Windows VM
author: Blackshrub
date: 2026-12-18
branch: ops/windows-vm-build
id: l-aca0c743
scope: repo
status: active
src: agent
touches:
  - tools/package/vm-build.sh
---

The Windows installer builds on VM 102 (the Windows VM on the Proxmox host, also the office's Accurate ERP) with tools/package/vm-build.sh from the production server: ssh host winvm, user mpbuild (no admin), build tools on drive D. A 0.4.11 build of 5c46945d matched the published 0.4.11 in 72 of 79 files. The rest: NDI runtime 6.4 on the VM against 6.1 on the PC, our three exes (build paths, build number, release-only feed and key) and the Velopack stub's PE timestamp. Ruled out or learned on the way: git archive gives LF text files while a Git for Windows checkout gives CRLF, so vm-build.sh archives with core.autocrlf=true; BtbN 'latest' gave each machine a different FFmpeg, so Get-PresenterFFmpeg pins autobuild-2026-12-10-15-30; scp from the VM's Windows sshd cut every file at 200 KB, so output comes back through tar over ssh; PowerShell 5.1 turns redirected native stderr into a terminating error under ErrorActionPreference Stop (rustup-init), so call such tools via cmd /c; Proxmox guest-exec with 'powershell -Command -' and a multi-line block hung and took the guest agent with it until QEMU-GA was restarted in the VM, so pve-win writes a .ps1 with file-write and runs -File.
