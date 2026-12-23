# Renders every page of a PDF to 1920x1080 PNGs with Windows' built-in PDF engine (Windows.Data.Pdf),
# timed, to compare with pdfium. Nothing is installed. Usage: pdf-winrt.ps1 <pdf> <out dir>
param([string]$Pdf, [string]$Out)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Out | Out-Null
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
$ext = [System.WindowsRuntimeSystemExtensions].GetMethods()
$asOp = $ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asAct = $ext | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | Select-Object -First 1
function Await($op, [Type]$type) { $task = $asOp.MakeGenericMethod($type).Invoke($null, @($op)); $task.Wait(); $task.Result }
function AwaitAction($op) { $task = $asAct.Invoke($null, @($op)); $task.Wait() }

$t = [Diagnostics.Stopwatch]::StartNew()
$file = Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync((Resolve-Path $Pdf).Path)) ([Windows.Storage.StorageFile])
$doc = Await ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($file)) ([Windows.Data.Pdf.PdfDocument])
$open = $t.ElapsedMilliseconds
$t.Restart()
for ($i = 0; $i -lt $doc.PageCount; $i++) {
  $page = $doc.GetPage($i)
  $opt = New-Object Windows.Data.Pdf.PdfPageRenderOptions
  $opt.DestinationWidth = 1920; $opt.DestinationHeight = 1080
  $stream = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
  AwaitAction ($page.RenderToStreamAsync($stream, $opt))
  $net = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($stream)
  $net.Position = 0
  $fs = [IO.File]::Create((Join-Path $Out ('{0:000}.png' -f ($i + 1))))
  $net.CopyTo($fs); $fs.Close(); $net.Dispose(); $page.Dispose()
}
"Windows.Data.Pdf: {0} pages, open {1} ms, render+PNG {2} ms ({3:N1} ms/page)" -f $doc.PageCount, $open, $t.ElapsedMilliseconds, ($t.ElapsedMilliseconds / [Math]::Max(1, $doc.PageCount))
