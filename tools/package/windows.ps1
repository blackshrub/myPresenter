# The same launcher, shortcuts, trust policy and update format for Setup and
# the install test's second version. Windows PowerShell 5.1, x64 Windows SDK.
function Build-PresenterExecutables {
  $ErrorActionPreference = 'Stop'
  $sdk = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots').KitsRoot10
  $rc = Get-ChildItem "$sdk\bin\10.*\x64\rc.exe" -File |
    Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
  if (!$rc) { throw 'Windows SDK resource compiler not found' }
  $include = "$sdk\Include\$($rc.Directory.Parent.Name)"
  $build = [int]$env:GITHUB_RUN_NUMBER
  $version = [version]($env:VERSION -replace '-.*$', '')
  if ($build -gt 65535 -or $env:VERSION -notmatch '^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$') { throw 'Invalid Windows version' }
  foreach ($image in 'mypresenter-start', 'mypresenter') {
    $kind = if ($image -eq 'mypresenter-start') { 'MP_SUPERVISOR' } else { 'MP_CORE' }
    # Embed the UI's actual multi-size ICO in the shortcut target, including
    # in Task Manager and Explorer. Link a fresh resource per product build.
    $base = "$env:RUNNER_TEMP\$image-$env:VERSION-$build"
    @(
      "#define $kind"
      ('#define FLUTTER_VERSION "' + $env:VERSION + '"')
      "#define FLUTTER_VERSION_MAJOR $($version.Major)"
      "#define FLUTTER_VERSION_MINOR $($version.Minor)"
      "#define FLUTTER_VERSION_PATCH $($version.Build)"
      "#define FLUTTER_VERSION_BUILD $build"
      '#include "Runner.rc"'
    ) | Set-Content -Encoding Ascii "$base.rc"
    Push-Location ui\windows\runner
    try {
      & $rc.FullName /nologo /I . /I "$include\um" /I "$include\shared" /fo "$base.res" "$base.rc"
      if ($LASTEXITCODE) { throw "Resource compiler failed for $image" }
    } finally { Pop-Location }
    if ($image -eq 'mypresenter') {
      $driver = "$env:RUNNER_TEMP\pgo.exe"
      rustc --edition 2024 tools/package/pgo.rs -o $driver
      if ($LASTEXITCODE) { throw 'Cannot build PGO driver' }
      $previous = $env:Path
      try {
        $env:Path = "$env:FFMPEG_DIR\bin;$previous"
        & $driver -C "link-arg=$base.res"
        if ($LASTEXITCODE) { throw 'Playback PGO failed' }
      } finally { $env:Path = $previous }
    } else {
      cargo rustc --locked --release --manifest-path core/Cargo.toml --bin $image -- -C "link-arg=$base.res"
    }
    if ($LASTEXITCODE) { throw "cargo rustc failed for $image" }
    $file = Get-Item "$env:CARGO_TARGET_DIR\release\$image.exe"
    if ($file.VersionInfo.OriginalFilename -ne "$image.exe" -or $file.VersionInfo.ProductVersion -ne $env:VERSION) {
      throw "Wrong embedded Windows resources for $image"
    }
  }
}

function Initialize-PresenterSigning {
  $ErrorActionPreference = 'Stop'
  cargo build --locked --release --manifest-path core/Cargo.toml --bin mypresenter-seal
  if ($LASTEXITCODE) { throw 'Cannot build the package signer' }
  $seal = "$env:CARGO_TARGET_DIR\release\mypresenter-seal.exe"
  if ($env:RELEASE -eq 'true') {
    if ($env:CHANNEL -eq 'stable' -and ($env:VERSION.Contains('-') -or
        $env:MYPRESENTER_UPDATE_FEED -cne 'https://mypresenter.gkbj.org/download/')) {
      throw 'Stable requires a stable version and the public download feed'
    }
    # In a staged release only the pinned public key reaches the booth.
    if ($env:STABLE_STAGE -eq 'true') {
      if ($env:CHANNEL -ne 'stable' -or $env:TEST -ne 'false' -or $env:PUBLISH -ne 'false' -or
          $env:STAGE_ONLY -ne 'true' -or $env:WEB_HERE -ne 'true') { throw 'Invalid stable staging mode' }
      $env:WINDOWS_UPDATE_KEY = ''
    } elseif (!$env:WINDOWS_UPDATE_KEY -or !(Test-Path -LiteralPath $env:WINDOWS_UPDATE_KEY -PathType Leaf)) {
      throw 'A release needs the persistent Windows update signing key'
    }
    if (($env:WEB_HERE -ne 'true' -or $env:PUBLISH -eq 'true') -and !$env:MYPRESENTER_UPDATE_FEED) {
      throw 'Distribution requires the update feed'
    }
    # Authenticode establishes publisher identity for Windows. Ed25519 is
    # mandatory for updates even when no Windows certificate is configured.
    if ($env:WINDOWS_SIGN_THUMBPRINT) {
      if ($env:WINDOWS_SIGN_THUMBPRINT -notmatch '^[0-9a-f]{40}$') { throw 'Invalid signing fingerprint' }
      $cert = Get-Item "Cert:\CurrentUser\My\$env:WINDOWS_SIGN_THUMBPRINT"
      if (!$cert.HasPrivateKey -or !$cert.Verify() -or $cert.NotAfter -le (Get-Date)) { throw 'No valid signing certificate' }
      if ($cert.NotAfter -lt (Get-Date).AddDays(90)) { Write-Host '::warning::Renew Windows signing certificate within 90 days' }
    } else {
      Write-Host '::warning::Windows may show Unknown publisher or block this installer. Updates require Ed25519.'
    }
  } else {
    # One key for the two test versions. Never publish or reuse it.
    $env:WINDOWS_SIGN_THUMBPRINT = ''
    $env:MYPRESENTER_UPDATE_FEED = ''
    $env:WINDOWS_UPDATE_KEY = "$env:RUNNER_TEMP\test-update-$env:GITHUB_RUN_ID-$env:GITHUB_RUN_ATTEMPT.key"
    & $seal create $env:WINDOWS_UPDATE_KEY
    if ($LASTEXITCODE) { throw 'Cannot create temporary signing key' }
  }
  if ($env:STABLE_STAGE -eq 'true') {
    if ($env:RELEASE -ne 'true') { throw 'Only the stable release can use external signing' }
    $env:MYPRESENTER_WINDOWS_UPDATE_PUB = (Get-Content "$PSScriptRoot\update-key-fingerprints.json" -Raw | ConvertFrom-Json).public.windows
  } else {
    $env:MYPRESENTER_WINDOWS_UPDATE_PUB = & $seal public $env:WINDOWS_UPDATE_KEY
  }
  if ($LASTEXITCODE -or $env:MYPRESENTER_WINDOWS_UPDATE_PUB -notmatch '^[A-Za-z0-9+/]{43}=$') { throw 'Invalid signing key' }
  if ($env:RELEASE -eq 'true' -and $env:CHANNEL -eq 'stable') {
    $pins = Get-Content "$PSScriptRoot\update-key-fingerprints.json" -Raw | ConvertFrom-Json
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
      $public = [Convert]::FromBase64String($env:MYPRESENTER_WINDOWS_UPDATE_PUB)
      $fingerprint = [BitConverter]::ToString($hash.ComputeHash($public)).Replace('-', '')
      if ($fingerprint -ne $pins.windows) { throw 'Unrecognized Windows update key' }
    } finally { $hash.Dispose() }
  }
  "WINDOWS_UPDATE_KEY=$env:WINDOWS_UPDATE_KEY", "WINDOWS_SIGN_THUMBPRINT=$env:WINDOWS_SIGN_THUMBPRINT",
    "MYPRESENTER_WINDOWS_UPDATE_PUB=$env:MYPRESENTER_WINDOWS_UPDATE_PUB" | Add-Content $env:GITHUB_ENV
}

