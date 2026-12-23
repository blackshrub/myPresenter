# Build the paired Web app on the booth. Run from the repository root. package.yml runs it beside the
# Rust compiler, so it must finish before the Windows UI is built in the same ui folder.
$ErrorActionPreference = 'Stop'
(Get-Process -Id $PID).PriorityClass = 'Idle'
if ($env:MP_PRODUCT_VERSION -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$') { throw 'Invalid version' }
. "$PSScriptRoot\windows.ps1"
Assert-OperatorAway
Set-Location ui
flutter pub get --enforce-lockfile
if ($LASTEXITCODE) { throw 'Could not restore the Flutter lockfile' }
flutter test --no-pub --reporter expanded test/operator_contract_test.dart
if ($LASTEXITCODE) { throw 'Operator contract failed' }
$browsers = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")
$env:CHROME_EXECUTABLE = $browsers | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $env:CHROME_EXECUTABLE) { throw 'Chrome or Edge is required to verify Live telemetry' }
& "$PSScriptRoot\test-web-windows.ps1"
flutter build web --release --no-pub --wasm --no-web-resources-cdn --base-href / --build-name ($env:MP_PRODUCT_VERSION -replace '-.*$', '') --build-number $env:GITHUB_RUN_NUMBER
if ($LASTEXITCODE) { throw 'Web build failed' }
$commit = Get-PresenterCommit
$api = Get-Content ../api/src/lib.rs -Raw
$protocol = @{}
foreach ($part in 'major', 'minor') {
  $expected = [regex]::Match($api, "PROTOCOL_$($part.ToUpperInvariant()): u32 = (\d+);")
  if (-not $expected.Success) { throw 'Unknown API version' }
  $protocol[$part] = [int]$expected.Groups[1].Value
}
$contract = (Get-FileHash ../api/proto/mypresenter/api/v1/api.proto -Algorithm SHA256).Hash.ToLowerInvariant()
@{ version = $env:MP_PRODUCT_VERSION; commit = $commit; protocol = $protocol; contract_sha256 = $contract } |
  ConvertTo-Json -Depth 4 -Compress | Set-Content -Encoding Ascii build/web/build-info.json
"commit=$commit" | Add-Content $env:GITHUB_OUTPUT
