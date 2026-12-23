# Builds, packs and tests the Windows installer on the Windows VM on the Proxmox host, without GitHub.
# tools/package/vm-build.sh on the production server copies one commit here and runs this script:
#   -Mode test     a test build with a throwaway key; nothing is released
#   -Mode stage    a stable release for the signing host (staged.py): Web beside Rust, the lower-version
#                  bootstrap and windows.tar, as package.yml with stage_only did on the booth PC
#   -Mode install  the installer test of a sealed stable release (install-stable.ps1): the public version
#                  -InstallOver is installed first, updated with the signed package and removed at the end
# The steps call the same functions in windows.ps1 and pc-test.ps1 that package.yml called. The VM also runs the
# office's ERP (Accurate); that uses little CPU, so the build runs at normal priority (owner, 18 Dec 2026) and
# writes only to drive D (the install test also to this user's profile on C, which it cleans).
# myPresenter has no beta channel (owner, 18 Dec 2026). The install ticket arrives on standard input.
param(
  [Parameter(Mandatory)][string]$Version,
  [ValidateSet('test', 'stage', 'install')][string]$Mode = 'test',
  [Parameter(Mandatory)][ValidateRange(1, 65535)][int]$RunNumber,
  [Parameter(Mandatory)][string]$Work,
  [string]$InstallOver = ''
)
$ErrorActionPreference = 'Stop'
if ($Version -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$') { throw "version '$Version' is not SemVer 2" }
. .\tools\package\windows.ps1
$commit = Get-PresenterCommit

# What the Actions runner gave a job, and the package job's own env
$env:RUNNER_NAME = 'winvm'
$env:RUNNER_TEMP = "$Work\temp"
$env:GITHUB_ENV = "$Work\env"; $env:GITHUB_PATH = "$Work\path"; $env:GITHUB_OUTPUT = "$Work\output"
$env:GITHUB_STEP_SUMMARY = "$Work\summary.md"
New-Item -ItemType Directory -Force $env:RUNNER_TEMP | Out-Null
foreach ($file in $env:GITHUB_ENV, $env:GITHUB_PATH, $env:GITHUB_OUTPUT) { if (!(Test-Path $file)) { New-Item -ItemType File $file | Out-Null } }
$env:GITHUB_SHA = $commit; $env:GITHUB_RUN_ID = $RunNumber; $env:GITHUB_RUN_NUMBER = $RunNumber; $env:GITHUB_RUN_ATTEMPT = 1
$env:DEPS = 'D:\mypresenter\deps'; $env:PUB_CACHE = 'D:\mypresenter\pub-cache'
$env:VPK_VERSION = [regex]::Match((Get-Content -Raw core\Cargo.toml), 'velopack = .*?"=([\d.]+)"').Groups[1].Value
if (!$env:VPK_VERSION) { throw 'velopack version not found in core/Cargo.toml' }
$Channel = 'stable'
$env:VERSION = $Version; $env:CHANNEL = $Channel
$env:CARGO_TARGET_DIR = 'D:\mypresenter\target-lgpl'
$env:TEST = 'false'; $env:RELEASE = 'false'; $env:PUBLISH = 'false'; $env:FEED_TEST = 'false'
$env:PC_IN_USE = '1' # an SSH session has no desktop: no operator window
$root = "$env:LOCALAPPDATA\myPresenter.App"; $port = 4796
if ($Mode -eq 'stage') {
  $env:RELEASE = 'true'; $env:WEB_HERE = 'true'; $env:MAC_ACTIVE = 'false'
  $env:BOOTH_PAIR = "D:\mypresenter\releases\booth\$RunNumber-1"
  $env:WINDOWS_SIGN_THUMBPRINT = '' # no Authenticode certificate yet
  if ($Version -cnotmatch '^\d+\.\d+\.\d+$') { throw 'A stable stage needs a stable version' }
  $env:STABLE_STAGE = 'true'; $env:STAGE_ONLY = 'true'
  $env:MYPRESENTER_UPDATE_FEED = 'https://mypresenter.gkbj.org/download/'
}
"version $Version, mode $Mode, channel $Channel, run $RunNumber, commit $commit"

if ($Mode -eq 'install') {
  . .\tools\package\pc-test.ps1
  $env:HANDOFF = [Console]::In.ReadLine()
  $env:INSTALL_OVER = $InstallOver; $env:EXPECTED_CERT = ''
  if ($InstallOver -cnotmatch '^\d+\.\d+\.\d+$') { throw 'Name the public stable version to update from' }
  $store = "$env:LOCALAPPDATA\myPresenter"; $vaults = "$env:LOCALAPPDATA\myPresenter-release-backups"; $backups = "$env:LOCALAPPDATA\backups" # from Start-Installed below
  # Start from the public version, as the booth would, with an operator profile made by that version.
  if (Test-Path "$root\current") { Uninstall-Installed }
  Remove-Item -LiteralPath $store, $vaults, $backups -Recurse -Force -ErrorAction SilentlyContinue
  $p = Start-Process "D:\mypresenter\releases\booth\public-$InstallOver\windows\myPresenter_app.exe" -ArgumentList '--silent' -Wait -PassThru
  if ($p.ExitCode -or (Installed) -ne $InstallOver) { throw "Could not install the public $InstallOver" }
  Start-Installed $env:LOCALAPPDATA ''
  WaitFor { Setup } 90 "the public $InstallOver answering" | Out-Null
  Stop-Installed | Out-Null
  "installed the public $InstallOver with an operator profile of $(@(Get-ChildItem $store -Recurse -File).Count) files"
  try { .\tools\package\install-stable.ps1 }
  finally {
    Get-Process mypresenter, mypresenter-start, mypresenter_ui -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$root\*" } | Stop-Process -Force
    if (Test-Path "$root\Update.exe") { Uninstall-Installed }
    Remove-Item -LiteralPath $store, $vaults, $backups -Recurse -Force -ErrorAction SilentlyContinue
    'removed the test installation and its profile'
  }
  return
}

if (-not (Select-String -Quiet 'VelopackApp' core/src/bin/mypresenter-start.rs)) { throw 'core/src/bin/mypresenter-start.rs does not call VelopackApp' }
if ($env:BOOTH_PAIR -and (Test-Path $env:BOOTH_PAIR)) { throw "$env:BOOTH_PAIR exists" }
Install-PresenterTools
.\tools\package\flutter-windows.ps1
$env:Path = ((Get-Content $env:GITHUB_PATH) -join ';') + ";$env:Path"

$path = $env:Path; $env:Path = "$env:FFMPEG_DIR\bin;$env:Path"
cargo test --locked --release --manifest-path audio/Cargo.toml --lib
if ($LASTEXITCODE) { throw 'Windows audio tests failed' }
$env:Path = $path

if ($env:WEB_HERE -eq 'true') { $web = Start-PresenterWeb }
Initialize-PresenterSigning
Build-PresenterExecutables
if ($web) { Complete-PresenterWeb $web }
Push-Location ui
flutter pub get --enforce-lockfile
if ($LASTEXITCODE) { throw "pub get exited with $LASTEXITCODE" }
flutter build windows --release --no-pub --build-name ($Version -replace '-.*$', '') --build-number $RunNumber
if ($LASTEXITCODE) { throw "flutter build exited with $LASTEXITCODE" }
Pop-Location

if ($env:RELEASE -eq 'true') {
  # Check the version, source and API of the paired Web build
  $webDir = "$env:RUNNER_TEMP\paired-web-$RunNumber"
  New-Item -ItemType Directory -Path $webDir | Out-Null
  tar.exe -xf "$env:BOOTH_PAIR\web.zip" -C $webDir
  if ($LASTEXITCODE) { throw 'Could not extract the Web app' }
  $web = Get-PresenterWebBuild
  "Verified paired builds for $Version at $($web.commit)"
}
New-PresenterAppFolder
Assert-PresenterAppImports
Save-PresenterPackage

if ($Mode -eq 'stage') {
  Complete-PresenterRelease
  # Keep the installer with its Web build for the install test, then archive what the signing host needs
  $source = "$env:RUNNER_TEMP\artifact"
  Copy-Item $source "$env:BOOTH_PAIR\windows" -Recurse
  foreach ($file in Get-ChildItem $source -File) {
    if ((Get-FileHash $file.FullName).Hash -ne (Get-FileHash "$env:BOOTH_PAIR\windows\$($file.Name)").Hash) { throw 'Windows staging failed' }
  }
  # Send each byte once: an unsigned Setup ends with the whole update package, which staged.py cuts out.
  (Get-FileHash "$env:BOOTH_PAIR\bootstrap.exe").Hash.ToLowerInvariant() | Set-Content -Encoding Ascii "$env:BOOTH_PAIR\bootstrap.sha256"
  $proof = Get-Content "$env:BOOTH_PAIR\windows\release-check.json" -Raw -Encoding UTF8 | ConvertFrom-Json
  $skip = if ($proof.windows_authenticode) { @() } else { @('--exclude', '*.nupkg') }
  tar.exe -cf "$Work\windows.tar" @skip -C $env:BOOTH_PAIR windows web.zip bootstrap.sha256
  if ($LASTEXITCODE) { throw 'Could not archive the stable build' }
  "Windows archive SHA256 $((Get-FileHash "$Work\windows.tar" -Algorithm SHA256).Hash)"
}
Get-ChildItem "$env:RUNNER_TEMP\artifact" | ForEach-Object { '{0}  {1:N1} MB' -f $_.Name, ($_.Length / 1MB) }
