# Booth check, started by hand on the presentation PC with myPresenter open. It covers what only the
# real PC shows: it puts a slide on the screens, then the logo (F7), then clears them, and takes a picture
# of every monitor each time. It reads NDI and sound from the core, says whether Windows Firewall lets a
# guest laptop in, then stops the engine once and times the launcher starting it again. No workflow
# starts it: the PC is not always on (owner, 18 Dec 2026).
#   powershell -ExecutionPolicy Bypass -File tools\pc\booth-check.ps1
# Results: report.txt and the monitor pictures in %LOCALAPPDATA%\myPresenter\booth-check\<time>.
# Refuses Sunday 06:00-13:00 (WIB): the church screens change and the engine restarts.
$ErrorActionPreference = 'Stop'
$wib = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTime]::UtcNow, 'SE Asia Standard Time')
if ($wib.DayOfWeek -eq 'Sunday' -and $wib.Hour -ge 6 -and $wib.Hour -lt 13) { throw 'No checks on Sunday 06:00-13:00 WIB: this PC runs the service.' }

$app = Join-Path $env:LOCALAPPDATA 'myPresenter'
$port = 4710
$settings = Join-Path $app 'settings.json'
if (Test-Path $settings) {
  $listen = (Get-Content $settings -Raw | ConvertFrom-Json).api.listen
  if ($listen) { $port = [int]($listen -split ':')[-1] }
}
$dir = Join-Path $app ('booth-check\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force $dir | Out-Null
$report = Join-Path $dir 'report.txt'
function Say($line) { Write-Host $line; Add-Content $report $line }
Write-Host 'The church screens show a slide, then the logo or black, then nothing, and the engine restarts once (about a minute).'
Read-Host 'Press Enter to start, or Ctrl+C to stop' | Out-Null

# Pictures at full resolution: the process must know each monitor's scale before it opens any window.
Add-Type 'using System; using System.Runtime.InteropServices; public static class BoothDpi { [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr v); }'
[void][BoothDpi]::SetProcessDpiAwarenessContext([IntPtr]-4)
Add-Type -AssemblyName System.Web.Extensions, System.Windows.Forms, System.Drawing
$json = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$json.MaxJsonLength = [int]::MaxValue
$ct = [Threading.CancellationToken]::None

function Send($obj) {
  $b = [Text.Encoding]::UTF8.GetBytes($json.Serialize($obj))
  $script:ws.SendAsync([ArraySegment[byte]]::new($b), 'Text', $true, $ct).Wait()
}
function Recv {
  $buf = New-Object byte[] 65536; $ms = New-Object IO.MemoryStream
  do { $r = $script:ws.ReceiveAsync([ArraySegment[byte]]::new($buf), $ct).Result; $ms.Write($buf, 0, $r.Count) } while (-not $r.EndOfMessage)
  $json.DeserializeObject([Text.Encoding]::UTF8.GetString($ms.ToArray()))
}
# Local clients need no token. Returns the core's session, which changes when the engine restarts.
function Connect([int]$Seconds) {
  $script:ws = $null
  for ($end = (Get-Date).AddSeconds($Seconds); -not $script:ws -and (Get-Date) -lt $end; ) {
    $c = New-Object System.Net.WebSockets.ClientWebSocket
    try { $c.ConnectAsync([Uri]"ws://127.0.0.1:$port/api", $ct).Wait(); $script:ws = $c } catch { Start-Sleep -Milliseconds 250 }
  }
  if (-not $script:ws) { throw "The core did not answer on port $port. Open myPresenter and try again." }
  Send @{ hello = @{ protocolMajor = 1; client = 'booth-check'; telemetry = $true } }
  do { $m = Recv } until ($m.ContainsKey('welcome'))
  $script:minor = [int]$m.welcome.protocolMinor
  do { $s = Recv } until ($s.ContainsKey('snapshot'))
  $script:snap = $s.snapshot
  $m.welcome.session
}
function Telemetry { do { $m = Recv } until ($m.ContainsKey('telemetry')); $m.telemetry }
$script:next = 0
function Live($cmd, $what) {
  $script:next++
  Send @{ request = @{ id = "$script:next"; live = $cmd } }
  do { $m = Recv } until ($m.ContainsKey('response') -and $m.response.id -eq "$script:next")
  if ($m.response.ContainsKey('error')) { throw "$what refused: $($m.response.error.message)" }
}
# A monitor that shows an output changes between the slide, logo and clear pictures.
function Shoot($tag) {
  $i = 0; $lit = @()
  foreach ($m in [Windows.Forms.Screen]::AllScreens) {
    $i++; $b = $m.Bounds
    $bmp = New-Object Drawing.Bitmap $b.Width, $b.Height
    $g = [Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen($b.Location, [Drawing.Point]::Empty, $b.Size); $g.Dispose()
    $n = 0
    for ($x = 0; $x -lt 32; $x++) { for ($y = 0; $y -lt 18; $y++) {
      if ($bmp.GetPixel([int](($x + .5) * $b.Width / 32), [int](($y + .5) * $b.Height / 18)).GetBrightness() -gt 0.08) { $n++ }
    } }
    $bmp.Save((Join-Path $dir "monitor$i-$tag.png"), [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    $lit += "monitor $i $([math]::Round(100 * $n / 576))% lit"
  }
  Say "${tag}: $($lit -join ', ')"
}
# The app's rule (ui/lib/health/panel.dart): a frame waiting over 1.5 s is behind, none sent in 3.5 s is stalled.
# JSON leaves out zero and false fields, so a missing lastVideoMs means no frame was sent.
function NdiState($o) {
  if ([int]$o.pendingVideoMs -gt 1500) { return "BEHIND, a frame has waited $($o.pendingVideoMs) ms" }
  if ($null -eq $o.lastVideoMs) { return 'NO FRAME SENT' }
  if ([int]$o.lastVideoMs -gt 3500) { return "STALLED, last frame $($o.lastVideoMs) ms ago" }
  "sends, last frame $($o.lastVideoMs) ms ago"
}

# A guest laptop's first packets reach this PC unasked (the core answers ICE-lite, core/src/laptop.rs), so Windows
# Firewall must let the engine in on the network the laptop uses. Rules may store %SystemRoot%-style paths.
function LaptopNetwork($exe) {
  $rules = @(Get-NetFirewallApplicationFilter | Where-Object { $exe -and [Environment]::ExpandEnvironmentVariables($_.Program) -eq $exe } |
    Get-NetFirewallRule | Where-Object { $_.Enabled -eq 'True' -and $_.Direction -eq 'Inbound' })
  foreach ($n in Get-NetConnectionProfile) {
    $p = @{ Public = 'Public'; Private = 'Private'; DomainAuthenticated = 'Domain' }[[string]$n.NetworkCategory]
    $on = { param($a) $rules | Where-Object { $_.Action -eq $a -and ([string]$_.Profile -eq 'Any' -or [string]$_.Profile -match $p) } }
    $open = (Get-NetFirewallProfile -Name $p).Enabled -ne 'True' -or ((& $on 'Allow') -and -not (& $on 'Block'))
    $ip = @(Get-NetIPAddress -InterfaceIndex $n.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).IPAddress -join ', '
    Say ("Guest laptop: network '{0}' ({1}) is {2}; Windows Firewall {3}" -f $n.Name, $ip, $p,
      $(if ($open) { 'lets myPresenter in' } elseif ($p -eq 'Public') { 'BLOCKS myPresenter: make this network Private in Windows Settings' }
        else { "BLOCKS myPresenter: as administrator, run netsh advfirewall firewall add rule name=`"myPresenter NDI`" dir=in action=allow program=`"$exe`" profile=private,domain enable=yes" }))
  }
}

$session = Connect 10
$names = @{}; foreach ($s in $snap.screens) { $names[$s.id] = $s.name }
$song = @($snap.presentations | Where-Object { $_.slides -gt 0 } | Sort-Object { $_.name }) | Select-Object -First 1
if (-not $song) { throw 'The library has no presentation with slides.' }
Say "myPresenter protocol 1.$minor, port $port, $($names.Count) screens; slide: $($song.name)"
LaptopNetwork (Get-Process -Name mypresenter -ErrorAction SilentlyContinue | Select-Object -First 1).Path

Live @{ goSlide = @{ presentationId = $song.id; index = 0 } } 'show the slide'
Start-Sleep -Seconds 3  # NDI receivers and tally refresh twice a second
$t = Telemetry
foreach ($o in $t.outputs) {
  Say ('NDI {0}: {1}; {2} receivers, {3} per thousand frames missed' -f $names[$o.screenId], (NdiState $o), [int]$o.receivers, [int]$o.videoOverrunPermille)
}
if (-not $t.outputs) { Say 'NDI: no screen sends NDI' }
$a = $t.audioState
Say ("Sound: device '{0}' {1}{2}" -f $(if ($a.device) { $a.device } else { 'none' }), $(if ($a.deviceOk) { 'plays' } else { 'DOES NOT PLAY' }), $(if ($a.deviceStatus) { " ($($a.deviceStatus))" }))
Shoot 'slide'
if ($minor -ge 74) {
  Live @{ standby = $true } 'logo (F7)'
  Start-Sleep -Seconds 1
  Shoot 'logo'
  Live @{ standby = $false } 'restore the screens'
} else { Say 'logo: this version has no Logo key (protocol 1.74)' }
Live @{ clear = 'LAYER_ALL' } 'clear all'
Start-Sleep -Seconds 1
Shoot 'clear'

$engine = Get-Process -Name mypresenter -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $engine) { Say 'restart: no engine process (mypresenter.exe) found' } else {
  $script:ws.Abort()
  $clock = [Diagnostics.Stopwatch]::StartNew()
  Stop-Process -Id $engine.Id -Force
  Start-Sleep -Milliseconds 500
  $after = Connect 60
  $answered = $clock.Elapsed.TotalSeconds
  $sends = -not $t.outputs  # nothing to wait for without NDI screens
  for ($end = (Get-Date).AddSeconds(30); -not $sends -and (Get-Date) -lt $end; ) {
    $now = (Telemetry).outputs
    $sends = $now -and -not ($now | Where-Object { (NdiState $_) -notlike 'sends*' })
  }
  Say ('restart: the engine answered after {0:N1} s{1}; NDI {2} after {3:N1} s' -f $answered,
    $(if ($after -eq $session) { ' BUT ITS SESSION DID NOT CHANGE' } else { '' }),
    $(if (-not $t.outputs) { 'not used' } elseif ($sends) { 'sends again' } else { 'DOES NOT SEND' }), $clock.Elapsed.TotalSeconds)
  Start-Sleep -Seconds 2
  Shoot 'after-restart'
}
try { $script:ws.CloseAsync('NormalClosure', 'done', $ct).Wait() } catch { }
Say "Pictures and report: $dir"