function Assert-PresenterSignature([string]$File) {
  $signature = Get-AuthenticodeSignature -LiteralPath $File
  if ($signature.Status -ne 'Valid' -or !$signature.TimeStamperCertificate -or
      $signature.SignerCertificate.Thumbprint -ne $env:WINDOWS_SIGN_THUMBPRINT) {
    throw "Missing or unexpected timestamped Authenticode signature on $(Split-Path $File -Leaf)"
  }
}

# --delta None: a rebuilt package never has the signed SHA-256 (docs/install/README.md, Updates download only what changed).
function New-PresenterPackage([string]$Version, [string]$Directory) {
  $ErrorActionPreference = 'Stop'
  $options = @(
    'pack', '--packId', 'myPresenter.App', '--packVersion', $Version,
    '--packTitle', 'myPresenter', '--packAuthors', 'GKBJ Taman Kencana',
    '--packDir', "$env:RUNNER_TEMP\app", '--mainExe', 'mypresenter-start.exe',
    '--runtime', 'win-x64', '--channel', $env:CHANNEL, '--delta', 'None',
    '--shortcuts', 'Desktop,StartMenuRoot', '--aumid', 'velopack.myPresenter.App',
    '--icon', 'ui\windows\runner\resources\app_icon.ico',
    '--splashImage', 'tools\package\art\cue.gif', '--splashProgressColor', '#D9DADD', '-o', $Directory
  )
  if ($env:WINDOWS_SIGN_THUMBPRINT) {
    if ($env:WINDOWS_SIGN_THUMBPRINT -notmatch '^[0-9a-f]{40}$') { throw 'Invalid signing fingerprint' }
    $options += @('--signParams', "/sha1 $env:WINDOWS_SIGN_THUMBPRINT /fd SHA256 /tr http://timestamp.digicert.com /td SHA256")
  }
  & "$env:DOTNET_ROOT\dotnet.exe" $env:VPK @options
  if ($LASTEXITCODE) { throw "vpk pack failed for $Version" }
  $package = "$Directory\myPresenter.App-$Version-$env:CHANNEL-full.nupkg"
  if ($env:WINDOWS_SIGN_THUMBPRINT) {
    Assert-PresenterSignature "$Directory\myPresenter.App-$env:CHANNEL-Setup.exe"
    $inspect = Join-Path $env:RUNNER_TEMP ([guid]::NewGuid().ToString())
    New-Item -ItemType Directory -Path $inspect | Out-Null
    try {
      tar.exe -xf $package -C $inspect
      if ($LASTEXITCODE) { throw 'Cannot inspect Windows payload' }
      foreach ($exe in 'mypresenter-start.exe', 'mypresenter.exe', 'mypresenter_ui.exe', 'myPresenter_ExecutionStub.exe', 'Squirrel.exe') {
        $file = @(Get-ChildItem $inspect -File -Recurse -Filter $exe)
        if ($file.Count -ne 1) { throw "Missing or duplicate $exe" }
        Assert-PresenterSignature $file[0].FullName
      }
    } finally { Remove-Item -LiteralPath $inspect -Recurse -Force }
  }
  if ($env:STABLE_STAGE -eq 'true') { return }
  & "$env:CARGO_TARGET_DIR\release\mypresenter-seal.exe" sign $env:WINDOWS_UPDATE_KEY $package
  if ($LASTEXITCODE -or (Get-Item "$package.sig").Length -ne 64) { throw 'Update signing failed' }
}

