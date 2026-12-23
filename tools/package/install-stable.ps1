# Run on a clean PC or upgrade the explicitly approved booth installation.
# The old installation is left alone until both recovery copies are verified.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\pc-test.ps1"
. "$PSScriptRoot\windows.ps1"
$ticket = $env:HANDOFF | ConvertFrom-Json
$version = $env:VERSION
$old = $env:INSTALL_OVER
$stable = $old -cmatch '^\d+\.\d+\.\d+$'
# The Windows VM (tools/package/vm-build.sh --install) or the booth's runner on a dispatch from main
$vm = $env:RUNNER_NAME -eq 'winvm'
if (!$vm -and ($env:RUNNER_NAME -ne 'presentasi-pc-light' -or $env:GITHUB_REF -cne 'refs/heads/main' -or
    $env:GITHUB_EVENT_NAME -ne 'workflow_dispatch') -or $ticket.stage -cnotmatch '^\d+-\d+$' -or
    $ticket.commit -cne $env:GITHUB_SHA -or $version -cnotmatch '^\d+\.\d+\.\d+$' -or
    $ticket.version -cne $version -or $ticket.release -cnotmatch '^[0-9a-f]{64}$' -or
    $ticket.signature -cnotmatch '^[a-zA-Z0-9+/]{86}==$' -or
    ($stable -and ($ticket.previous.version -cne $old -or [version]$version -le [version]$old -or
      $ticket.previous.api -cnotmatch '^\d+\.\d+$' -or $ticket.previous.package -cnotmatch '^[a-f0-9]{64}$' -or
      $ticket.previous.installer -cnotmatch '^[a-f0-9]{64}$')) -or
    (!$stable -and $old -and ($old -cnotmatch '^\d+\.\d+\.\d+-beta\.\d+$' -or
      [version]$version -lt [version]($old -replace '-.*','')))) { throw 'Invalid stable handoff' }

$stage = "D:\mypresenter\releases\booth\$($ticket.stage)"
$feed = "$stage\windows"
$bootstrap = "$stage\bootstrap.exe"
$installer = "$feed\myPresenter_app.exe"
$package = "$feed\myPresenter.App-$version-stable-full.nupkg"
$root = "$env:LOCALAPPDATA\myPresenter.App"
$store = "$env:LOCALAPPDATA\myPresenter"
$archive = "$env:LOCALAPPDATA\myPresenter-release-backups"
$releaseDir = 'D:\mypresenter\releases\beta'
$vault = "$archive\$old-to-$version-$env:GITHUB_RUN_ID"
$port = 4796
$profileDir = "$env:RUNNER_TEMP\install-$env:GITHUB_RUN_ID-$env:GITHUB_RUN_ATTEMPT"
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$launcher = "$root\current\mypresenter-start.exe"
$login = (Get-ItemProperty $runKey).myPresenter
$syncLogin = (Get-ItemProperty $runKey).'myPresenter Sync'
$env:PC_IN_USE = '1'
$env:MYPRESENTER_NO_WINDOW = '1'
$env:WGPU_BACKEND = 'dx12'
Remove-Item Env:MYPRESENTER_PDFIUM -ErrorAction SilentlyContinue
# The public release normally connects automatically. Keep the test profile local.
$env:MP_ACCESS_GATEWAY = 'http://127.0.0.1:1'

