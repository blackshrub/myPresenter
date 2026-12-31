# A sample service in your browser, from this source, on Windows:
#   powershell -ExecutionPolicy Bypass -File tools\demo\run.ps1 [en|id] [-Rebuild]
# The first run puts FFmpeg, libclang and Flutter in target\tools and builds the engine and the operator app, which
# takes a while. Each run starts from an empty library in target\demo, so your own myPresenter library is never
# opened. Ctrl+C stops it. Needs Git, Rust, Python 3.11 or later and the C++ tools of Visual Studio.
# Env: PORT (17950), CORE_API (127.0.0.1:4790), CORE_ARGS (--ndi sends the screens to NDI), FFMPEG_DIR (your own FFmpeg 8).
param([ValidateSet('en', 'id')][string]$Lang = 'en', [switch]$Rebuild)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
Set-Location $repo
$tools = "$repo\target\tools"
New-Item -ItemType Directory -Force $tools | Out-Null

# What an installer has to put on the computer. Say everything that is missing at once.
$python = $null
foreach ($name in 'py', 'python') {
  if ($python -or -not (Get-Command $name -ErrorAction SilentlyContinue)) { continue }
  # The python.exe that Windows ships only opens the Store: it prints no path.
  $path = & { $ErrorActionPreference = 'Continue'; & $name -c 'import sys; print(sys.executable if sys.version_info >= (3, 11) else str())' 2>$null }
  if ($path -and (Test-Path "$path")) { $python = "$path" }
}
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$cpp = (Test-Path $vswhere) -and (& $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
$missing = @()
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { $missing += 'winget install Git.Git' }
if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) { $missing += 'winget install Rustlang.Rustup' }
if (-not $python) { $missing += 'winget install Python.Python.3.13' }
if (-not $cpp) { $missing += 'winget install Microsoft.VisualStudio.2022.BuildTools --override "--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"' }
if ($missing) {
  Write-Host "Something is missing. Run this, open a new terminal, and start the script again:`n"
  $missing | ForEach-Object { Write-Host "  $_" }
  exit 1
}

function Invoke-Checked([string]$What, [scriptblock]$Command) {
  # A program that writes to its error stream is not a failure in Windows PowerShell; its exit code tells.
  $ErrorActionPreference = 'Continue'
  & $Command
  if ($LASTEXITCODE) { Write-Host "$What stopped with exit code $LASTEXITCODE."; exit 1 }
}
function Get-Pinned([string]$Url, [string]$Sha256, [string]$To, [string]$Holds) {
  if (Test-Path "$To\$Holds") { return }
  $file = "$tools\download" + [IO.Path]::GetExtension($Url)
  Write-Host "Downloading $Url"
  Invoke-Checked 'The download' { curl.exe -fsSL --retry 5 --connect-timeout 20 -o $file $Url }
  if ((Get-FileHash $file -Algorithm SHA256).Hash -ne $Sha256) { throw "The file does not match its checksum: $Url" }
  New-Item -ItemType Directory -Force $To | Out-Null
  Invoke-Checked 'Unpacking' { tar.exe -xf $file -C $To }
  Remove-Item $file
  if (-not (Test-Path "$To\$Holds")) { throw "$Holds is not in $Url" }
}

