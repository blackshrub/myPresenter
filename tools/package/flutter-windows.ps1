# Windows and the paired Web app must use the same Flutter SDK.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $env:DEPS | Out-Null
$flutterPin = Get-Content -Raw "$PSScriptRoot\flutter-sdk.json" | ConvertFrom-Json
$need = [version]$flutterPin.version
$sdk = 'C:\dev\flutter'
$have = $null
if (Test-Path "$sdk\bin\flutter.bat") {
  $line = (& "$sdk\bin\flutter.bat" --version --machine 2>$null | Out-String | ConvertFrom-Json).frameworkVersion
  if ($line) { $have = [version]($line -replace '[^0-9.].*$', '') }
}
if (-not $have -or $have -ne $need) {
  $sdk = "$env:DEPS\flutter-$need"
  if (-not (Test-Path "$sdk\bin\flutter.bat")) {
    $zip = "$env:DEPS\flutter.zip"
    curl.exe -fsSL --retry 5 --retry-all-errors --connect-timeout 20 -o $zip "https://storage.googleapis.com/flutter_infra_release/releases/stable/windows/flutter_windows_${need}-stable.zip"
    if ($LASTEXITCODE -or (Get-FileHash $zip -Algorithm SHA256).Hash -ne $flutterPin.windows_x64_sha256) { throw 'Flutter checksum mismatch' }
    tar.exe -xf $zip -C $env:DEPS
    if ($LASTEXITCODE) { throw 'Could not extract the Flutter SDK' }
    Rename-Item "$env:DEPS\flutter" $sdk
    Remove-Item $zip
  }
}
"$sdk\bin" | Add-Content $env:GITHUB_PATH
& "$sdk\bin\flutter.bat" --disable-analytics | Out-Null
if ($LASTEXITCODE) { throw 'Flutter setup failed' }