function Assert-Hash($path, $hash) {
  if ($hash -notmatch '^[a-f0-9]{64}$' -or (Get-FileHash -LiteralPath $path).Hash -ne $hash) {
    throw "Release file changed: $(Split-Path $path -Leaf)"
  }
}
function Require-Idle {
  CheckServiceHours
  if ($env:LOCALAPPDATA -ne [Environment]::GetFolderPath('LocalApplicationData') -or
      (!$vm -and !(Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq (Get-Process -Id $PID).SessionId))) {
    throw 'Not the operator desktop session'
  }
  $busy = @(Get-Process mypresenter,mypresenter-start,mypresenter_ui,obs64,obs32,vMix,vMix64 -ErrorAction SilentlyContinue |
      ForEach-Object { "$($_.ProcessName) $($_.Id) $($_.Path)" }) +
    @(Get-NetTCPConnection -LocalPort 4710,$port -State Listen -ErrorAction SilentlyContinue | ForEach-Object { "port $($_.LocalPort) pid $($_.OwningProcess)" })
  if ($busy) { throw "Operator, broadcaster or test port in use: $($busy -join '; ')" }
}
function Check-OperatorIdle {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class PresenterIdle {
  [StructLayout(LayoutKind.Sequential)] struct Input { public uint size, last; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref Input data);
  public static bool Ready() {
    var data = new Input {size = 8};
    return GetLastInputInfo(ref data) && unchecked((uint)Environment.TickCount - data.last) >= 120000;
  }
}
'@
  if (!$vm -and ![PresenterIdle]::Ready()) { throw 'The desktop is in use. Retry when the operator is away.' }
}
function Get-UserDesktop {
  # Use the interactive Explorer instance. Creating a new automation object
  # to launch Sync makes the CI worker its parent and cleanup stops it.
  $windows = (New-Object -ComObject Shell.Application).Windows()
  $location = [object]0
  $unused = [object]$null
  $hwnd = 0
  $desktop = $windows.FindWindowSW([ref]$location,[ref]$unused,8,[ref]$hwnd,1)
  if (!$desktop -or !$desktop.Document.Application) { throw 'Desktop shell unavailable' }
  return $desktop.Document.Application
}
function Stop-Tray {
  # Send the same Close as the app, only to this user's installed tray.
  $proc = @(Get-CimInstance Win32_Process -Filter "Name='mypresenter-start.exe'")
  if (!$proc) { return }
  if ($proc.Count -ne 1 -or $proc[0].ExecutablePath -ne $launcher -or $proc[0].CommandLine -notmatch '\s--sync\s*$' -or
      $proc[0].SessionId -ne (Get-Process -Id $PID).SessionId) { throw 'The operator is using myPresenter' }
  foreach ($file in 'live','command.json','resume.json','install','review') {
    if (Test-Path "$store\sync\$file") { throw 'Live, command or transfer pending' }
  }
  WaitFor {
    $p = Get-Content "$store\sync\progress.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $p.state -in 'paused','synced','broadcast','complete','unconfigured','error','missing','cancelled'
  } 60 'background transfers to finish' | Out-Null
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class PresenterTray {
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr w, uint msg, IntPtr a, IntPtr b);
}
'@
  # CreateWindowExW uses this value for both the class and title. Windows
  # PowerShell passes $null as an empty string for a string parameter.
  $trayName = 'myPresenterBackupWindow'
  $w = [PresenterTray]::FindWindow($trayName,$trayName)
  if ($w -eq [IntPtr]::Zero) { throw 'Installed sync window not found' }
  $owner = [uint32]0
  $null = [PresenterTray]::GetWindowThreadProcessId($w,[ref]$owner)
  if (!$owner -or $owner -ne $proc[0].ProcessId) { throw 'Different sync window owner' }
  if (![PresenterTray]::PostMessage($w,16,[IntPtr]::Zero,[IntPtr]::Zero)) {
    throw 'Could not close the installed tray'
  }
  WaitFor { !(Get-Process -Id $owner -ErrorAction SilentlyContinue) } 25 'sync exit' | Out-Null
}
function Install-Quiet($exe, $expected) {
  if (Test-Path "$root\current") { throw 'An installation exists' }
  $process = Start-Process -FilePath $exe -ArgumentList '--silent' -Wait -PassThru
  if ($process.ExitCode -or (Installed) -ne $expected) { throw "Unexpected installation for $expected" }
  "Installed $expected"
}
function Verify-Content($nupkg) {
  $zip = [IO.Compression.ZipFile]::OpenRead($nupkg)
  try {
    $count = 0
    foreach ($file in $zip.Entries) {
      if (!$file.Name -or !$file.FullName.StartsWith('lib/app/')) { continue }
      $rel = [Uri]::UnescapeDataString($file.FullName.Substring(8))
      if ($rel -in 'myPresenter_ExecutionStub.exe','Squirrel.exe') { continue }
      if ($rel.Contains('..') -or [IO.Path]::IsPathRooted($rel)) { throw 'Unexpected package entry' }
      $stream = $file.Open()
      try { $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash } finally { $stream.Dispose() }
      Assert-Hash "$root\current\$rel" $hash
      $count++
    }
    if ($count -lt 5) { throw 'Incomplete package' }
    "$count installed files match the package"
  } finally { $zip.Dispose() }
}

