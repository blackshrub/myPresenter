# Plays cue sound through the core on this PC, quietly, the way an operator would: a WebSocket JSON
# client (as a browser or Companion would be) asks the running core to play the first track of an
# audio playlist, then a slide whose video has sound, then clears everything. The core's settings
# (passed by the workflow) send sound to the device at a low level. Usage: cue-sound-check.ps1 <port>
param([int]$Port = 4791)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Web.Extensions
$json = New-Object System.Web.Script.Serialization.JavaScriptSerializer
$json.MaxJsonLength = [int]::MaxValue
$ct = [Threading.CancellationToken]::None
$ws = $null
for ($i = 0; $i -lt 240 -and -not $ws; $i++) {
  $c = New-Object System.Net.WebSockets.ClientWebSocket
  try { $c.ConnectAsync([Uri]"ws://127.0.0.1:$Port/api", $ct).Wait(); $ws = $c } catch { Start-Sleep -Milliseconds 250 }
}
if (-not $ws) { throw "the core never listened on port $Port" }
function Send($obj) {
  $b = [Text.Encoding]::UTF8.GetBytes($json.Serialize($obj))
  $ws.SendAsync([ArraySegment[byte]]::new($b), 'Text', $true, $ct).Wait()
}
function Recv {
  $buf = New-Object byte[] 65536; $ms = New-Object IO.MemoryStream
  do { $r = $ws.ReceiveAsync([ArraySegment[byte]]::new($buf), $ct).Result; $ms.Write($buf, 0, $r.Count) } while (-not $r.EndOfMessage)
  $json.DeserializeObject([Text.Encoding]::UTF8.GetString($ms.ToArray()))
}
$script:next = 0
function Live($cmd, $what) {
  $script:next++
  Send @{ request = @{ id = "$script:next"; live = $cmd } }
  while ($true) {
    $m = Recv
    if ($m.ContainsKey('event')) { "  event: " + $json.Serialize($m.event.live) }
    elseif ($m.ContainsKey('response') -and $m.response.id -eq "$script:next") {
      if ($m.response.ContainsKey('error')) { throw "$what refused: $($m.response.error.message)" }
      "  $what`: done"; return
    }
  }
}
Send @{ hello = @{ protocolMajor = 1; client = 'pc-cue-sound-check'; telemetry = $false } }
$welcome = Recv
$snap = (Recv).snapshot
"connected (session $($welcome.welcome.session)); $($snap.presentations.Count) presentations, $($snap.audioPlaylists.Count) audio playlists"
$list = @($snap.audioPlaylists | Where-Object { $_.ContainsKey('items') -and $_.items.Count -gt 0 }) | Select-Object -First 1
if ($list) {
  "audio playlist '$($list.name)', track 1: $($list.items[0].media.name)"
  Live @{ playAudio = @{ playlistId = $list.id; index = 0 } } 'play track'
  Start-Sleep -Seconds 10
  Live @{ clear = 'LAYER_AUDIO' } 'clear audio'
} else { 'no audio playlist with tracks' }
$video = $snap.presentations | Where-Object { $_.name -match '^(VIDIO OPENING|Video Intro WOW|WOW - VIDEO OPENING)$' } | Select-Object -First 1
if ($video) {
  "video slide: $($video.name)"
  Live @{ goSlide = @{ presentationId = $video.id; index = 0 } } 'go to the video slide'
  Start-Sleep -Seconds 10
} else { 'no video presentation found by name' }
Live @{ clear = 'LAYER_ALL' } 'clear all'
Start-Sleep -Seconds 1
try { $ws.CloseAsync('NormalClosure', 'done', $ct).Wait() } catch { } # the core may have closed first; the checks above are done
