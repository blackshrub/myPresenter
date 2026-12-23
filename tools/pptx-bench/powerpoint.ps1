# PowerPoint's own rendering of the test decks, the reference for docs/import/pptx.md, made so that
# nobody at the PC can see it. Read-only checks first: PowerPoint installed, not open (automation
# would join that instance and quitting it would close someone's work), used before by this user,
# and the PC idle for 15 minutes. Then PowerPoint and the COM client (powerpoint-com.ps1) run on a
# separate, never-shown desktop; a watcher (Isolate.cs) kills PowerPoint at once if it shows up on
# the operator's desktop and logs every window it opens on the hidden one. Hard limit 8 minutes.
# A PowerPoint someone opens during the run is left alone; it would join the hidden instance, so the
# run is kept short and only starts after 15 idle minutes.
# Usage: powerpoint.ps1 <decks dir> <out dir>
param([string]$Decks, [string]$Out)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Out | Out-Null
$report = [ordered]@{}
function Done($why) { $report.result = $why; $report | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $Out 'isolation.json') -Encoding UTF8; $why }

# Where this job runs: the runner was started from the logged-in desktop, so its session is the operator's.
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class Idle { [StructLayout(LayoutKind.Sequential)] struct L { public uint cb; public uint t; } [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref L l); [DllImport("kernel32.dll")] public static extern uint WTSGetActiveConsoleSessionId(); public static uint Ms() { var l = new L(); l.cb = 8; GetLastInputInfo(ref l); return unchecked((uint)Environment.TickCount - l.t); } }'
$report.job_session = (Get-Process -Id $PID).SessionId
$report.console_session = [Idle]::WTSGetActiveConsoleSessionId()
$report.interactive = [Environment]::UserInteractive
$report.explorer_sessions = @(Get-Process explorer -ErrorAction SilentlyContinue | ForEach-Object SessionId | Sort-Object -Unique)
# quser does not exist on Windows Home: the console user from CIM instead
$report.console_user = try { (Get-CimInstance Win32_ComputerSystem).UserName } catch { 'unknown' }
$report.idle_minutes = [Math]::Round([Idle]::Ms() / 60000, 1)
"Job session $($report.job_session), console session $($report.console_session), interactive $($report.interactive), explorer in sessions $($report.explorer_sessions -join ','), idle $($report.idle_minutes) min"
"Console user: $($report.console_user)"

$clsid = (Get-ItemProperty 'Registry::HKEY_CLASSES_ROOT\PowerPoint.Application\CLSID' -ErrorAction SilentlyContinue).'(default)'
$server = if ($clsid) { (Get-ItemProperty "Registry::HKEY_CLASSES_ROOT\CLSID\$clsid\LocalServer32" -ErrorAction SilentlyContinue).'(default)' }
$exe = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\POWERPNT.EXE' -ErrorAction SilentlyContinue).'(default)'
$ospp = Get-ChildItem 'C:\Program Files*\Microsoft Office\Office16\OSPP.VBS' -ErrorAction SilentlyContinue | Select-Object -First 1
$report.licence = try { if ($ospp) { @(cscript //nologo $ospp.FullName /dstatus 2>&1 | Select-String 'LICENSE STATUS|ERROR CODE' | ForEach-Object { $_.Line.Trim() }) } } catch { "unknown: $($_.Exception.Message)" }
$report.com_server = $server
"PowerPoint $exe; COM server '$server'; licence $($report.licence -join ' / ')"
if (-not $exe -or -not (Test-Path $exe) -or -not $server) { return Done 'skipped: PowerPoint not installed' }
if (Get-Process POWERPNT -ErrorAction SilentlyContinue) { return Done 'skipped: PowerPoint is open on this PC' }
if (-not (Test-Path 'HKCU:\Software\Microsoft\Office\16.0\PowerPoint')) { return Done 'skipped: PowerPoint never used by this user (first-run dialogs)' }
if ($report.idle_minutes -lt 15) { return Done "skipped: someone used this PC $($report.idle_minutes) min ago" }

Add-Type -Path (Join-Path $PSScriptRoot 'Isolate.cs') -ReferencedAssemblies System.Management
$desk = "pptx-bench-$PID"
[Isolate]::Open($desk)
$report.window_station = [Isolate]::Station
"Window station: $($report.window_station)"
[Isolate]::Watch()
$started = @()
try {
  # PowerPoint first, started the way COM starts it but on the hidden desktop; the client joins it.
  $ppPid = [Isolate]::Start($exe, "$server -Embedding")
  $started += $ppPid
  Start-Sleep -Seconds 8
  Get-Process -Id $ppPid -ErrorAction SilentlyContinue | ForEach-Object { $_.PriorityClass = 'Idle' }
  $ps = "$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
  $com = Join-Path $PSScriptRoot 'powerpoint-com.ps1'
  $childPid = [Isolate]::Start($ps, "`"$ps`" -NoProfile -ExecutionPolicy Bypass -File `"$com`" -Decks `"$((Resolve-Path $Decks).Path)`" -Out `"$Out`"")
  $started += $childPid
  $child = Get-Process -Id $childPid -ErrorAction SilentlyContinue
  if ($child) { $child.PriorityClass = 'Idle'; if (-not $child.WaitForExit(8 * 60 * 1000)) { 'COM client still running after 8 minutes: stopped' ; $report.timeout = $true } }
  Start-Sleep -Seconds 5
} finally {
  # whatever is left of what this script started, or PowerPoint seen on the hidden desktop, goes; nothing else
  foreach ($p in $started + @([Isolate]::OnHidden) | Sort-Object -Unique) {
    if (Get-Process -Id $p -ErrorAction SilentlyContinue) { "stopping pid $p"; Stop-Process -Id $p -Force -ErrorAction SilentlyContinue }
  }
  Start-Sleep -Seconds 2
  [Isolate]::Close()
  $report.watcher = @([Isolate]::Log)
  "Watcher:"; $report.watcher | ForEach-Object { "  $_" }
  $log = Join-Path $Out 'com.log'
  if (Test-Path $log) { "COM client log:"; Get-Content $log | Select-Object -Skip 18 | ForEach-Object { "  $_" } }
}
$visible = @($report.watcher | Where-Object { $_ -match 'KILLED|window on the hidden desktop|new window of' })
Done $(if ($visible) { 'windows seen: see watcher' } else { 'no PowerPoint window on any desktop' })