function Verify-Engine([string]$dir, [string]$expected, [switch]$Upgrade) {
  Start-Installed $dir $feed -NoOutputs
  WaitFor { Setup } 90 'test engine' | Out-Null
  try {
    $info = Setup
    Isolated $info
    $expectedApi = if ($Upgrade -and $stable) { $ticket.previous.api } else { $api }
    if ($info.update.version -ne $expected -or $info.testLibraryAvailable -or $script:apiVersion -ne $expectedApi) {
      throw 'Unexpected installed engine, API or private library'
    }
    $log = "$dir\myPresenter\logs\core.log"
    WaitFor { Select-String -Path $log -Quiet 'spelling: house rules loaded' -ErrorAction SilentlyContinue } 30 'spelling data' | Out-Null
    if (Select-String -Quiet 'NDI off' $log) { throw 'Missing NDI runtime' }
    if ($Upgrade) {
      $settings = (Ask '"getSetup":{}').setup.settings
      $settings | Add-Member startAtSignIn $true -Force
      $response = Ask ('"setSettings":{"settings":' + ($settings | ConvertTo-Json -Depth 20 -Compress) + '}')
      if ($response.error -or (Get-ItemProperty $runKey).myPresenter -ne ('"' + $launcher + '"')) {
        throw 'Start at sign-in failed'
      }
      $response = Ask '"checkForUpdates":{}'
      if ($response.error) { throw 'Check for updates failed' }
      WaitFor {
        $u = (Setup).update
        if ($u.error -and !$u.checking) { throw 'Signed update rejected' }
        $u.ready -eq $version
      } 180 'verified update' | Out-Null
      Isolated (Setup)
      $response = Ask '"applyUpdate":{}'
      if ($response.error) { throw 'Apply failed' }
      WaitFor { (Setup).update.version -eq $version } 180 'restart' | Out-Null
      Isolated (Setup)
      if ($script:apiVersion -ne $api -or (Installed) -ne $version) { throw 'Wrong restart version or API' }
      "Verified Ed25519 update $expected to $version"
    }
    if (!(Test-Path "$dir\myPresenter\library.db")) { throw 'Test library not created' }
    Assert-PresenterLinks
    Verify-Content $package
    "Verified engine $version, API $api, screen off, sound off"
  } finally { if (Ours) { Stop-Isolated } }
}

