# Read-only map of vMix and OBS on this PC, so myPresenter can later check that formats, frame rates,
# NDI settings and audio agree. Never prints stream keys, URLs or passwords: config files are read only
# for whitelisted format keys, and OBS's service.json (which holds the stream key) is never opened.
$ErrorActionPreference = 'Continue'
$fmt = 'FrameRate|FPS|Resolution|Width|Height|BaseCX|BaseCY|OutputCX|OutputCY|SampleRate|Interlace|ColorSpace|ColorFormat|ColorRange|VideoFormat|Encoder|Bitrate|KeyframeSec|Preset|ndi_|bw_mode|latency|hw_accel|sync|Alpha'
$secret = 'key|pass|token|secret|url|server|rtmp|auth'
'== processes'
Get-Process | Where-Object { $_.ProcessName -match '^(vMix|vMix64|obs64|obs32|ProPresenter|mypresenter)' } |
  ForEach-Object { '{0} {1} (RAM {2:N0} MB)' -f $_.ProcessName, $_.MainModule.FileVersionInfo.ProductVersion, ($_.WorkingSet64 / 1MB) }
'== vMix web API (127.0.0.1:8088, needs the Web Controller on)'
try {
  $x = [xml](Invoke-WebRequest -Uri 'http://127.0.0.1:8088/api' -UseBasicParsing -TimeoutSec 4).Content
  'version {0}, edition {1}, preset {2}' -f $x.vmix.version, $x.vmix.edition, $(if ($x.vmix.preset) { Split-Path -Leaf $x.vmix.preset } else { '(none)' })
  'recording {0}, streaming {1}, external {2}, multiCorder {3}, fullscreen {4}' -f $x.vmix.recording, $x.vmix.streaming, $x.vmix.external, $x.vmix.multiCorder, $x.vmix.fullscreen
  foreach ($i in $x.vmix.inputs.input) { 'input {0,3} {1,-12} {2}' -f $i.number, $i.type, $i.title }
  'overlays: ' + (($x.vmix.overlays.overlay | ForEach-Object { "$($_.number)=$($_.'#text')" }) -join ', ')
} catch { 'not reachable: ' + $_.Exception.Message }
'== vMix settings files (format keys only)'
$roots = @(Get-ChildItem $env:APPDATA, $env:LOCALAPPDATA, $env:ProgramData, "$env:USERPROFILE\Documents" -Directory -Filter '*vMix*' -ErrorAction SilentlyContinue | ForEach-Object FullName)
'folders: ' + ($roots -join '; ')
foreach ($root in $roots) {
  if (-not (Test-Path $root)) { continue }
  Get-ChildItem $root -Recurse -File -Include *.xml, *.config, *.ini -ErrorAction SilentlyContinue | Select-Object -First 40 | ForEach-Object {
    $f = $_
    $hits = Select-String -Path $f.FullName -Pattern $fmt -ErrorAction SilentlyContinue | Where-Object { $_.Line -notmatch $secret } | Select-Object -First 12
    if ($hits) { "-- $($f.FullName.Replace($env:USERPROFILE,'~')) ($($f.LastWriteTime.ToString('yyyy-MM-dd')))"; $hits | ForEach-Object { '   ' + $_.Line.Trim().Substring(0, [Math]::Min(160, $_.Line.Trim().Length)) } }
  }
}
'== vMix registry (format keys only)'
foreach ($k in 'HKCU:\Software\vMix', 'HKLM:\Software\vMix', 'HKLM:\Software\WOW6432Node\vMix') {
  if (Test-Path $k) { Get-ChildItem $k -Recurse -ErrorAction SilentlyContinue | ForEach-Object { $p = $_; $p.Property | Where-Object { $_ -match $fmt -and $_ -notmatch $secret } | ForEach-Object { '   {0}\{1} = {2}' -f $p.PSChildName, $_, $p.GetValue($_) } } }
}
'== OBS on this PC (profiles and scene NDI sources; service.json is never read)'
$obs = "$env:APPDATA\obs-studio"
if (Test-Path $obs) {
  Get-ChildItem "$obs\basic\profiles" -Recurse -Filter basic.ini -ErrorAction SilentlyContinue | ForEach-Object {
    "-- profile $($_.Directory.Name)"; Select-String -Path $_.FullName -Pattern $fmt | Where-Object { $_.Line -notmatch $secret } | ForEach-Object { '   ' + $_.Line.Trim() }
  }
  Get-ChildItem "$obs\basic\scenes" -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object {
    "-- scenes $($_.BaseName)"
    $j = Get-Content $_.FullName -Raw | ConvertFrom-Json
    foreach ($s in $j.sources) { if ($s.id -match 'ndi') { '   {0}: {1}' -f $s.name, (($s.settings.PSObject.Properties | Where-Object { $_.Name -match $fmt -or $_.Name -match 'ndi' } | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', ') } }
  }
} else { 'OBS is not installed on this PC (expected: OBS runs on the streaming computer)' }
'== obs-websocket reachable on this LAN? (port 4455 on this PC only; the OBS computer address is unknown)'
try { $c = New-Object Net.Sockets.TcpClient; $ok = $c.ConnectAsync('127.0.0.1', 4455).Wait(1500); "127.0.0.1:4455 open: $ok"; $c.Close() } catch { 'closed' }
