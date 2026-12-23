// Only the slide's own HTML media. No microphone, tab or device capture.
(async () => {
  const main = document.querySelector('main');
  if (!main || document.querySelector('[role=dialog]')) return false;
  const elements = [...main.querySelectorAll('video,audio')].filter(e =>
    e.tagName === 'AUDIO' ? !e.paused || e.ended : e.getBoundingClientRect().width > 1);
  const state = window.__mpClip = {elements, chunks: [], audible: false, failed: false};
  if (!elements.length || elements.some(e => e.loop || !Number.isFinite(e.duration) ||
      e.duration <= 0 || e.duration > 20 || e.playbackRate !== 1)) {
    for (const e of elements) e.pause();
    return false;
  }
  try {
    const sources = [];
    for (const e of elements) {
      e.pause();
      e.currentTime = 0;
      if (e.muted || !e.volume) continue;
      const stream = e.captureStream();
      if (stream.getAudioTracks().length) sources.push([stream, e.volume]);
      else if (e.tagName === 'AUDIO') state.failed = true;
    }
    if (sources.length) {
      const ctx = state.ctx = new AudioContext({sampleRate: 48000});
      const tap = ctx.createScriptProcessor(2048, 2, 2);
      for (const [stream, volume] of sources) {
        const gain = ctx.createGain();
        gain.gain.value = volume;
        ctx.createMediaStreamSource(stream).connect(gain).connect(tap);
      }
      tap.onaudioprocess = ({inputBuffer: buffer}) => {
        if (state.chunks.length >= 492) return;
        const pcm = new Int16Array(buffer.length * 2);
        for (let c = 0; c < 2; c++) {
          const channel = buffer.getChannelData(c);
          for (let i = 0; i < channel.length; i++) {
            const value = Math.round(channel[i] * 32767);
            if (value) state.audible = true;
            pcm[2*i+c] = Math.max(-32768, Math.min(32767, value));
          }
        }
        state.chunks.push(btoa(String.fromCharCode(...new Uint8Array(pcm.buffer))));
      };
      tap.connect(ctx.destination);
      await ctx.resume();
    }
    state.time = Date.now();
    for (const e of elements) e.play().catch(() => state.failed = true);
    return !state.failed;
  } catch (_) { return false; }
})()
