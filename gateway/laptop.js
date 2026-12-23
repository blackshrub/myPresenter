// A guest speaker shares this laptop's screen with the booth. The media goes straight to the
// booth when a path exists, and otherwise through the gateway's TURN server. The gateway passes
// the offer and the answer. When the connection drops, the page connects again by itself and
// keeps the shared screen, so the speaker never has to do anything.
'use strict';
const $ = id => document.getElementById(id);
const indonesian = navigator.language.toLowerCase().startsWith('id');
const t = (id, en) => indonesian ? id : en;
document.documentElement.lang = indonesian ? 'id' : 'en';

const say = {
  title: t('Bagikan layar laptop Anda', 'Share your laptop screen'),
  ready: t('Siap membagikan layar', 'Ready to share your screen'),
  enter: t('Masukkan kode 4 angka dari tim multimedia.', 'Enter the 4-digit code from the media team.'),
  goes: t('Layar Anda dikirim ke tim multimedia di ', 'Your screen goes to the media team at '),
  later: t('. Jemaat baru melihatnya saat tim multimedia menayangkannya.', '. The hall sees it only when they show it.'),
  share: t('Bagikan layar', 'Share screen'),
  connecting: t('Menyambungkan…', 'Connecting…'),
  connected: t('Tersambung', 'Connected'),
  rejoin: t('Menyambung ulang…', 'Reconnecting…'),
  itself: t('Layar Anda tetap dibagikan. Halaman ini menyambung ulang sendiri, Anda tidak perlu melakukan apa pun.',
    'Your screen is still shared. This page reconnects by itself. You do not need to do anything.'),
  team: t('Tim multimedia di ', 'The media team at '),
  shown: t(' menerima layar Anda. Mereka menayangkannya pada waktunya.', ' receives your screen. They show it when it is time.'),
  hidden: t(' menerima layar Anda. Saat ini jemaat tidak melihatnya.', ' receives your screen. The hall does not see it now.'),
  onAir: t('Sedang ditayangkan', 'On the screens now'),
  seen: t('Jemaat melihat apa yang Anda bagikan.', 'The hall sees what you share.'),
  sound: t('dengan suara', 'with sound'),
  silent: t('tanpa suara', 'no sound'),
  stopped: t('Berbagi layar dihentikan', 'Sharing stopped'),
  ended: t('Tim multimedia memutus sambungan', 'The media team ended the connection'),
  asked: t('Bagikan lagi jika tim multimedia memintanya.', 'Share again if the media team asks you to.'),
  gone: t('Komputer multimedia tidak lagi menerima layar Anda.', "The media team's computer no longer receives your screen."),
  again: t('Bagikan lagi', 'Share again'),
  retry: t('Coba lagi', 'Try again'),
  wrong: t('Kode tidak ditemukan. Periksa lagi kode dari tim multimedia.', 'This code is not correct. Check the code with the media team.'),
  laptop: t('Buka halaman ini di laptop', 'Open this page on a laptop'),
  browser: t('Browser ini tidak dapat membagikan layar. Di laptop, buka alamat ini di Chrome atau Edge:',
    'This browser cannot share the screen. On a laptop, open this address in Chrome or Edge:'),
  copied: t('Tautan disalin', 'Link copied'),
  mac: t('macOS belum mengizinkan browser ini merekam layar. Buka Pengaturan Sistem > Privasi & Keamanan, lalu izinkan perekaman layar untuk browser ini.',
    'macOS does not let this browser record the screen. Open System Settings > Privacy & Security. Then allow screen recording for this browser.'),
};
// A problem names itself in the heading. The text under it says what to do.
const trouble = {
  busy: [t('Laptop lain sedang tersambung', 'Another laptop is connected'),
    t('Tunggu sampai tim multimedia memutuskan sambungannya, lalu coba lagi.', 'Wait until the media team disconnects it. Then try again.')],
  off: [t('Komputer multimedia belum siap', "The media team's computer is not ready"),
    t('Beri tahu tim multimedia, lalu coba lagi.', 'Tell the media team. Then try again.')],
  failed: [t('Sambungan belum terbentuk', 'The connection did not start'),
    t('Coba lagi. Jika gagal lagi, beri tahu tim multimedia.', 'Try again. If it fails again, tell the media team.')],
  offline: [t('Tidak ada koneksi internet', 'No internet connection'),
    t('Periksa koneksi laptop ini, lalu coba lagi.', 'Check the connection of this laptop. Then try again.')],
  limit: [t('Terlalu banyak percobaan', 'Too many attempts'),
    t('Tunggu beberapa menit, lalu coba lagi.', 'Wait a few minutes. Then try again.')],
};
// Why a connection takes longer. The page keeps trying in each case.
const delay = {
  offline: t('Laptop ini tidak tersambung ke internet. Halaman ini tersambung lagi begitu internet kembali.',
    'This laptop has no internet connection. This page connects again as soon as the internet returns.'),
  booth: t('Komputer multimedia belum menjawab. Halaman ini terus mencoba.', "The media team's computer does not answer yet. This page keeps trying."),
  route: t('Belum ada jalur ke komputer multimedia. Halaman ini terus mencoba. Jika lebih dari satu menit, beri tahu tim multimedia.',
    "There is no route to the media team's computer yet. This page keeps trying. If this takes more than a minute, tell the media team."),
  limit: t('Terlalu banyak percobaan. Halaman ini mencoba lagi sebentar lagi.', 'Too many attempts. This page tries again soon.'),
};
const fixed = {
  label: t('Kode', 'Code'), check: t('Lanjut', 'Continue'), stop: t('Berhenti berbagi', 'Stop sharing'),
  change: t('Ganti yang dibagikan', 'Change what I share'), cancel: t('Batal', 'Cancel'), back: t('Masukkan kode lain', 'Enter another code'),
  copy: t('Salin tautan', 'Copy link'),
  hint: t('Untuk PowerPoint atau Keynote, pilih seluruh layar, lalu nyalakan berbagi audio agar suaranya ikut terkirim.',
    'For PowerPoint or Keynote, select the entire screen. Then turn on audio sharing to send the sound.'),
};
for (const [id, text] of Object.entries(fixed)) ($(id).querySelector('span') || $(id)).textContent = text;

