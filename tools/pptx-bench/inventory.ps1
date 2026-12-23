# Read-only inventory for the PPTX/PDF import research: office apps, fonts, decks kept by ProPresenter.
# Starts no application, writes nothing outside the runner's temp folder, copies no church files.
(Get-Process -Id $PID).PriorityClass = 'Idle'
$ErrorActionPreference = 'Continue'
"== Time (WIB): " + [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTime]::UtcNow, 'SE Asia Standard Time')
"Running office apps: " + ((Get-Process POWERPNT, WINWORD, EXCEL, soffice*, wps*, wpp*, DesktopEditors -ErrorAction SilentlyContinue | ForEach-Object { "$($_.ProcessName)($($_.Id))" }) -join ', ')

"`n== PowerPoint"
foreach ($k in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\POWERPNT.EXE', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\POWERPNT.EXE') {
  if (Test-Path $k) { $p = (Get-ItemProperty $k).'(default)'; "App path: $p"; if ($p -and (Test-Path $p)) { "  file version: " + (Get-Item $p).VersionInfo.ProductVersion } }
}
"ProgID PowerPoint.Application: " + (Test-Path 'Registry::HKEY_CLASSES_ROOT\PowerPoint.Application') + " CurVer: " + (Get-ItemProperty 'Registry::HKEY_CLASSES_ROOT\PowerPoint.Application\CurVer' -ErrorAction SilentlyContinue).'(default)'
$c2r = 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration'
if (Test-Path $c2r) { Get-ItemProperty $c2r | Select-Object Platform, VersionToReport, ProductReleaseIds, CDNBaseUrl, UpdateChannel, SharedComputerLicensing | Format-List | Out-String }
foreach ($u in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*') {
  Get-ItemProperty $u -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match 'Office|Microsoft 365|PowerPoint|LibreOffice|OpenOffice|WPS|ONLYOFFICE|Kingsoft|Foxit|Acrobat|PDF' } | ForEach-Object { "Installed: $($_.DisplayName) $($_.DisplayVersion)" }
}
# Licence hints without starting Office: OSPP /dstatus only reads, the vNext licence folder only lists.
$ospp = Get-ChildItem 'C:\Program Files*\Microsoft Office\Office16\OSPP.VBS' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($ospp) { cscript //nologo $ospp.FullName /dstatus 2>&1 | Select-String 'LICENSE NAME|LICENSE STATUS|ERROR CODE|REMAINING' | ForEach-Object { "  " + $_.Line.Trim() } }
"vNext licence files: " + @(Get-ChildItem "$env:LOCALAPPDATA\Microsoft\Office\Licenses" -Recurse -File -ErrorAction SilentlyContinue).Count
Get-ChildItem 'HKCU:\Software\Microsoft\Office\16.0\Common\Licensing' -ErrorAction SilentlyContinue | ForEach-Object { "Licensing key: " + $_.PSChildName }
$mru = Get-ChildItem 'HKCU:\Software\Microsoft\Office\16.0\PowerPoint\User MRU\*\File MRU' -ErrorAction SilentlyContinue
"PowerPoint recent-file lists: " + @($mru).Count + ", entries: " + (@($mru | ForEach-Object { (Get-ItemProperty $_.PSPath).PSObject.Properties | Where-Object Name -like 'Item*' }).Count)
Get-ItemProperty 'HKCU:\Software\Microsoft\Office\16.0\PowerPoint\Options' -ErrorAction SilentlyContinue | Select-Object * -ExcludeProperty PS* | Format-List | Out-String -Width 200 | Select-Object -First 1

"`n== Other office and PDF apps"
foreach ($p in 'C:\Program Files\LibreOffice\program\soffice.exe', 'C:\Program Files (x86)\LibreOffice\program\soffice.exe', 'C:\Program Files\ONLYOFFICE\DesktopEditors\DesktopEditors.exe', "$env:LOCALAPPDATA\Kingsoft\WPS Office", 'C:\Program Files (x86)\Kingsoft\WPS Office', 'C:\Program Files\Adobe\Acrobat DC\Acrobat\Acrobat.exe', 'C:\Program Files\Microsoft\Edge\Application\msedge.exe') { "{0,-70} {1}" -f $p, (Test-Path $p) }
"Windows.Data.Pdf (WinRT): " + (Test-Path "$env:windir\System32\Windows.Data.Pdf.dll")

"`n== Fonts"
$sys = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts').PSObject.Properties | Where-Object Name -notlike 'PS*'
$usr = (Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts' -ErrorAction SilentlyContinue).PSObject.Properties | Where-Object Name -notlike 'PS*'
"System font entries: $(@($sys).Count), per-user font entries: $(@($usr).Count)"
$cloud = "$env:LOCALAPPDATA\Microsoft\FontCache\4\CloudFonts"
$cloudFams = @(Get-ChildItem $cloud -Directory -ErrorAction SilentlyContinue | ForEach-Object Name)
"Office cloud font families downloaded: $($cloudFams.Count)"
Add-Type -AssemblyName System.Drawing
$gdi = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object Name
"GDI families visible to apps: $($gdi.Count)"
foreach ($f in 'Gill Sans MT', 'Gill Sans MT Condensed', 'Gill Sans Nova', 'Open Sans', 'Arial', 'Calibri', 'Calibri Light', 'Aptos', 'Segoe UI', 'Century Gothic', 'Montserrat', 'Poppins', 'Lato', 'Roboto', 'Oswald', 'Merriweather', 'Bebas Neue', 'Playfair Display', 'Raleway', 'Nunito', 'Source Sans Pro', 'Bahnschrift', 'Franklin Gothic Medium', 'Tahoma', 'Times New Roman', 'Liberation Sans', 'Carlito') {
  "{0,-24} installed: {1,-5} office cloud: {2}" -f $f, ($gdi -contains $f), ($cloudFams -contains $f)
}
"User-installed font files:"; $usr | ForEach-Object { "  $($_.Name)" }
"Office cloud families:"; $cloudFams | ForEach-Object { "  $_" }
"All GDI families:"; ($gdi | Sort-Object) -join '; '

"`n== Decks kept by ProPresenter (names and sizes only)"
$docs = [Environment]::GetFolderPath('MyDocuments')
foreach ($root in (Join-Path $docs 'ProPresenter'), 'D:\PRO7') {
  if (-not (Test-Path $root)) { "$root : missing"; continue }
  $decks = @(Get-ChildItem $root -Recurse -File -Force -Include *.pptx, *.ppt, *.pps, *.ppsx, *.pdf, *.key, *.odp -ErrorAction SilentlyContinue)
  "$root : $($decks.Count) deck files"
  $decks | Group-Object { $_.Extension.ToLower() } | ForEach-Object { "  {0,-6} {1,5} files {2,8:N1} MB" -f $_.Name, $_.Count, (($_.Group | Measure-Object Length -Sum).Sum / 1MB) }
  $decks | Select-Object -First 40 | ForEach-Object { "  {0,10:N0}  {1:yyyy-MM-dd}  {2}" -f $_.Length, $_.LastWriteTime, $_.FullName.Substring($root.Length) }
}
# Slide pictures from ProPresenter's PowerPoint import: how many, how big, which pixel size (header read only).
$imp = Join-Path $docs 'ProPresenter\Media\Import'
if (Test-Path $imp) {
  $dirs = @(Get-ChildItem $imp -Directory -ErrorAction SilentlyContinue)
  $pics = @(Get-ChildItem $imp -Recurse -File -Include *.jpg, *.jpeg, *.png, *.tif, *.tiff -ErrorAction SilentlyContinue)
  "`nMedia\Import: $($dirs.Count) folders, $($pics.Count) pictures, {0:N0} MB" -f (($pics | Measure-Object Length -Sum).Sum / 1MB)
  $pics | Group-Object { $_.Extension.ToLower() } | ForEach-Object { "  $($_.Name): $($_.Count)" }
  $pics | Get-Random -Count ([Math]::Min(12, $pics.Count)) | ForEach-Object { try { $i = [System.Drawing.Image]::FromFile($_.FullName); "  {0}x{1}  {2:N0} KB  {3:yyyy-MM}" -f $i.Width, $i.Height, ($_.Length / 1KB), $_.LastWriteTime; $i.Dispose() } catch { "  unreadable" } }
  "Slides per imported deck: " + (($dirs | ForEach-Object { @(Get-ChildItem $_.FullName -File -ErrorAction SilentlyContinue).Count } | Measure-Object -Average -Maximum -Minimum) | ForEach-Object { "avg {0:N1}, min {1}, max {2}" -f $_.Average, $_.Minimum, $_.Maximum })
}

"`n== Displays (where a stray window would appear)"
Add-Type -AssemblyName System.Windows.Forms
[System.Windows.Forms.Screen]::AllScreens | ForEach-Object { "{0} primary={1} {2}" -f $_.DeviceName, $_.Primary, $_.Bounds }