CheckServiceHours
Add-Type -AssemblyName System.IO.Compression.FileSystem
if ((Get-PSDrive C).Free -lt 4GB -or (Get-PSDrive D).Free -lt 5GB -or (Test-Path $profileDir)) {
  throw 'Not enough space or test directory is in use'
}
if (Get-Process mypresenter,mypresenter_ui,obs64,obs32,vMix,vMix64 -ErrorAction SilentlyContinue) { throw 'PC in use' }
Assert-Hash $bootstrap $ticket.bootstrap
Assert-Hash $installer $ticket.installer
Assert-Hash $package $ticket.package
Assert-Hash "$feed\releases.stable.json" $ticket.index
Assert-Hash "$feed\release-check.json" $ticket.manifest
$proof = Get-Content "$feed\release-check.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if ($proof.distributable -ne $false -or $proof.pending_signatures -ne $true -or
    $proof.version -cne $version -or $proof.commit -cne $env:GITHUB_SHA -or $proof.channel -cne 'stable') {
  throw 'Not the staged build'
}
$api = "$($proof.protocol.major).$($proof.protocol.minor)"
$env:CHANNEL = 'stable'
Assert-PresenterUpdate $feed 'myPresenter.App' stable -PendingSignature
if ($proof.windows_authenticode) {
  $env:WINDOWS_SIGN_THUMBPRINT = $env:EXPECTED_CERT
  Assert-PresenterSignature $installer
  Assert-PresenterSignature $bootstrap
}
# The test exercises the app's own signature verification on an isolated copy.
New-Item -ItemType Directory -Path "$profileDir\feed" | Out-Null
Copy-Item -LiteralPath $package,"$feed\releases.stable.json" -Destination "$profileDir\feed"
$feed = Join-Path $profileDir feed
$package = Join-Path $feed "myPresenter.App-$version-stable-full.nupkg"
[IO.File]::WriteAllBytes("$package.sig", [Convert]::FromBase64String($ticket.signature))
Assert-PresenterUpdate $feed 'myPresenter.App' stable