// Each state shows only its own controls, and the first one gets the focus.
const parts = {
  code: ['entry', 'check'], ready: ['hint', 'share', 'back'], failed: ['share', 'back'], connecting: ['wait', 'cancel'],
  live: ['detail', 'stop', 'change'], rejoin: ['wait', 'stop', 'change'], stopped: ['hint', 'share'],
  unsupported: navigator.clipboard ? ['copy'] : [],
};
const first = {code: 'code', ready: 'share', failed: 'share', connecting: 'cancel', live: 'change', rejoin: 'change', stopped: 'share'};
const main = document.querySelector('main'), input = $('code');
let code = '', booth = '', fps = 30, ice = [], session = null, asked = 0;

function show(state, {title = say.title, lead = [], note = '', action = say.share} = {}) {
  if (main.dataset.state !== state) {
    main.classList.remove('arrive');
    void main.offsetWidth;
    main.classList.add('arrive');
  }
  main.dataset.state = state;
  for (const part of main.querySelectorAll('[data-part]')) part.hidden = !parts[state].includes(part.id);
  $('title').textContent = title;
  $('lead').replaceChildren(...lead);
  $('note').textContent = note;
  $('share').querySelector('span').textContent = action;
  $(first[state])?.focus();
}
const strong = (text, className = '') => Object.assign(document.createElement('strong'), {textContent: text, className});
const toBooth = () => [say.goes, strong(booth), say.later];
// The booth says on the "air" channel whether the hall sees this screen. Until it does, say neither.
const onAir = s => s.air ? {title: say.onAir, lead: [say.seen]}
  : {title: say.connected, lead: [say.team, strong(booth), s.air === false ? say.hidden : say.shown]};
const problem = response => ({409: trouble.busy, 429: trouble.limit, 503: trouble.off})[response?.status]
  || (response ? trouble.failed : trouble.offline);

function wrongCode() {
  input.setAttribute('aria-invalid', 'true');
  show('code', {lead: [say.enter], note: say.wrong});
  input.select();
}

