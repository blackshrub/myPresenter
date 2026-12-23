# Helpers for the install tests, run by Windows PowerShell 5.1 on the
# church PC. The step sets $root (the install folder) and $port (the test core's API port), then
# dot-sources this file.

# Every file under $dir with its SHA-256, to prove a folder came through unchanged.
function Snap($dir) {
  if (Test-Path $dir) {
    Get-ChildItem $dir -Recurse -File | ForEach-Object { "$($_.FullName.Substring($dir.Length)) $((Get-FileHash $_.FullName -Algorithm SHA256).Hash)" }
  }
}

# One request to the core's API in JSON (api/README.md), as a browser or tool on this computer would send it.
function Ask([string] $body, [int] $seconds = 10) {
  $ws = [System.Net.WebSockets.ClientWebSocket]::new()
  $cts = [Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds($seconds))
  try {
    $ws.ConnectAsync([Uri]"ws://127.0.0.1:$port/api", $cts.Token).GetAwaiter().GetResult()
    $send = { param($text) $b = [Text.Encoding]::UTF8.GetBytes($text); $ws.SendAsync([ArraySegment[byte]]::new($b), 'Text', $true, $cts.Token).GetAwaiter().GetResult() }
    $buf = New-Object byte[] 65536
    $recv = {
      $ms = New-Object IO.MemoryStream
      do { $r = $ws.ReceiveAsync([ArraySegment[byte]]::new($buf), $cts.Token).GetAwaiter().GetResult(); $ms.Write($buf, 0, $r.Count) } while (-not $r.EndOfMessage)
      [Text.Encoding]::UTF8.GetString($ms.ToArray()) | ConvertFrom-Json
    }
    & $send '{"hello":{"protocolMajor":1,"protocolMinor":1,"client":"package-test","telemetry":false}}'
    do { $hello = (& $recv).welcome } while (-not $hello)
    $script:apiVersion = "$($hello.protocolMajor).$($hello.protocolMinor)"
    & $send ('{"request":{"id":"1",' + $body + '}}')
    while ($true) { $m = & $recv; if ($m.response.id -eq '1') { return $m.response } }
  } finally { $ws.Dispose() }
}

function Setup { try { (Ask '"getSetup":{}' 5).setup } catch { $null } }

# Seconds until $ok is true; throws after $seconds.
function WaitFor([scriptblock] $ok, [int] $seconds, [string] $what) {
  $clock = [Diagnostics.Stopwatch]::StartNew()
  while ($clock.Elapsed.TotalSeconds -lt $seconds) { $v = & $ok; if ($v) { return $clock.Elapsed.TotalSeconds }; Start-Sleep -Milliseconds 500 }
  throw "${what}: not within $seconds s"
}

