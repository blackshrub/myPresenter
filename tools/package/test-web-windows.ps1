# Flutter 3.50.2 converts the CanvasKit URL to a Windows path and then
# checks for 'canvaskit/'. Keep the URL separator in the temporary test
# server. The installed SDK and the compiler for both builds stay intact.
$ErrorActionPreference = 'Stop'
$env:FLUTTER_ROOT = Split-Path (Split-Path (Get-Command flutter.bat).Source)
$tools = "$env:FLUTTER_ROOT\packages\flutter_tools"
$server = 'lib\src\test\flutter_web_platform.dart'
$source = [IO.File]::ReadAllText("$tools\$server")
$line = 'final String fullPath = _fileSystem.path.fromUri(request.url);'
$test = @('test', '--no-pub', '--platform', 'chrome', '--reporter', 'expanded', 'test/state_test.dart', '--name', 'Live video progress')
if ($source.Contains($line) -and $source.Contains("fullPath.startsWith('canvaskit/')")) {
  $tmp = Join-Path $env:RUNNER_TEMP 'flutter-tools-web-test'
  New-Item -ItemType Directory -Force "$tmp\.dart_tool" | Out-Null
  Copy-Item "$tools\.dart_tool\package_config.json" "$tmp\.dart_tool"
  Copy-Item "$tools\lib", "$tools\bin", "$tools\packages" $tmp -Recurse -Force
  [IO.File]::WriteAllText("$tmp\$server", $source.Replace($line, 'final String fullPath = request.url.path;'))
  & "$env:FLUTTER_ROOT\bin\cache\dart-sdk\bin\dart.exe" "--packages=$tmp\.dart_tool\package_config.json" "$tmp\bin\flutter_tools.dart" @test
} else {
  & flutter.bat @test
}
if ($LASTEXITCODE) { throw 'Live telemetry failed in Chrome' }