async function lookup() {
  const value = input.value;
  if (value.length !== 4) {
    input.setAttribute('aria-invalid', 'true');
    return input.focus();
  }
  const mine = ++asked, check = $('check');
  check.disabled = true;
  const response = await fetch('/laptop/api/' + value, {cache: 'no-store'}).catch(() => null);
  const data = response?.ok ? await response.json().catch(() => null) : null;
  if (mine !== asked) return;
  check.disabled = false;
  if (data) {
    [code, booth, fps, ice] = [value, String(data.booth), Number(data.fps) || 30, Array.isArray(data.ice) ? data.ice : []];
    return show('ready', {title: say.ready, lead: toBooth()});
  }
  if (response?.status === 404) return wrongCode();
  const [title, todo] = problem(response);
  show('code', {title, lead: [todo]});
}

async function pick() {
  try {
    return await navigator.mediaDevices.getDisplayMedia({
      // The picker opens on the entire screen: a slide show is a window of its own that closes at its end.
      video: {displaySurface: 'monitor', frameRate: {ideal: fps, max: fps}, width: {ideal: 1920}, height: {ideal: 1080}},
      audio: {echoCancellation: false, noiseSuppression: false, autoGainControl: false, channelCount: 2, sampleRate: 48000},
      systemAudio: 'include', windowAudio: 'system', surfaceSwitching: 'include', selfBrowserSurface: 'exclude',
      monitorTypeSurfaces: 'include',
    });
  } catch (error) {
    // Closing the picker is no error. Chrome on a Mac without the screen recording permission says "by system".
    if (/system/i.test(error.message)) $('note').textContent = say.mac;
    return null;
  }
}

function prefer(transceiver) {
  const codecs = RTCRtpSender.getCapabilities?.('video')?.codecs || [];
  const kind = (name, test = () => true) => codecs.filter(c => c.mimeType.toLowerCase() === 'video/' + name && test(c.sdpFmtpLine || ''));
  try {
    transceiver.setCodecPreferences?.([...kind('h264', line => line.includes('packetization-mode=1')), ...kind('vp8'), ...kind('rtx')]);
  } catch {}
}

// Up to 1 s for the candidates. On a network that lets only HTTPS out, the one candidate is the relay
// over TLS on port 443, which takes a few round trips more: with TURN servers, up to 3 s for a relay.
const gathered = pc => new Promise(done => {
  let relay = !ice.length, late = false;
  const check = () => (pc.iceGatheringState === 'complete' || (late && relay)) && done();
  pc.onicegatheringstatechange = check;
  pc.onicecandidate = e => { relay ||= e.candidate?.type === 'relay'; check(); };
  setTimeout(() => { late = true; check(); }, 1000);
  setTimeout(done, 3000);
  check();
});

// Without a start bitrate in the answer, Chrome sent 360p for the first 20 seconds of the bench.
function munge(sdp) {
  const extend = (codec, extra) => {
    for (const [, type] of [...sdp.matchAll(new RegExp(`a=rtpmap:(\\d+) ${codec}/`, 'gi'))]) {
      const fmtp = new RegExp(`(a=fmtp:${type} [^\\r\\n]*)`);
      sdp = fmtp.test(sdp) ? sdp.replace(fmtp, `$1;${extra}`)
        : sdp.replace(new RegExp(`(a=rtpmap:${type} [^\\r\\n]*\\r\\n)`), `$1a=fmtp:${type} ${extra}\r\n`);
    }
  };
  extend('H264', 'x-google-start-bitrate=10000;x-google-min-bitrate=2000');
  extend('VP8', 'x-google-start-bitrate=10000;x-google-min-bitrate=2000');
  extend('opus', 'stereo=1;sprop-stereo=1;maxaveragebitrate=128000');
  return sdp;
}

function follow(s, track) {
  track.contentHint = 'motion';
  // The browser's own Stop sharing bar ends the track.
  track.onended = () => session === s && end(say.stopped);
}

// Ends the current connection and keeps the shared screen for the next one.
function drop(s) {
  clearTimeout(s.timer);
  s.link?.pc.close();
  s.link = null;
}