# The installed program's processes (never another job's core).
function Ours { Get-Process mypresenter, mypresenter-start, mypresenter_ui -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$root\*" } }

function Installed { (Select-String '<version>(.*)</version>' "$root\current\sq.version").Matches[0].Groups[1].Value }

# Windows can redirect both folders, for example to OneDrive.
function Get-PresenterLinks {
  foreach ($folder in 'DesktopDirectory', 'Programs') {
    $location = [Environment]::GetFolderPath($folder)
    if (!$location) { throw "Windows does not report $folder" }
    Join-Path $location 'myPresenter.lnk'
  }
}

function Assert-PresenterLinks {
  $shell = New-Object -ComObject WScript.Shell
  $launcher = Join-Path $root 'current\mypresenter-start.exe'
  foreach ($path in Get-PresenterLinks) {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Missing myPresenter shortcut' }
    $link = $shell.CreateShortcut($path)
    $icon = ($link.IconLocation -replace ',\s*0$', '').Trim('"')
    if ($link.TargetPath -ne $launcher -or $icon -ne $launcher) { throw 'Incorrect myPresenter shortcut target or icon' }
  }
  'Desktop and Start menu both use the installed launcher and its icon'
}

# Starts the installed program where its shortcuts point, with a data folder of its own (LOCALAPPDATA for
# these processes only): one small NDI screen under a name no other job uses, no output window, no sound,
# its own API port and backups, updates from $source (empty: the feed built into the program). Without
# NDI_RUNTIME_DIR_V6, NDI can only come from the app folder. The operator window opens on the main monitor
# only when nobody used the PC in the last 15 minutes; otherwise the engine runs alone.
function Start-Installed([string] $home_, [string] $source, [switch] $NoOutputs) {
  New-Item -ItemType Directory -Force "$home_\myPresenter" | Out-Null
  $screen = @{ id = 'install-check'; name = 'Install check'; stage = $false; output = 'ndi:myPresenter Install check'; width = 640; height = 360; fps = 29.97; premultiplied_alpha = $false; alpha = $false }
  if ($NoOutputs) { $screen.output = 'none' }
  @{ api = @{ listen = "127.0.0.1:$port" }; audio = @{ output = '' }; backup = @{ dir = "$home_\backups" }; update = @{ source = $source }; screens = @($screen) } |
    ConvertTo-Json -Depth 4 | Set-Content -Encoding ascii "$home_\myPresenter\settings.json"
  $saved = $env:LOCALAPPDATA, $env:NDI_RUNTIME_DIR_V6
  $env:LOCALAPPDATA = $home_; Remove-Item env:NDI_RUNTIME_DIR_V6 -ErrorAction SilentlyContinue
  if ($env:PC_IN_USE -eq '1') { $env:MYPRESENTER_NO_WINDOW = '1' } # survives the update's restart
  try { Start-Process "$root\current\mypresenter-start.exe" }
  finally { $env:LOCALAPPDATA, $env:NDI_RUNTIME_DIR_V6 = $saved }
}

function WaitForWindow([string] $what) {
  if ($env:PC_IN_USE -ne '1') { WaitFor { Ours | Where-Object { $_.ProcessName -eq 'mypresenter_ui' -and $_.MainWindowHandle -ne 0 } } 60 $what | Out-Null }
}

# Closing the operator window (nothing on air, so no question) ends the engine and the supervisor; without a
# window, ending the supervisor closes the engine's standard input and it quits.
function Stop-Installed {
  if ($env:PC_IN_USE -ne '1') { (Ours | Where-Object ProcessName -eq 'mypresenter_ui').CloseMainWindow() | Out-Null }
  else { Ours | Where-Object ProcessName -eq 'mypresenter-start' | Stop-Process }
  WaitFor { -not (Ours) } 60 'every process gone'
}

# Uninstalls as Installed apps does; the program, its shortcut and the Run value must go.
function Uninstall-Installed([hashtable]$SavedLinks) {
  $t = Measure-Command { $p = Start-Process "$root\Update.exe" -ArgumentList 'uninstall', '--silent' -Wait -PassThru }
  Start-Sleep -Seconds 5 # Update.exe deletes itself a few seconds after it ends
  # An older installer created only the Start entry. Retire a manually
  # created desktop shortcut only if it is the exact one in the backup.
  if ($SavedLinks -and !$p.ExitCode -and !(Test-Path "$root\current")) {
    foreach ($path in $SavedLinks.Keys) {
      if ((Test-Path -LiteralPath $path) -and
          (Get-FileHash -LiteralPath $path).Hash -eq (Get-FileHash -LiteralPath $SavedLinks[$path]).Hash) {
        Remove-Item -LiteralPath $path
      }
    }
  }
  $run = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run').myPresenter
  $links = @(Get-PresenterLinks | Where-Object { Test-Path -LiteralPath $_ })
  "uninstalled in {0:N1} s (exit $($p.ExitCode)); shortcuts remaining: $($links.Count)" -f $t.TotalSeconds
  if ($p.ExitCode -or (Test-Path "$root\current") -or $links.Count -or $run) { throw 'Uninstall failed or left the program, a shortcut or the Run value' }
}

function CheckServiceHours {
  if ($env:RUNNER_NAME -eq 'winvm') { return } # the build VM runs no services
  $wib = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTime]::UtcNow, 'SE Asia Standard Time')
  if ($wib.DayOfWeek -eq 'Sunday' -and $wib.Hour -ge 6 -and $wib.Hour -lt 13) { throw 'The booth is in service.' }
}

