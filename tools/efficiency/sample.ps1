# CPU (% of one core), RAM, GPU 3D and video decode (%), dedicated GPU memory of processes $ids
function Sample([int[]]$ids, [double]$seconds) {
  $cpuOf = { (Get-Process -Id $ids -ErrorAction SilentlyContinue | ForEach-Object { $_.TotalProcessorTime.TotalSeconds } | Measure-Object -Sum).Sum }
  $c0 = & $cpuOf; $clock = [Diagnostics.Stopwatch]::StartNew()
  $ram = @(); $g3d = @(); $gdec = @(); $vram = @()
  while ($clock.Elapsed.TotalSeconds -lt $seconds) {
    $ram += (Get-Process -Id $ids -ErrorAction SilentlyContinue | Measure-Object WorkingSet64 -Sum).Sum / 1MB
    $eng = @(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^pid_(\d+)_' -and $ids -contains [int]$Matches[1] })
    $g3d += [double]($eng | Where-Object { $_.Name -like '*engtype_3D' } | Measure-Object UtilizationPercentage -Sum).Sum
    $gdec += [double]($eng | Where-Object { $_.Name -like '*engtype_VideoDecode*' } | Measure-Object UtilizationPercentage -Sum).Sum
    $vram += [double](@(Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^pid_(\d+)_' -and $ids -contains [int]$Matches[1] }) | Measure-Object DedicatedUsage -Sum).Sum / 1MB
    Start-Sleep 2
  }
  $cpu = 100 * ((& $cpuOf) - $c0) / $clock.Elapsed.TotalSeconds
  $avg = { param($v) ($v | Measure-Object -Average).Average }
  'CPU {0:N1}% of one core, RAM {1:N0} MB (max {2:N0}), GPU 3D {3:N1}%, decode {4:N1}%, VRAM {5:N0} MB ({6} samples)' -f $cpu, (& $avg $ram), ($ram | Measure-Object -Maximum).Maximum, (& $avg $g3d), (& $avg $gdec), (& $avg $vram), $ram.Count
}
