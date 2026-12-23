# Transport bench for the church PC: builds the Rust bench and the Dart AOT client, then measures
# round trip and CPU for WebSocket, raw TCP, named pipes and AF_UNIX on loopback, and prints a table.
# Run from a checkout of the api-research branch:
#   powershell -ExecutionPolicy Bypass -File research\api\pc-bench.ps1
# Env: CARGO_TARGET_DIR (default D:\mypresenter\target), DART (default Flutter's bundled dart.exe).
# Opens no window and uses no GPU; about 2 CPU cores for 4 to 5 minutes after the build.
# Windows PowerShell 5.1 compatible; also runs under pwsh on Linux for testing.

$ErrorActionPreference = 'Continue'
$onWindows = ($env:OS -eq 'Windows_NT')
$ext = ''
if ($onWindows) {
    $ext = '.exe'
    # Runner shells may start with a stale PATH; rustup and cargo live in the user PATH.
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
if (-not $env:CARGO_TARGET_DIR) { $env:CARGO_TARGET_DIR = 'D:\mypresenter\target' }
$target = $env:CARGO_TARGET_DIR
$dart = $env:DART
if (-not $dart) { $dart = 'C:\dev\flutter\bin\cache\dart-sdk\bin\dart.exe' }
$here = $PSScriptRoot
$manifest = Join-Path (Join-Path $here 'bench') 'Cargo.toml'
$exe = Join-Path (Join-Path $target 'release') "transport$ext"
$dartExe = Join-Path $target "dart-client$ext"

Write-Host "== machine"
if ($onWindows) {
    Write-Host ((Get-CimInstance Win32_Processor | Select-Object -First 1).Name)
    $os = Get-CimInstance Win32_OperatingSystem
    Write-Host "$($os.Caption) $($os.Version)"
    powercfg /getactivescheme
}
& rustc --version
Write-Host "CARGO_TARGET_DIR=$target"

Write-Host "== build (idle priority)"
$cargo = (Get-Command cargo).Source
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $cargo
$psi.Arguments = "build --release --no-default-features --bin transport --manifest-path `"$manifest`""
$psi.UseShellExecute = $false
$p = [System.Diagnostics.Process]::Start($psi)
# Children (rustc) inherit the idle class; cargo spends its first moments reading manifests.
try { $p.PriorityClass = 'Idle' } catch { Write-Host "could not lower build priority: $_" }
$p.WaitForExit()
if ($p.ExitCode -ne 0 -or -not (Test-Path $exe)) { Write-Host "BUILD FAILED (cargo exit $($p.ExitCode))"; exit 1 }

$haveDart = $false
if (Test-Path $dart) {
    & $dart --version
    Push-Location (Join-Path $here 'dart_transport')
    & $dart pub get --offline
    & $dart compile exe bin/transport_client.dart -o $dartExe
    Pop-Location
    $haveDart = Test-Path $dartExe
}
if (-not $haveDart) { Write-Host "Dart client not built (looked for $dart); Dart rows are skipped." }

Write-Host "== runs"
$kinds = @('ws-json', 'tcp-json', 'pipe-json', 'uds-json')
$tests = @(@('rtt', '20000'), @('stream', '1000', '10'), @('stream', '30', '10'))
$clients = @('rust')
if ($haveDart) { $clients += 'dart' }
$rows = @()
foreach ($client in $clients) {
    foreach ($kind in $kinds) {
        foreach ($t in $tests) {
            $a = @('run', $kind) + $t
            if ($client -eq 'dart') { $a += @('--client', $dartExe) }
            $out = & $exe @a
            $row = $out | Where-Object { $_ -like '|*' }
            if (-not $row) { $row = "| $kind | $client | $($t -join ' ') | FAILED (no result, exit $LASTEXITCODE) | | | | | |" }
            foreach ($r in $row) { Write-Host $r; $rows += $r }
        }
    }
}

$stamp = Get-Date -Format 'yyyy-MM-dd HH:mm'
$summary = @(
    '',
    "== summary (transport bench, $stamp)",
    '| transport | client | test | RTT p50 | RTT p99 | RTT p99.9 | core CPU | client CPU | one-way p50 / p99 |',
    '|---|---|---|---|---|---|---|---|---|'
) + $rows + @(
    '',
    'RTT: go-to-slide command and its ack, one in flight, after 2,000 warm-up round trips.',
    'CPU: % of one core per process, measured by the driver between the first and the last event.',
    'Windows counts process CPU per scheduler tick (about 15.6 ms), so the 30/s rows are coarse.',
    '1,000 events/s is a stress rate; 30/s is the per-frame telemetry rate. One-way latency: Rust client only.',
    'The core side raises the timer resolution to 1 ms (timeBeginPeriod) so 1 ms event pacing is real.'
)
$summary | ForEach-Object { Write-Host $_ }
$summary | Set-Content -Path (Join-Path $target 'pc-bench-summary.md') -Encoding ascii
Write-Host "summary also written to $(Join-Path $target 'pc-bench-summary.md')"