# The FFmpeg of our own installer (tools\package\ffmpeg-windows.sh), from the page of the release.
if (-not $env:FFMPEG_DIR) {
  $sum, $name = (Get-Content tools\package\ffmpeg-windows.sha256 -Raw).Trim() -split '\s+'
  $folder = $name -replace '\.tar$', ''
  Get-Pinned "https://github.com/blackshrub/myPresenter/releases/download/v0.4.30/$name" $sum $tools "$folder\bin\avcodec-62.dll"
  $env:FFMPEG_DIR = "$tools\$folder"
}
if (-not $env:LIBCLANG_PATH) {
  $folder = 'libclang-18.1.1.data\platlib\clang\native'
  Get-Pinned 'https://files.pythonhosted.org/packages/0b/2d/3f480b1e1d31eb3d6de5e3ef641954e5c67430d5ac93b7fa7e07589576c7/libclang-18.1.1-py2.py3-none-win_amd64.whl' `
    '4dd2d3b82fab35e2bf9ca717d7b63ac990a3519c7e312f19fa8e86dcc712f7fb' "$tools\libclang" "$folder\libclang.dll"
  $env:LIBCLANG_PATH = "$tools\libclang\$folder"
}
$env:Path = "$env:FFMPEG_DIR\bin;$env:Path"

$core = "$repo\target\release\mypresenter.exe"
if ($Rebuild -or -not (Test-Path $core)) {
  Write-Host 'Building the engine (Rust)...'
  Invoke-Checked 'The build of the engine' { cargo build --locked --release --manifest-path core/Cargo.toml --target-dir target --bin mypresenter }
}
$web = "$repo\ui\build\web"
if ($Rebuild -or -not (Test-Path "$web\index.html")) {
  $sdk = Get-Content tools\package\flutter-sdk.json -Raw | ConvertFrom-Json
  $flutter = "$tools\flutter-$($sdk.version)"
  Get-Pinned "https://storage.googleapis.com/flutter_infra_release/releases/$($sdk.channel)/windows/flutter_windows_$($sdk.version)-$($sdk.channel).zip" `
    $sdk.windows_x64_sha256 $flutter 'flutter\bin\flutter.bat'
  $env:Path = "$flutter\flutter\bin;$env:Path"
  Write-Host 'Building the operator app (Flutter), and the engine for the browser...'
  Invoke-Checked 'The build of the engine for the browser' { cargo run --release --locked --manifest-path tools/scene/Cargo.toml --target-dir target }
  Push-Location ui
  Invoke-Checked 'Flutter' { flutter pub get --enforce-lockfile }
  Invoke-Checked 'The build of the operator app' { flutter build web --release --no-pub --wasm --no-web-resources-cdn --base-href / }
  Pop-Location
}
$venv = "$repo\target\demo\venv\Scripts\python.exe"
if (-not (Test-Path $venv)) {
  Invoke-Checked 'Python' { & $python -m venv target\demo\venv }
}
# A previous download may have stopped after creating the virtual environment.
$aiohttp = Get-Content gateway\requirements.txt | Where-Object { $_ -match '^aiohttp==' }
Invoke-Checked 'pip' { & $venv -m pip install -q --disable-pip-version-check $aiohttp }

$port = if ($env:PORT) { $env:PORT } else { '17950' }
if (-not $env:CORE_API) { $env:CORE_API = '127.0.0.1:4790' }
# As the installed app: Chinese, Thai and Hindi need the fonts of the computer.
$env:CORE_ARGS = "--system-fonts $env:CORE_ARGS"
$env:CORE = $core; $env:BIBLES = "$repo\data\bibles"; $env:PYTHONUTF8 = '1'
# A second launch must not remove the library of a running demo.
$run = "$repo\target\demo\$Lang-$([IO.Path]::GetRandomFileName())"
New-Item -ItemType Directory -Path $run | Out-Null
$gateway = Start-Process $venv -ArgumentList 'tools\qa\gateway.py', "`"$run`"", "`"$web`"", $port -NoNewWindow -PassThru `
  -RedirectStandardOutput "$run\gateway.log" -RedirectStandardError "$run\gateway-errors.log"
try {
  $ready = $false
  foreach ($i in 1..120) {
    $ready = [bool](Select-String -Quiet 'booth control connected' "$run\gateway.log")
    if ($ready -or $gateway.HasExited) { break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $ready) {
    Write-Host 'The engine did not start:'
    Get-Content "$run\gateway.log", "$run\gateway-errors.log", "$run\core.log" -Tail 5 -ErrorAction SilentlyContinue
    exit 1
  }
  Invoke-Checked 'Filling the sample service' { & $venv tools\demo\fill.py $Lang "ws://$env:CORE_API" }
  Write-Host "`nOpen http://127.0.0.1:$port in Chrome or Edge. Space shows the next slide on every screen, F12 switches between Live and Edit."
  Write-Host 'Ctrl+C stops the demo.'
  $gateway.WaitForExit()
} finally {
  # The engine ends by itself when the gateway is gone: its input closes.
  if (-not $gateway.HasExited) { Stop-Process -Id $gateway.Id -Force }
  # A supervised core can still have the database open while it shuts down.
  for ($i = 0; $i -lt 20 -and (Test-Path -LiteralPath $run); $i++) {
    Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $run) { Start-Sleep -Milliseconds 250 }
  }
}