function Get-PresenterMacFiles {
  $channel = "osx-universal-$env:CHANNEL"
  $name = "org.gkbj.mypresenter-$env:VERSION-$channel-full.nupkg"
  'myPresenter.pkg', $name, "$name.sig", "releases.$channel.json"
}

function Assert-PresenterUpdate([string]$Directory, [string]$Id, [string]$Channel, [switch]$PendingSignature) {
  $ErrorActionPreference = 'Stop'
  $name = "$Id-$env:VERSION-$Channel-full.nupkg"
  $index = Get-Content -LiteralPath "$Directory\releases.$Channel.json" -Raw | ConvertFrom-Json
  $current = @($index.Assets | Where-Object { $_.Version -ceq $env:VERSION })
  $package = Get-Item -LiteralPath "$Directory\$name"
  if ($current.Count -ne 1 -or $current[0].Type -cne 'Full' -or $current[0].PackageId -cne $Id -or
      $current[0].FileName -cne $name -or $current[0].Size -ne $package.Length -or
      $current[0].SHA256 -ne (Get-FileHash -LiteralPath $package.FullName -Algorithm SHA256).Hash -or
      (!$PendingSignature -and (Get-Item -LiteralPath "$Directory\$name.sig").Length -ne 64)) {
    throw "Invalid full package or update index for $Channel"
  }
}

function Assert-MacArtifact([string]$Directory, [string]$Commit, [string]$Contract) {
  $ErrorActionPreference = 'Stop'
  $manifest = @(
    "commit $Commit"
    "version $env:VERSION"
    "channel osx-universal-$env:CHANNEL"
    'distribution 1'
    'architectures arm64 x86_64'
    Get-Content api\src\lib.rs | Where-Object { $_ -cmatch '^pub const PROTOCOL_' }
    "$Contract  api/proto/mypresenter/api/v1/api.proto"
    foreach ($file in Get-PresenterMacFiles) {
      $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath "$Directory\$file").Hash.ToLowerInvariant()
      "$hash  ./$file"
    }
  )
  $actual = Get-Content -LiteralPath "$Directory\manifest.txt"
  if (($actual -join "`n") -cne ($manifest -join "`n")) {
    throw 'Mac build, release identity, contract or file hashes do not match'
  }
  Assert-PresenterUpdate $Directory 'org.gkbj.mypresenter' "osx-universal-$env:CHANNEL"
}

function Assert-OperatorAway {
  # A signed-in user can have the backup tray running with no booth UI.
  $sync = "$env:LOCALAPPDATA\myPresenter.App\current\mypresenter-start.exe"
  $presenter = Get-CimInstance Win32_Process -Filter "Name='mypresenter.exe' OR Name='mypresenter-start.exe' OR Name='mypresenter_ui.exe'"
  if ($presenter | Where-Object { $_.ExecutablePath -ne $sync -or $_.CommandLine -notmatch '\s--sync\s*$' }) {
    throw 'The operator is using myPresenter.'
  }
}

