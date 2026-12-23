# Can a free web search find the church's songs' lyrics from this computer's internet connection?
# Queries three keyless HTML search pages for "<song> lirik", one request every few seconds, and reports
# per engine: answered, blocked (HTTP error or a captcha page), and songs with a lyrics site among the
# results. Reads nothing from this PC and writes nothing.
param([int]$DelaySeconds = 4)
$ErrorActionPreference = 'Continue'
$songs = @(
  'Gita Sorga Bergema', 'Doxology Puji Allah', 'Yesus Raja Damai', 'Natal di Hatiku', 'Seribu Lilin',
  'Hai Siarkan Di Gunung', 'Dari Pulau dan Benua', 'Nyanyi dan Bersoraklah', 'Harapanku', 'Nama-Mu Dahsyat',
  'O Datanglah Imanuel', 'Engkaulah Tuhan', 'Besarkan Nama Tuhan', 'Sungai Sukacita-Mu', 'Sgala Puji Syukur',
  'Biar Bumi akan Berlalu', 'Hanya Oleh Darah Yesus', 'Kuasa Salib-Mu', 'Sangat Besar Anugrah-Nya', 'Besar Setia-Mu'
)
$engines = [ordered]@{
  duckduckgo = { param($q) "https://html.duckduckgo.com/html/?q=$q" }
  bing       = { param($q) "https://www.bing.com/search?q=$q&setlang=id&cc=ID" }
  mojeek     = { param($q) "https://www.mojeek.com/search?q=$q" }
}
$lyricSite = 'lirik|lyric|kidung|alkitab\.app|hymnary|sabda|kpkk|kppk|songlyrics|musixmatch|genius|lrclib|azlyrics'
$agent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36'
$stats = @{}
foreach ($e in $engines.Keys) { $stats[$e] = [ordered]@{ answered = 0; blocked = 0; withLyricsSite = 0; ms = 0 } }
foreach ($song in $songs) {
  $q = [uri]::EscapeDataString("$song lirik")
  $line = "{0,-26}" -f $song
  foreach ($e in $engines.Keys) {
    $url = & $engines[$e] $q
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
      $r = Invoke-WebRequest -Uri $url -UserAgent $agent -UseBasicParsing -TimeoutSec 20 -Headers @{ 'Accept-Language' = 'id-ID,id;q=0.9,en;q=0.8' }
      $html = $r.Content
      $stats[$e].ms += $sw.ElapsedMilliseconds
      if ($html -match 'captcha|unusual traffic|anomaly|are you a robot|verify you are human|g-recaptcha') { $stats[$e].blocked++; $line += "  $e=BLOCKED"; continue }
      $stats[$e].answered++
      $hosts = [regex]::Matches($html, 'https?(?:%3A%2F%2F|://)([a-z0-9.-]+\.[a-z]{2,})') | ForEach-Object { $_.Groups[1].Value.ToLower() } |
        Where-Object { $_ -notmatch 'duckduckgo|bing\.com|microsoft|mojeek|msn\.com|w3\.org|schema\.org' } | Select-Object -Unique
      $hits = @($hosts | Where-Object { $_ -match $lyricSite })
      if ($hits.Count) { $stats[$e].withLyricsSite++ }
      $line += "  $e=$($hosts.Count) sites, $($hits.Count) lyric"
    } catch {
      $stats[$e].blocked++
      $code = $_.Exception.Response.StatusCode.value__
      $line += "  $e=ERROR $code"
    }
    Start-Sleep -Seconds $DelaySeconds
  }
  $line
}
''
'== per engine ({0} songs)' -f $songs.Count
foreach ($e in $engines.Keys) {
  $s = $stats[$e]
  $avg = if ($s.answered) { [int]($s.ms / $s.answered) } else { 0 }
  '{0,-11} answered {1,2}, blocked {2,2}, a lyrics site in the results for {3,2} songs, {4} ms per search' -f $e, $s.answered, $s.blocked, $s.withLyricsSite, $avg
}