function close() {
  const s = session;
  session = null;
  if (!s) return;
  clearTimeout(s.timer);
  for (const track of [s.track, s.sound]) {
    if (track) {
      track.onended = null;
      track.stop();
    }
  }
  const link = s.link;
  if (link) {
    // "bye" tells the booth that the speaker stopped, so it does not wait for this laptop to return.
    try {
      link.air.send('bye');
    } catch {}
    setTimeout(() => link.pc.close(), 500);
  }
  delete main.dataset.air;
}

function end(title, lead = say.gone) {
  close();
  show('stopped', {title, lead: [lead], action: say.again});
}

function fail([title, todo]) {
  close();
  show('failed', {title, lead: [todo], action: say.retry});
}

async function measure(s, link) {
  while (session === s && s.link === link) {
    const report = await link.video.sender.getStats().catch(() => null);
    report?.forEach(r => {
      if (session === s && r.type === 'outbound-rtp' && r.frameWidth) {
        const sound = s.sound?.readyState === 'live' ? say.sound : say.silent;
        $('detail').textContent = `${r.frameWidth} × ${r.frameHeight} · ${Math.round(r.framesPerSecond || 0)} fps · ${sound}`;
      }
    });
    await new Promise(done => setTimeout(done, 1000));
  }
}

// Tries again: at once after a drop, then less often, at most every 5 seconds.
function retry(s, why, wait) {
  if (session !== s) return;
  drop(s);
  if (s.live) show('rejoin', {title: say.rejoin, lead: [say.itself], note: why || ''});
  else $('note').textContent = why || '';
  s.timer = setTimeout(() => session === s && connect(s), wait ?? [0, 500, 1000, 2000, 4000, 5000][Math.min(s.tries++, 5)]);
}

async function connect(s) {
  const pc = new RTCPeerConnection({iceServers: ice});
  // Always offer sound, so a later share can add it with replaceTrack. A window share has none.
  const video = pc.addTransceiver(s.track, {direction: 'sendonly', sendEncodings: [{maxBitrate: 20_000_000, maxFramerate: fps}]});
  const audio = pc.addTransceiver(s.sound || 'audio', {direction: 'sendonly'});
  const air = pc.createDataChannel('air');
  const link = s.link = {pc, video, audio, air, connected: false};
  const mine = () => session === s && s.link === link;
  air.onmessage = ({data}) => {
    if (!mine()) return;
    s.air = data === 'on';
    if (!link.connected) return;
    const {title, lead} = onAir(s);
    $('title').textContent = title;
    $('lead').replaceChildren(...lead);
    main.dataset.air = s.air;
  };
  pc.onconnectionstatechange = () => {
    if (!mine()) return;
    const state = pc.connectionState, why = navigator.onLine ? '' : delay.offline;
    if (state === 'connected') {
      clearTimeout(s.timer);
      if (link.connected) return; // a short gap that healed by itself
      link.connected = s.live = true;
      s.tries = 0;
      $('detail').textContent = '';
      show('live', onAir(s));
      if (s.air !== null) main.dataset.air = s.air;
      measure(s, link);
    } else if (state === 'disconnected') {
      // A short gap often heals by itself. After that, a new connection is quicker.
      clearTimeout(s.timer);
      s.timer = setTimeout(() => mine() && retry(s, why), 1500);
    } else if (state === 'failed') {
      retry(s, why);
    }
  };
  let response, bare = false;
  try {
    prefer(video);
    const parameters = video.sender.getParameters();
    parameters.degradationPreference = 'maintain-framerate';
    await video.sender.setParameters(parameters).catch(() => {});
    await pc.setLocalDescription(await pc.createOffer());
    await gathered(pc);
    if (!mine()) return;
    // An offer without the laptop's public address reaches only a booth on the same network. Right
    // after a failed request it means the network is still away: wait for it, not for the booth.
    bare = ice.length > 0 && !/ typ (srflx|relay) /.test(pc.localDescription.sdp);
    if (bare && s.offline) return retry(s, delay.offline, 1000);
    response = await fetch('/laptop/api/' + code, {
      method: 'POST', cache: 'no-store', headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({sdp: pc.localDescription.sdp, laptop: s.id}),
      // The gateway waits up to 5 seconds for the booth (gateway/laptop.py).
      signal: AbortSignal.timeout(7000),
    }).catch(() => null);
    if (!mine()) return;
    // The request did not reach the gateway, so trying again soon costs the booth nothing.
    s.offline = !response;
    if (!response) return retry(s, delay.offline, 1000);
    if (response?.status === 404) {
      close();
      return wrongCode();
    }
    if (response?.status === 409) return fail(trouble.busy);
    if (response?.status === 410) return end(say.ended, say.asked);
    if (response?.status === 400) return fail(trouble.failed);
    if (response?.status === 429) return retry(s, delay.limit, Math.min(60, Number(response.headers.get('Retry-After')) || 30) * 1000);
    if (!response.ok) return retry(s, delay.booth);
    await pc.setRemoteDescription({type: 'answer', sdp: munge((await response.json()).sdp)});
  } catch {
    if (mine()) retry(s, delay.route);
    return;
  }
  // ICE takes well under a second on the church network and a few seconds through the relay. A bare
  // offer has the church network only.
  s.timer = setTimeout(() => mine() && !link.connected && retry(s, delay.route, bare ? 1000 : undefined),
    bare ? 3000 : 10000);
}