# Web and Rust share no files, so they compile side by side in one job.
function Start-PresenterWeb {
  $ErrorActionPreference = 'Stop'
  Assert-OperatorAway # at once, not after minutes of compiling Rust
  $env:MP_PRODUCT_VERSION = $env:VERSION
  $log = "$env:RUNNER_TEMP\web-build.log"
  $process = Start-Process powershell.exe -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError "$log.err" `
    -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', 'tools\package\web-windows.ps1'
  $null = $process.Handle # without it Windows PowerShell loses the exit code
  return $process
}

function Complete-PresenterWeb($Process) {
  $ErrorActionPreference = 'Stop'
  $Process.WaitForExit()
  Get-Content "$env:RUNNER_TEMP\web-build.log", "$env:RUNNER_TEMP\web-build.log.err" | Out-Host
  if ($Process.ExitCode -ne 0) { throw "The Web build exited with $($Process.ExitCode)" }
  New-Item -ItemType Directory -Path $env:BOOTH_PAIR | Out-Null
  tar.exe -a -cf "$env:BOOTH_PAIR\web.zip" -C ui\build\web .
  if ($LASTEXITCODE) { throw 'Could not stage the Web app' }
  Set-PresenterEnv BOOTH_WEB_SHA256 (Get-FileHash "$env:BOOTH_PAIR\web.zip" -Algorithm SHA256).Hash
}

function Get-PresenterWebBuild {
  $ErrorActionPreference = 'Stop'
  $dir = "$env:RUNNER_TEMP\paired-web-$env:GITHUB_RUN_ID"
  $web = Get-Content -LiteralPath "$dir\build-info.json" -Raw | ConvertFrom-Json
  $commit = Get-PresenterCommit
  if ($commit -cne $env:GITHUB_SHA -or $commit -cne $web.commit -or $web.version -cne $env:VERSION) {
    throw 'Web and desktop must use the same source commit and version'
  }
  $contract = (Get-FileHash api\proto\mypresenter\api\v1\api.proto -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($web.contract_sha256 -cne $contract) { throw 'Different Web API contract' }
  $api = Get-Content api\src\lib.rs -Raw
  foreach ($part in 'major', 'minor') {
    $expected = [regex]::Match($api, "PROTOCOL_$($part.ToUpperInvariant()): u32 = (\d+);")
    if (!$expected.Success -or $web.protocol.$part -ne [int]$expected.Groups[1].Value) {
      throw "Different Web API $part version"
    }
  }
  foreach ($file in 'index.html', 'flutter_bootstrap.js', 'main.dart.wasm', 'main.dart.mjs', 'main.dart.js') {
    if (!(Test-Path -LiteralPath "$dir\$file" -PathType Leaf)) { throw "Missing Web build file $file" }
  }
  return $web
}

function Complete-PresenterRelease {
  $ErrorActionPreference = 'Stop'
  $dir = "$env:RUNNER_TEMP\artifact"
  $web = Get-PresenterWebBuild
  $targets = @('windows', 'web')
  $pending = $env:STABLE_STAGE -eq 'true'
  Assert-PresenterUpdate $dir 'myPresenter.App' $env:CHANNEL -PendingSignature:$pending
  if ($env:WINDOWS_SIGN_THUMBPRINT) { Assert-PresenterSignature "$dir\myPresenter_app.exe" }
  if ($env:MAC_ACTIVE -eq 'true' -and !$pending) {
    $mac = "$env:RUNNER_TEMP\paired-macos"
    Assert-MacArtifact $mac $web.commit $web.contract_sha256
    foreach ($file in Get-PresenterMacFiles) { Copy-Item -LiteralPath "$mac\$file" -Destination $dir }
    $targets += 'macos'
  }
  $ok = !$pending -and $env:RELEASE -eq 'true' -and $env:TEST -eq 'true' -and !$env:BOOTH_WEB_SHA256 -and
    $env:MYPRESENTER_WINDOWS_UPDATE_PUB -match '^[A-Za-z0-9+/]{43}=$' -and $env:GITHUB_EVENT_NAME -eq 'workflow_dispatch' -and
    $env:GITHUB_REF -ceq 'refs/heads/main' -and $env:WEB_ARTIFACT_ID -match '^\d+$'
  if (!$ok -and $env:PUBLISH -eq 'true') { throw 'Incomplete release checks' }
  $files = [ordered]@{}
  foreach ($file in Get-ChildItem $dir -File | Sort-Object Name) {
    if ($file.Name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { throw 'Unexpected artifact name' }
    $files[$file.Name] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  }
  if (!$files['myPresenter_app.exe']) { throw 'Missing Windows installer' }
  $webRoot = "$env:RUNNER_TEMP\paired-web-$env:GITHUB_RUN_ID"
  $webFiles = [ordered]@{}
  foreach ($file in Get-ChildItem -LiteralPath $webRoot -File -Recurse -Force) {
    $path = $file.FullName.Substring($webRoot.Length + 1).Replace('\', '/')
    $webFiles[$path] = (Get-FileHash -Algorithm SHA256 -LiteralPath $file.FullName).Hash.ToLowerInvariant()
  }
  [ordered]@{
    distributable = $ok
    pending_signatures = $pending
    version = $web.version
    channel = $env:CHANNEL
    commit = $web.commit
    protocol = $web.protocol
    contract_sha256 = $web.contract_sha256
    windows_update_public_key = $env:MYPRESENTER_WINDOWS_UPDATE_PUB
    windows_authenticode = [bool]$env:WINDOWS_SIGN_THUMBPRINT
    web_sha256 = $webFiles
    targets = $targets
    sha256 = $files
  } | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 "$dir\release-check.json"
  @(
    "## myPresenter $env:VERSION ($env:CHANNEL)"
    "Targets checked: $($targets -join ', ')"
    "Commit $($web.commit) | API $($web.protocol.major).$($web.protocol.minor)"
    "Contract SHA-256 $($web.contract_sha256)"
    "Windows installation and update tested: $env:TEST. Distributable: $ok"
    "Windows Authenticode: $([bool]$env:WINDOWS_SIGN_THUMBPRINT). In-app updates: Ed25519"
  ) | Out-File -Append -Encoding utf8 $env:GITHUB_STEP_SUMMARY
}

# The source commit: a git checkout knows it; the Windows VM gets a git archive with COMMIT beside it (vm-build.sh).
function Get-PresenterCommit {
  $top = Resolve-Path "$PSScriptRoot\..\.."
  if (Test-Path -LiteralPath "$top\.git") { $commit = (git -C $top rev-parse HEAD).Trim() } else { $commit = (Get-Content -LiteralPath "$top\COMMIT" -Raw).Trim() }
  if ($commit -cnotmatch '^[0-9a-f]{40}$') { throw 'Unknown source commit' }
  return $commit
}

# A value for this process and, under Actions, for the job's later steps.
function Set-PresenterEnv([string]$Name, [string]$Value) {
  Set-Item "env:$Name" $Value
  if ($env:GITHUB_ENV) { "$Name=$Value" | Add-Content $env:GITHUB_ENV }
}

# Our own FFmpeg build (tools/package/ffmpeg-windows.sh); returns its folder. vm-build.sh puts the archive in
# $env:DEPS. Unpacked again on every run, so the installer carries the files of the pinned SHA-256.
function Get-PresenterFFmpeg {
  $ErrorActionPreference = 'Stop'
  $want, $file = (Get-Content -LiteralPath "$PSScriptRoot\ffmpeg-windows.sha256" -Raw).Trim() -split '\s+'
  $tar = "$env:DEPS\$file"
  if (-not (Test-Path $tar) -or (Get-FileHash $tar -Algorithm SHA256).Hash -ne $want) { throw "FFmpeg archive missing or different: $tar" }
  $ff = "$env:DEPS\$([IO.Path]::GetFileNameWithoutExtension($file))"
  Remove-Item -LiteralPath $ff -Recurse -Force -ErrorAction SilentlyContinue
  tar.exe -xf $tar -C $env:DEPS
  if ($LASTEXITCODE -or -not (Test-Path "$ff\bin\avcodec-62.dll")) { throw "FFmpeg not found in $ff after unpacking" }
  $ff
}

# Verify and unpack in this run's temp directory. Only a complete extraction can become a cached tool.
function Get-PresenterPackTool([string]$Name, [string]$Url, [string]$Sha256) {
  $ErrorActionPreference = 'Stop'
  $dest = "$env:DEPS\$Name"
  if (-not (Test-Path $dest)) {
    $temp = "$env:RUNNER_TEMP\$Name"
    curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o "$temp.zip" $Url
    if ($LASTEXITCODE -or (Get-FileHash "$temp.zip" -Algorithm SHA256).Hash -ne $Sha256) { throw "Could not verify $Name" }
    Expand-Archive "$temp.zip" -DestinationPath $temp
    Move-Item $temp $dest
    Remove-Item "$temp.zip"
  }
  $dest
}

# The upstream Windows download is an NSIS installer. Extract just the DLL
# and notices with private, verified tools. Never install either product.
function Get-PresenterTurboJpeg {
  $ErrorActionPreference = 'Stop'
  $dest = "$env:DEPS\libjpeg-turbo-3.2.2"
  if (-not (Test-Path "$dest\bin\turbojpeg.dll")) {
    $tmp = "$env:RUNNER_TEMP\turbojpeg-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
      function Get-CheckedFile([string]$Name, [string]$Url, [string]$Hash) {
        curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o "$tmp\$Name" $Url
        if ($LASTEXITCODE -or (Get-FileHash "$tmp\$Name" -Algorithm SHA256).Hash -ne $Hash) { throw "Could not verify $Name" }
      }
      $tools = 'https://github.com/ip7z/7zip/releases/download/26.06'
      Get-CheckedFile '7zr.exe' "$tools/7zr.exe" 'e80db2dad715a6c5adabe292d31ed54e11f4e9b99ca349827b50573b175891bc'
      Get-CheckedFile '7zip.exe' "$tools/7z2606-x64.exe" '9b697f65ecc2d9b0152f5ee96d72dde522a7827690349d9307935dacf40f42ec'
      Get-CheckedFile 'jpeg.exe' 'https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.2/libjpeg-turbo-3.2.2-vc-x64.exe' '840e57bcadd672694fdd7e5c1dee92b46a388a5c07d86cdd7189353ed1f4d702'
      & "$tmp\7zr.exe" x "$tmp\7zip.exe" "-o$tmp" 7z.exe 7z.dll | Out-Null
      if ($LASTEXITCODE) { throw 'Failed to extract 7-Zip' }
      & "$tmp\7z.exe" x "$tmp\jpeg.exe" "-o$tmp\jpeg" 'bin\turbojpeg.dll' 'doc\LICENSE.md' 'doc\README.ijg' | Out-Null
      if ($LASTEXITCODE) { throw 'Failed to extract TurboJPEG' }
      Move-Item "$tmp\jpeg" $dest
    } finally {
      Remove-Item $tmp -Recurse -Force
    }
  }
  if ((Get-FileHash "$dest\bin\turbojpeg.dll" -Algorithm SHA256).Hash -ne '37abadc03671f400b2b53eb8b9c3284b3354facf158169731ef19daa9ebdbc06') { throw 'TurboJPEG DLL checksum mismatch' }
  $dest
}

# Our FFmpeg, libclang, pdfium, the .NET runtime and vpk on drive D, copied or downloaded once and checked.
function Install-PresenterTools {
  $ErrorActionPreference = 'Stop'
  New-Item -ItemType Directory -Force $env:DEPS | Out-Null
  $ff = Get-PresenterFFmpeg
  $lc = "$env:DEPS\libclang\libclang-18.1.1.data\platlib\clang\native" # same wheel as render-check
  if (-not (Test-Path "$lc\libclang.dll")) {
    $whl = "$env:DEPS\libclang.zip"
    curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o $whl 'https://files.pythonhosted.org/packages/0b/2d/3f480b1e1d31eb3d6de5e3ef641954e5c67430d5ac93b7fa7e07589576c7/libclang-18.1.1-py2.py3-none-win_amd64.whl'
    if ((Get-FileHash $whl -Algorithm SHA256).Hash -ne '4dd2d3b82fab35e2bf9ca717d7b63ac990a3519c7e312f19fa8e86dcc712f7fb') { throw 'libclang checksum mismatch' }
    Expand-Archive $whl -DestinationPath "$env:DEPS\libclang" -Force; Remove-Item $whl
  }
  # pdfium for PDF import (core/src/import.rs on branch pptx looks for pdfium.dll beside the program);
  # the same pinned build as pptx-bench
  $pdfium = "$env:DEPS\pdfium-8206"
  if (-not (Test-Path "$pdfium\bin\pdfium.dll")) {
    New-Item -ItemType Directory -Force $pdfium | Out-Null
    $tgz = "$pdfium\pdfium.tgz"
    curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o $tgz 'https://github.com/bblanchon/pdfium-binaries/releases/download/chromium/8206/pdfium-win-x64.tgz'
    if ((Get-FileHash $tgz -Algorithm SHA256).Hash -ne '6B24B1D1247E2471EF90042546EC8500BFFC3D6948B03C367BC148E87DD45489') { throw 'pdfium checksum mismatch' }
    tar.exe -xf $tgz -C $pdfium; Remove-Item $tgz
  }
  Set-PresenterEnv PDFIUM_DIR "$pdfium"
  Set-PresenterEnv TURBOJPEG_DIR (Get-PresenterTurboJpeg)
  # yt-dlp downloads the YouTube songs of segment music (core/src/music.rs), the version in
  # tools/package/yt-dlp.txt; QuickJS runs YouTube's JavaScript for it when a song needs that.
  $pin = @{}; Get-Content tools\package\yt-dlp.txt | Where-Object { $_ -notmatch '^#' } | ForEach-Object { $k, $v = $_ -split ' ', 2; $pin[$k] = $v }
  $ytdlp = "$env:DEPS\yt-dlp-$($pin.version)"
  if (-not (Test-Path "$ytdlp\yt-dlp.exe")) {
    New-Item -ItemType Directory -Force $ytdlp | Out-Null
    curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o "$ytdlp\yt-dlp.download" "https://github.com/yt-dlp/yt-dlp/releases/download/$($pin.version)/yt-dlp.exe"
    if ((Get-FileHash "$ytdlp\yt-dlp.download" -Algorithm SHA256).Hash -ne $pin['yt-dlp.exe']) { throw 'yt-dlp checksum mismatch' }
    Move-Item "$ytdlp\yt-dlp.download" "$ytdlp\yt-dlp.exe"
  }
  $qjs = "$env:DEPS\quickjs-ng-0.18.0"
  if (-not (Test-Path "$qjs\qjs.exe")) {
    New-Item -ItemType Directory -Force $qjs | Out-Null
    curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o "$qjs\qjs.download" 'https://github.com/quickjs-ng/quickjs/releases/download/v0.18.0/qjs-windows-x86_64.exe'
    if ((Get-FileHash "$qjs\qjs.download" -Algorithm SHA256).Hash -ne 'FF03398D74EA6E6BD3A8E58058F7003225ABCAC229D7D57775B7AAAE812A49C7') { throw 'QuickJS checksum mismatch' }
    Move-Item "$qjs\qjs.download" "$qjs\qjs.exe"
  }
  Set-PresenterEnv YTDLP_DIR "$ytdlp"
  Set-PresenterEnv YTDLP_VERSION "$($pin.version)"
  Set-PresenterEnv QJS_DIR "$qjs"
  # Use the same .NET 10 CLI as macos/dependencies.sh. Both tools stay on the build machine.
  $dotnet = Get-PresenterPackTool 'dotnet-runtime-10.0.16' 'https://builds.dotnet.microsoft.com/dotnet/Runtime/10.0.16/dotnet-runtime-10.0.16-win-x64.zip' 'd1259eddbd6dcbceee3ec848373bbd22dffc49961807fea1912e2da29ce61e74'
  $vpk = Get-PresenterPackTool "vpk-net10-$env:VPK_VERSION" "https://api.nuget.org/v3-flatcontainer/vpk/$env:VPK_VERSION/vpk.$env:VPK_VERSION.nupkg" 'ac9be73846d9a7a76483f8684abd1503cd50703b992727429dcdc045589c5e08'
  Set-PresenterEnv FFMPEG_DIR "$ff"
  Set-PresenterEnv LIBCLANG_PATH "$lc"
  Set-PresenterEnv DOTNET_ROOT "$dotnet"
  Set-PresenterEnv DOTNET_CLI_TELEMETRY_OPTOUT "1"
  Set-PresenterEnv VPK "$vpk\tools\net10.0\any\vpk.dll"
}

# The installed program folder in $env:RUNNER_TEMP\app: UI, core, supervisor, FFmpeg, NDI, pdfium, VC++ runtime, data and licences.
function New-PresenterAppFolder {
  $ErrorActionPreference = 'Stop'
  $app = "$env:RUNNER_TEMP\app"
  Remove-Item -Recurse -Force $app -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force "$app\licenses" | Out-Null
  Copy-Item LICENSE, LICENSE-EXCEPTION.md, NOTICE "$app\licenses"
  Copy-Item -Recurse ui\build\windows\x64\runner\Release\* $app # mypresenter_ui.exe, flutter_windows.dll, plugins, data\
  'mypresenter.exe', 'mypresenter-start.exe' | ForEach-Object { Copy-Item "$env:CARGO_TARGET_DIR\release\$_" $app }
  Copy-Item "$env:FFMPEG_DIR\bin\*.dll" $app # the DLLs only; ffmpeg.exe, ffplay.exe and ffprobe.exe stay out
  # The core looks for the Bibles and the spelling data beside the program.
  Copy-Item -Recurse data\bibles "$app\bibles"
  Copy-Item -Recurse data\spelling "$app\spelling"
  # The objects of the lyric backgrounds stay in the installer (owner, 22 Dec 2026): renderer/src/background.rs reads them here.
  Copy-Item -Recurse assets\backgrounds\objects "$app\backgrounds"
  $pictures = { param($dir) Get-ChildItem $dir -File -Recurse | ForEach-Object { "$($_.Name) $((Get-FileHash $_.FullName -Algorithm SHA256).Hash)" } }
  if (((& $pictures "$app\backgrounds") -join "`n") -cne ((& $pictures 'assets\backgrounds\objects') -join "`n")) { throw 'The lyric backgrounds are incomplete' }
  Copy-Item "$env:PDFIUM_DIR\bin\pdfium.dll" $app
  Copy-Item "$env:TURBOJPEG_DIR\bin\turbojpeg.dll" $app
  Copy-Item -Recurse "$env:TURBOJPEG_DIR\doc" "$app\licenses\libjpeg-turbo"
  'libjpeg-turbo 3.2.2. This software is based in part on the work of the Independent JPEG Group.' | Set-Content "$app\licenses\libjpeg-turbo\NOTICE.txt"
  Copy-Item "$env:YTDLP_DIR\yt-dlp.exe" $app
  "yt-dlp $env:YTDLP_VERSION from https://github.com/yt-dlp/yt-dlp/releases, released into the public domain (The Unlicense)." | Set-Content "$app\licenses\yt-dlp.txt"
  Copy-Item "$env:QJS_DIR\qjs.exe" $app
  'QuickJS-ng 0.18.0 from https://github.com/quickjs-ng/quickjs, MIT License. Copyright (c) 2017-2026 Fabrice Bellard, 2017-2024 Charlie Gordon, 2023-2026 Ben Noordhuis and other contributors.' | Set-Content "$app\licenses\quickjs-ng.txt"
  Get-ChildItem $env:PDFIUM_DIR -File | Where-Object { $_.Name -match '^(LICENSE|VERSION)' } | ForEach-Object { Copy-Item $_.FullName "$app\licenses\pdfium-$($_.Name)" }
  Copy-Item -Recurse "$env:PDFIUM_DIR\licenses" "$app\licenses\pdfium"
  # NDI's advice: the DLL in the application's own folder, never in the system path (decision 8).
  # It comes from the NDI 6 runtime on this PC, the same file as the SDK's Bin\x64.
  $ndi = [Environment]::GetEnvironmentVariable('NDI_RUNTIME_DIR_V6', 'Machine'), [Environment]::GetEnvironmentVariable('NDI_RUNTIME_DIR_V6', 'User'), $env:NDI_RUNTIME_DIR_V6 |
    Where-Object { $_ } | Select-Object -First 1
  if (-not $ndi -or -not (Test-Path "$ndi\Processing.NDI.Lib.x64.dll")) { throw "NDI 6 runtime not found (NDI_RUNTIME_DIR_V6 = '$ndi')" }
  # Owner, 18 Dec 2026: ship NDI 6.4. The installer carries the build machine's runtime, so every machine needs 6.4.
  $ndiVersion = [version](Get-Item "$ndi\Processing.NDI.Lib.x64.dll").VersionInfo.FileVersion
  if ($ndiVersion.Major -ne 6 -or $ndiVersion.Minor -ne 4) { throw "NDI runtime $ndiVersion on this machine; install NDI 6 Runtime 6.4 (https://ndi.link/NDIRedistV6)" }
  Copy-Item "$ndi\Processing.NDI.Lib.x64.dll" $app
  # the SDK licence: its third-party notices travel with the DLL; our notice and the section 3d terms
  # (the runtime's copy when it has one; else the NDI 6.4 SDK's, kept in assets\licenses)
  $notices = @("$ndi\Processing.NDI.Lib.Licenses.txt", 'assets\licenses\NDI-SDK-6-third-party-licenses.txt') | Where-Object { Test-Path $_ } | Select-Object -First 1
  Copy-Item $notices "$app\licenses\NDI-Processing.NDI.Lib.Licenses.txt"
  "NDI third-party notices from $notices"
  (Get-Content assets\licenses\NDI.txt) + "", "Processing.NDI.Lib.x64.dll version $((Get-Item "$ndi\Processing.NDI.Lib.x64.dll").VersionInfo.FileVersion), from the NDI 6 runtime." | Set-Content "$app\licenses\NDI.txt"
  # Visual C++ runtime next to the exes (Flutter's documented app-local option; the Rust core uses it too),
  # so a per-user install needs no admin for vc_redist
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  $crt = & $vswhere -latest -products * -find 'VC\Redist\MSVC\**\vcruntime140.dll' |
    Where-Object { $_ -match '\\x64\\Microsoft\.VC14\d\.CRT\\' -and $_ -notmatch 'onecore' } | Select-Object -Last 1 | Split-Path
  if (-not $crt) { throw 'Visual C++ redistributable folder not found (VS Build Tools)' }
  'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll' | ForEach-Object { Copy-Item "$crt\$_" $app }
  Copy-Item "$env:FFMPEG_DIR\LICENSE.txt" "$app\licenses\FFmpeg-LICENSE.txt"
  Copy-Item -Recurse "$env:FFMPEG_DIR\licenses" "$app\licenses\FFmpeg" # dav1d, soxr, zlib, bzip2 and the NVIDIA headers inside the DLLs
  Copy-Item "$env:FFMPEG_DIR\build.sh" "$app\licenses\FFmpeg-build.txt"
  'FFmpeg 8.1.4 (commit 22b33bc196) LGPL shared libraries. FFmpeg-build.txt builds them and names every source with its address and SHA-256.' | Set-Content "$app\licenses\FFmpeg-SOURCE.txt"
  & "$env:FFMPEG_DIR\bin\ffprobe.exe" -hide_banner -buildconf | Set-Content "$app\licenses\FFmpeg-CONFIGURE.txt" # FFmpeg's checklist asks for it
  Copy-Item "assets\fonts\OFL.txt" "$app\licenses\NotoSans.txt"
  # The fonts myPresenter brings ship inside the Flutter assets; the core reads them from there.
  Get-ChildItem "ui\assets\fonts\curated\OFL-*.txt" | ForEach-Object { Copy-Item $_.FullName "$app\licenses\$($_.Name.Substring(4))" }
  $missing = 'mypresenter.exe', 'mypresenter-start.exe', 'mypresenter_ui.exe', 'flutter_windows.dll', 'data\app.so', 'avcodec-62.dll', 'avdevice-62.dll', 'avformat-62.dll', 'avutil-60.dll', 'swresample-6.dll', 'swscale-9.dll', 'licenses\FFmpeg-CONFIGURE.txt', 'vcruntime140.dll', 'Processing.NDI.Lib.x64.dll', 'pdfium.dll', 'turbojpeg.dll', 'licenses\libjpeg-turbo\LICENSE.md', 'yt-dlp.exe', 'qjs.exe', 'bibles\KJV.json', 'spelling\house.json', 'data\flutter_assets\assets\fonts\curated\fonts.json' | Where-Object { -not (Test-Path "$app\$_") }
  if ($missing) { throw "missing in the app folder: $missing" }
  $files = Get-ChildItem $app -Recurse -File
  $mb = { param($match) '{0:N1} MB' -f (($files | Where-Object $match | Measure-Object Length -Sum).Sum / 1MB) }
  "core $(& $mb { $_.Name -eq 'mypresenter.exe' }), supervisor $(& $mb { $_.Name -eq 'mypresenter-start.exe' })"
  "operator UI (exe, flutter_windows.dll, plugins, data\) $(& $mb { $_.FullName -like "$app\data\*" -or $_.Name -in 'mypresenter_ui.exe', 'flutter_windows.dll' -or $_.Name -like '*plugin*.dll' })"
  "FFmpeg DLLs $(& $mb { $_.Name -match '^(av|sw|postproc)' }), NDI $(& $mb { $_.Name -like 'Processing.NDI*' }), pdfium $(& $mb { $_.Name -eq 'pdfium.dll' }), Bibles $(& $mb { $_.FullName -like "$app\bibles\*" }), spelling $(& $mb { $_.FullName -like "$app\spelling\*" }), lyric backgrounds $(& $mb { $_.FullName -like "$app\backgrounds\*" })"
  $files | Measure-Object Length -Sum | ForEach-Object { 'app folder: {0} files, {1:N0} MB' -f $_.Count, ($_.Sum / 1MB) }
}

function Assert-PresenterAppImports {
  $ErrorActionPreference = 'Stop'
  # Owner: installing brings everything; nothing else to install. dumpbin lists each exe's and DLL's
  # imports (delay-loaded ones too); each must be in the folder, a Windows API set, or a DLL in System32
  # that Windows itself ships. The VC++ runtime, GPU drivers, NDI, pdfium and FFmpeg never count as
  # Windows, even when this PC has them installed. DLLs loaded by path at run time (NDI, pdfium) are in
  # the folder already; vulkan-1.dll comes with a GPU driver, and without it wgpu uses DirectX 12.
  $app = "$env:RUNNER_TEMP\app"
  $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  $dumpbin = & $vswhere -latest -products * -find 'VC\Tools\MSVC\**\bin\Hostx64\x64\dumpbin.exe' | Select-Object -Last 1
  if (-not $dumpbin) { throw 'dumpbin not found (VS Build Tools)' }
  $files = Get-ChildItem $app -Recurse -File -Include *.dll, *.exe
  $here = @{}; $files | ForEach-Object { $here[$_.Name.ToLower()] = $true }
  $notWindows = '^((msvcp|vcruntime|concrt|vccorlib|mfc|vcomp|msvcr)\d|ucrtbased|vulkan-1|dxcompiler|dxil|nvcuda|nvcuvid|nvencodeapi|processing\.ndi|pdfium|avcodec|avformat|avutil|avfilter|avdevice|swscale|swresample|postproc|libwinpthread|libgcc|libstdc)'
  $windows = @{}; $missing = @()
  foreach ($f in $files) {
    $deps = & $dumpbin /nologo /dependents $f.FullName | Where-Object { $_ -match '^\s+(\S+\.dll)\s*$' } | ForEach-Object { $Matches[1].ToLower() }
    foreach ($d in $deps) {
      if ($here[$d]) { continue }
      if ($d -match '^(api|ext)-ms-' -or ($d -notmatch $notWindows -and (Test-Path "$env:SystemRoot\System32\$d"))) { $windows[$d] = $true; continue }
      $missing += "$($f.Name) needs $d"
    }
  }
  "$($files.Count) exe and DLL files checked; Windows DLLs they use: $(($windows.Keys | Sort-Object) -join ', ')"
  if ($missing) { throw "not in the app folder and not part of Windows:`n$($missing -join "`n")" }
}

