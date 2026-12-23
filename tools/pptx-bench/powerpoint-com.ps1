# The COM part of the PowerPoint bench. powerpoint.ps1 starts it on a hidden desktop after its
# checks; do not run it on its own. Every deck opens read-only without a window, alerts are off, and
# only this PowerPoint instance is closed.
# Usage: powerpoint-com.ps1 <decks dir> <out dir>
param([string]$Decks, [string]$Out)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Out | Out-Null
Start-Transcript -Path (Join-Path $Out 'com.log') | Out-Null
$summary = [ordered]@{ decks = @() }

$t = [Diagnostics.Stopwatch]::StartNew()
# the instance powerpoint.ps1 started on this hidden desktop, else a new one through COM
try { $app = [Runtime.InteropServices.Marshal]::GetActiveObject('PowerPoint.Application'); $summary.connected = 'running instance' }
catch { $app = New-Object -ComObject PowerPoint.Application; $summary.connected = 'new COM instance' }
$summary.start_ms = $t.ElapsedMilliseconds
$app.DisplayAlerts = 1 # ppAlertsNone
$summary.version = $app.Version
$summary.build = $app.Build
"PowerPoint $($app.Version) build $($app.Build), started in $($summary.start_ms) ms"

function Lines($tr) {
  # each line of a text range: its text and where PowerPoint put it, to measure reflow
  $out = @()
  try {
    $n = $tr.Lines(-1, -1).Count
    for ($l = 1; $l -le [Math]::Min($n, 60); $l++) {
      $line = $tr.Lines($l, 1)
      $out += [ordered]@{ text = $line.Text.TrimEnd(); top = [Math]::Round($line.BoundTop, 1); left = [Math]::Round($line.BoundLeft, 1); width = [Math]::Round($line.BoundWidth, 1); height = [Math]::Round($line.BoundHeight, 1) }
    }
  } catch { }
  $out
}

try {
  foreach ($deck in Get-ChildItem $Decks -Filter *.pptx | Sort-Object Name) {
    $name = $deck.BaseName
    $dir = Join-Path $Out $name
    New-Item -ItemType Directory -Force $dir | Out-Null
    $runs = if ($name -eq 'church30') { 3 } else { 1 }
    $rec = [ordered]@{ deck = $deck.Name; runs = @() }
    for ($run = 1; $run -le $runs; $run++) {
      $r = [ordered]@{}
      $t.Restart()
      $pres = $app.Presentations.Open($deck.FullName, -1, 0, 0) # ReadOnly, not Untitled, no window
      $r.open_ms = $t.ElapsedMilliseconds
      $t.Restart()
      foreach ($s in $pres.Slides) { $s.Export((Join-Path $dir ('{0:000}.png' -f $s.SlideIndex)), 'PNG', 1920, 1080) }
      $r.export_png_ms = $t.ElapsedMilliseconds
      $t.Restart()
      $pres.SaveCopyAs((Join-Path $Out "$name.pdf"), 32) # ppSaveAsPDF
      $r.export_pdf_ms = $t.ElapsedMilliseconds
      if ($run -eq 1) {
        $rec.slides = $pres.Slides.Count
        $rec.fonts = @(foreach ($f in $pres.Fonts) { [ordered]@{ name = $f.Name; embedded = [bool]$f.Embedded; embeddable = [bool]$f.Embeddable } })
        # text, lines and builds per slide, as PowerPoint laid them out on this PC
        $rec.per_slide = @(foreach ($s in $pres.Slides) {
          $shapes = @(foreach ($sh in $s.Shapes) {
            if (-not $sh.HasTextFrame) { continue }
            $tr = $sh.TextFrame2.TextRange
            if (-not $tr.Text.Trim()) { continue }
            [ordered]@{ name = $sh.Name; autosize = $sh.TextFrame2.AutoSize; size = $tr.Font.Size; font = $tr.Font.Name; box = @($sh.Left, $sh.Top, $sh.Width, $sh.Height); lines = @(Lines $tr) }
          })
          [ordered]@{ n = $s.SlideIndex; effects = $s.TimeLine.MainSequence.Count; notes = $(try { $s.NotesPage.Shapes.Placeholders(2).TextFrame.TextRange.Text } catch { '' }); shapes = $shapes }
        })
        # build steps as pictures: a copy of the slide with what is not shown yet hidden (paragraphs
        # made transparent so the rest keeps its place, whole shapes hidden), one picture per click
        $t.Restart()
        $steps = 0
        try {
        foreach ($s in @($pres.Slides)) {
          $seq = $s.TimeLine.MainSequence
          if ($seq.Count -eq 0) { continue }
          $clickOf = @(); $click = 0
          for ($i = 1; $i -le $seq.Count; $i++) { if ($seq.Item($i).Timing.TriggerType -eq 1) { $click++ }; $clickOf += $click }
          for ($k = 0; $k -le $click; $k++) {
            $dup = $s.Duplicate().Item(1)
            for ($i = 1; $i -le $seq.Count; $i++) {
              $e = $seq.Item($i)
              if ($clickOf[$i - 1] -le $k -or $e.Exit) { continue }
              $target = $dup.Shapes.Item($e.Shape.Name)
              if ($e.Paragraph -gt 0) { $target.TextFrame2.TextRange.Paragraphs($e.Paragraph, 1).Font.Fill.Transparency = 1 } else { $target.Visible = 0 }
            }
            $dup.Export((Join-Path $dir ('{0:000}-step{1}.png' -f $s.SlideIndex, $k)), 'PNG', 1920, 1080)
            $dup.Delete()
            $steps++
          }
        }
        } catch { $rec.build_steps_error = $_.Exception.Message; "build steps: $($_.Exception.Message)" }
        $rec.build_steps = $steps
        $rec.build_steps_ms = $t.ElapsedMilliseconds
        # PowerPoint's own save: autofit results and its own font embedding (OFL test fonts only)
        $embed = if ($name -eq 'speaker-embedded') { -1 } else { 0 }
        try { $pres.SaveCopyAs((Join-Path $Out "$name.pp.pptx"), 24, $embed) } catch { $rec.save_error = $_.Exception.Message; "save: $($_.Exception.Message)" } # ppSaveAsOpenXMLPresentation
      }
      $t.Restart()
      $pres.Close()
      $r.close_ms = $t.ElapsedMilliseconds
      $rec.runs += $r
      "{0} run {1}: open {2} ms, {3} PNGs {4} ms, PDF {5} ms" -f $name, $run, $r.open_ms, $rec.slides, $r.export_png_ms, $r.export_pdf_ms
    }
    $summary.decks += $rec
  }
} catch {
  "PowerPoint step failed: $($_.Exception.Message)"
  $summary.error = $_.Exception.Message
} finally {
  foreach ($p in @($app.Presentations)) { try { $p.Close() } catch { } }
  $app.Quit()
  [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($app)
  [GC]::Collect(); [GC]::WaitForPendingFinalizers()
  $summary | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $Out 'powerpoint.json') -Encoding UTF8
  Stop-Transcript | Out-Null
}