$wasSync = $false
$removed = $false
$passed = $false
if ($old) {
  Check-OperatorIdle
  if ((Installed) -ne $old -or !(Test-Path "$store\settings.json") -or !(Test-Path "$root\Update.exe")) {
    throw 'Installed version changed'
  }
  foreach ($path in $archive,$root,$store) {
    if ((Test-Path $path) -and ((Get-Item -Force $path).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw 'Unexpected link'
    }
  }
  if ($login -and $login -ne ('"' + $launcher + '"') -or
      $syncLogin -and $syncLogin -ne ('"' + $launcher + '" --sync')) { throw 'Unexpected startup command' }
  if ($stable) {
    # Two attempts can have the same version. Match the actual public bytes.
    $previous = $null
    foreach ($file in (Get-ChildItem -Path "D:\mypresenter\releases\booth\*\windows\myPresenter.App-$old-stable-full.nupkg" -File)) {
      if ((Get-FileHash -LiteralPath $file.FullName).Hash -ne $ticket.previous.package) { continue }
      $candidate = Join-Path $file.DirectoryName 'myPresenter_app.exe'
      if ((Test-Path -LiteralPath $candidate) -and
          (Get-FileHash -LiteralPath $candidate).Hash -eq $ticket.previous.installer) {
        $previous = $candidate
        $oldPackage = $file.FullName
        break
      }
    }
    if (!$previous) { throw 'No matching signed stable release and recovery installer on this PC' }
    Assert-PresenterLinks
  } else {
    CheckPackage $old
    $previous = FindInstalledSetup $old
    $oldPackage = "$releaseDir\myPresenter.App-$old-beta-full.nupkg"
  }
  Verify-Content $oldPackage
  New-Item -ItemType Directory -Path $vault | Out-Null
  Copy-Item -LiteralPath $previous -Destination "$vault\recovery.exe"
  $recoveryHash = (Get-FileHash $previous).Hash
  if ($stable -and $recoveryHash -ne $ticket.previous.installer) { throw 'Recovery installer changed' }
  Assert-Hash "$vault\recovery.exe" $recoveryHash
  $shell = New-Object -ComObject WScript.Shell
  $links = @{}
  foreach ($path in Get-PresenterLinks) {
    if (Test-Path $path) {
      if ($shell.CreateShortcut($path).TargetPath -ne $launcher) { throw 'Foreign shortcut' }
      $links[$path] = "$vault\shortcut-$($links.Count).lnk"
      Copy-Item -LiteralPath $path -Destination $links[$path]
    }
  }
  $wasSync = [bool](Get-Process mypresenter-start -ErrorAction SilentlyContinue)
  if ($wasSync) { $desktop = Get-UserDesktop }
  @{ version=$old; app=$login; sync=$syncLogin; running=$wasSync; installer=$recoveryHash; links=$links } |
    ConvertTo-Json | Set-Content -Encoding UTF8 "$vault\rollback.json"
} elseif ((Test-Path $root) -or $login -or $syncLogin -or (Get-PresenterLinks | Where-Object { Test-Path $_ })) {
  throw 'A clean profile is required without install_over'
}

try {
  if ($old) { Stop-Tray }
  Require-Idle
  $original = @(Snap $store)
  if ($old) {
    $snapshot = @(Snapshot $store)
    Copy-Item -LiteralPath $store -Destination "$vault\myPresenter" -Recurse -Force
    SameAs $snapshot "$vault\myPresenter"
    SameAs $snapshot $store
    Assert-Hash "$vault\recovery.exe" $recoveryHash
    "Verified recovery installer and $($snapshot.Count) operator files for $old"
    Require-Idle
    if ((Installed) -ne $old) { throw 'Installation changed' }
    $removed = $true
    if (!$stable) { Uninstall-Installed -SavedLinks $links }
  }
  Require-Idle
  $removed = $true
  $from = "$version-rc.1"
  if ($stable) { $from = $old } else { Install-Quiet $bootstrap $from }
  Assert-PresenterLinks
  Verify-Engine "$profileDir\upgrade" $from -Upgrade
  Require-Idle
  Uninstall-Installed
  if (!(Test-Path "$profileDir\upgrade\myPresenter\library.db")) { throw 'Uninstall removed the test library' }
  Require-Idle
  Install-Quiet $installer $version
  Verify-Engine "$profileDir\clean" $version
  Require-Idle
  if (!$old) { Uninstall-Installed }
  if ((@($original | Sort-Object) -join "`n") -cne (@(Snap $store | Sort-Object) -join "`n")) {
    throw 'Operator profile changed'
  }
  if ($old) { SameAs $snapshot $store }
  $passed = $true
} finally {
  if ($removed -and !$passed) {
    Require-Idle
    if (Test-Path "$root\current\sq.version") {
      $current = Installed
      if ($current -in "$version-rc.1",$version) { Uninstall-Installed }
      elseif (!$old -or $current -ne $old) { throw 'Unexpected installation. Keeping the recovery vault intact.' }
    }
    if ($old) {
      Assert-Hash "$vault\recovery.exe" $recoveryHash
      if (!(Test-Path "$root\current")) { Install-Quiet "$vault\recovery.exe" $old }
      Verify-Content $oldPackage
      foreach ($path in $links.Keys) { Copy-Item -LiteralPath $links[$path] -Destination $path -Force }
      "Restored $old"
    }
  }
  if ($old -and $removed) {
    if ($login) { Set-ItemProperty $runKey -Name myPresenter -Value $login }
    if ($syncLogin) { Set-ItemProperty $runKey -Name 'myPresenter Sync' -Value $syncLogin }
    $run = Get-ItemProperty $runKey
    if ($run.myPresenter -ne $login -or $run.'myPresenter Sync' -ne $syncLogin) { throw 'Startup changed' }
    SameAs $snapshot $store
    "Startup entries and $($snapshot.Count) operator files unchanged"
  }
  if ($wasSync -and !(Get-Process mypresenter-start -ErrorAction SilentlyContinue) -and (Test-Path $launcher)) {
    # Resume just the user's pre-existing tray in the desktop session.
    $desktop.ShellExecute($launcher, '--sync', "$root\current", 'open', 1)
    WaitFor {
      Get-CimInstance Win32_Process -Filter "Name='mypresenter-start.exe'" |
        Where-Object { $_.ExecutablePath -eq $launcher -and $_.CommandLine -match '\s--sync\s*$' }
    } 30 'background sync restart' | Out-Null
    'Restored myPresenter Sync'
  }
}
"Verified stable stage $($ticket.stage) release $($ticket.release) at $env:GITHUB_SHA"