# Packs $env:RUNNER_TEMP\app with Velopack and stages this version's files in $env:RUNNER_TEMP\artifact.
function Save-PresenterPackage {
  $ErrorActionPreference = 'Stop'
  $out = if ($env:RELEASE -eq 'true' -and $env:STABLE_STAGE -ne 'true') { "D:\mypresenter\releases\$env:CHANNEL" } else { "$env:RUNNER_TEMP\releases" }
  New-Item -ItemType Directory -Force $out | Out-Null
  if (Test-Path "$out\myPresenter.App-$env:VERSION-$env:CHANNEL-full.nupkg") { throw "$env:VERSION is packed already in $out; released versions are never replaced" }
  # packId must differ from the data folder: uninstall deletes %LOCALAPPDATA%\<packId> with everything in it,
  # and the library lives in %LOCALAPPDATA%\myPresenter
  New-PresenterPackage $env:VERSION $out
  Set-PresenterEnv OUT "$out"
  # this version's files for the artifact: keep older packages and keys out of the upload
  $stage = "$env:RUNNER_TEMP\artifact"
  New-Item -ItemType Directory -Path $stage -ErrorAction Stop | Out-Null
  $package = "myPresenter.App-$env:VERSION-$env:CHANNEL-full.nupkg"
  $files = @($package, "releases.$env:CHANNEL.json", "RELEASES-$env:CHANNEL")
  if ($env:STABLE_STAGE -ne 'true') { $files += "$package.sig" }
  foreach ($name in $files) {
    Copy-Item -LiteralPath "$out\$name" -Destination $stage -ErrorAction Stop
  }
  Copy-Item -LiteralPath "$out\myPresenter.App-$env:CHANNEL-Setup.exe" -Destination "$stage\myPresenter_app.exe" -ErrorAction Stop
  if ($env:STABLE_STAGE -eq 'true') {
    # Test an upgrade *to* the actual stable package. The lower
    # version is a private bootstrap, never signed as an update.
    $prep = "$env:RUNNER_TEMP\bootstrap"
    New-PresenterPackage "$env:VERSION-rc.1" $prep
    Copy-Item -LiteralPath "$prep\myPresenter.App-stable-Setup.exe" -Destination "$env:BOOTH_PAIR\bootstrap.exe" -ErrorAction Stop
  }
}