async function share() {
  $('share').disabled = true;
  const stream = await pick();
  $('share').disabled = false;
  if (!stream) return $('share').focus();
  const [track] = stream.getVideoTracks();
  // One id for this share: the booth lets it back in at once after a drop.
  const s = session = {id: crypto.randomUUID(), track, sound: stream.getAudioTracks()[0] || null,
    link: null, live: false, air: null, timer: 0, tries: 0, offline: false};
  follow(s, track);
  show('connecting', {title: say.connecting, lead: toBooth()});
  connect(s);
}

async function change() {
  const s = session;
  if (!s) return;
  $('change').disabled = true;
  const stream = await pick();
  $('change').disabled = false;
  if (session === s) $('change').focus();
  if (!stream) return;
  const [track] = stream.getVideoTracks();
  const sound = stream.getAudioTracks()[0] || null;
  try {
    if (session !== s) throw new Error('stopped');
    await s.link?.video.sender.replaceTrack(track);
    await s.link?.audio.sender.replaceTrack(sound);
  } catch {
    for (const fresh of stream.getTracks()) fresh.stop();
    return;
  }
  for (const previous of [s.track, s.sound]) {
    if (previous) {
      previous.onended = null;
      previous.stop();
    }
  }
  [s.track, s.sound] = [track, sound];
  follow(s, track);
}

input.oninput = () => {
  const digits = input.value.replace(/\D/g, '').slice(0, 4);
  if (digits !== input.value) input.value = digits;
  input.removeAttribute('aria-invalid');
  $('note').textContent = '';
  main.classList.toggle('complete', digits.length === 4);
  if (digits.length === 4) lookup();
};
$('entry').onsubmit = event => {
  event.preventDefault();
  lookup();
};
$('share').onclick = share;
$('stop').onclick = () => end(say.stopped);
$('cancel').onclick = () => {
  close();
  show('ready', {title: say.ready, lead: toBooth()});
};
$('change').onclick = change;
// Closing this tab ends the share on the church screens.
addEventListener('beforeunload', event => session && event.preventDefault());
addEventListener('pagehide', () => session && close());
// When the network returns or changes, a waiting page connects at once.
const again = () => session && !session.link?.connected && retry(session, '', 0);
addEventListener('online', again);
navigator.connection?.addEventListener?.('change', again);
$('back').onclick = () => {
  show('code', {lead: [say.enter]});
  input.select();
};
// A phone or tablet cannot share its screen here: help the speaker take the page to the laptop.
$('copy').onclick = () => navigator.clipboard.writeText(location.href).then(() => {
  const label = $('copy').querySelector('span');
  label.textContent = say.copied;
  setTimeout(() => label.textContent = fixed.copy, 2000);
}, () => {});

if (!navigator.mediaDevices?.getDisplayMedia || !window.RTCPeerConnection) {
  show('unsupported', {title: say.laptop, lead: [say.browser, strong(location.host + location.pathname, 'address')]});
} else {
  const preset = new URLSearchParams(location.search).get('code') || '';
  input.value = /^[0-9]{4}$/.test(preset) ? preset : '';
  main.classList.toggle('complete', !!input.value);
  show('code', {lead: [say.enter]});
  if (input.value) lookup();
}