function Snapshot([string]$folder) {
  if ((Get-Item -LiteralPath $folder -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Unexpected profile redirection'}
  $entries = @(Get-ChildItem -LiteralPath $folder -Recurse -Force)
  if ($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }) {throw 'Unexpected link in profile'}
  $entries | Where-Object { -not $_.PSIsContainer } | ForEach-Object { "$($_.FullName.Substring($folder.Length)) $((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)" } | Sort-Object
}
function SameAs($expected, $folder) {
  $observed = @(Snapshot $folder)
  if (-not $expected.Count -or $expected.Count -ne $observed.Count -or (Compare-Object $expected $observed -CaseSensitive)) {throw 'Profile verification failed'}
}

function CheckPackage($version) {
  $index = Get-Content "$releaseDir\releases.beta.json" -Raw | ConvertFrom-Json
  $assets = @($index.Assets | Where-Object Version -eq $version)
  if (@($assets | Where-Object Type -eq 'Full').Count -ne 1) { throw 'Need one full package' }
  foreach ($asset in $assets) {
    if ($asset.PackageId -ne 'myPresenter.App' -or $asset.FileName -notin @("myPresenter.App-$version-beta-full.nupkg","myPresenter.App-$version-beta-delta.nupkg")) { throw 'Unexpected package' }
    $file = Get-Item -LiteralPath "$releaseDir\$($asset.FileName)"
    if ($file.Length -ne $asset.Size -or (Get-FileHash -LiteralPath $file.FullName).Hash -ne $asset.SHA256) { throw 'Invalid package' }
  }
}
function FindInstalledSetup($version) {
  # Staging a newer beta replaces the channel's Setup.exe even when the
  # operator keeps the previous version. Back up the matching installer.
  $package = Get-Item -LiteralPath "$releaseDir\myPresenter.App-$version-beta-full.nupkg"
  $expected = (Get-FileHash -LiteralPath $package.FullName).Hash
  $candidates = @(
    Get-Item -LiteralPath "$releaseDir\myPresenter.App-beta-Setup.exe" -ErrorAction SilentlyContinue
    Get-ChildItem -Path "$releaseDir\..\booth\*\windows\myPresenter_app.exe" -File -ErrorAction SilentlyContinue
  )
  foreach ($file in $candidates) {
    if ($file.VersionInfo.ProductVersion -ne $version -or $file.Length -le $package.Length) { continue }
    # Velopack appends the full package to the setup executable.
    $stream = $file.OpenRead()
    try {
      $null = $stream.Seek(-$package.Length, [IO.SeekOrigin]::End)
      if ((Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -eq $expected) { return $file.FullName }
    } finally {
      $stream.Dispose()
    }
  }
  throw "No verified installer for the installed beta $version"
}

function Isolated($info) {
  if (-not $info -or @($info.settings.screens).Count -ne 1 -or $info.settings.screens[0].id -ne 'install-check' -or $info.settings.screens[0].output -ne 'none' -or $info.settings.audio.output -or (Ours | Where-Object ProcessName -eq 'mypresenter_ui')) {throw 'Isolated verification not active'}
}
function Stop-Isolated {
  $testCore = Get-NetTCPConnection -State Listen -LocalAddress '127.0.0.1' -LocalPort $port -ErrorAction SilentlyContinue
  $coreProcesses = @(Ours | Where-Object { $_.ProcessName -eq 'mypresenter' -and $_.Id -eq $testCore.OwningProcess })
  if ($coreProcesses.Count -ne 1) {throw 'Test engine not found'}
  Isolated (Setup)
  $parentId = (Get-CimInstance -ClassName Win32_Process -Filter "ProcessId = $($coreProcesses[0].Id)").ParentProcessId
  $supervisor = @(Ours | Where-Object { $_.Id -eq $parentId -and $_.ProcessName -eq 'mypresenter-start' })
  if ($supervisor.Count -ne 1) {throw 'Test supervisor not found'}
  Stop-Process -InputObject $supervisor[0] -ErrorAction Stop
  WaitFor { -not (Ours) } 45 'test process exit' | Out-Null
}
