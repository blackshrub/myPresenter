(() => {
  if (location.origin !== 'https://www.canva.com' || !location.pathname.endsWith('/view')) return null;
  const main = document.querySelector('main');
  const slider = document.querySelector('[role=slider][aria-valuenow][aria-valuemax]');
  if (!main || !slider) return null;
  // Only decline optional cookies in this temporary viewer. Unknown dialogs block import.
  const dialog = document.querySelector('[role=dialog]');
  if (dialog) {
    if (dialog.textContent.includes("Thanks for viewing!") && dialog.textContent.includes("Restart")) return { ended: true };
    const buttons = [...dialog.querySelectorAll('button')];
    const find = label => buttons.find(b => b.textContent.trim() === label);
    if (find('Manage cookies')) find('Manage cookies').click();
    else if (find('Reject all') && find('Save & Close')) {
      find('Reject all').click();
      find('Save & Close').click();
    }
    return null;
  }
  const page = Number(slider.getAttribute('aria-valuenow'));
  const pages = Number(slider.getAttribute('aria-valuemax'));
  if (!Number.isInteger(page) || page < 1 || page > pages || !Number.isInteger(pages)) return null;
  // Capture the public slide surface alone. Browser controls and banners aren't slide content.
  if (!document.getElementById('mp-audience')) {
    const style = document.createElement('style');
    style.id = 'mp-audience';
    style.textContent = 'body *:not(main):not(main *):not(:has(main)){visibility:hidden!important}';
    document.head.append(style);
  }
  const visible = node => node.getBoundingClientRect().width > 1;
  const images = [...main.querySelectorAll('img')].filter(visible);
  const media = [...main.querySelectorAll('video,audio')].filter(e =>
    e.tagName === 'AUDIO' ? !e.paused || e.ended : visible(e));
  const clip = window.__mpClip;
  const playing = clip && !clip.failed && clip.elements.some(e => !e.ended && !e.error);
  const ready = document.fonts.status === 'loaded' && images.every(i => i.complete && i.naturalWidth > 0)
    && ![...main.querySelectorAll('iframe,[role=alert],[role=progressbar]')].some(visible)
    && (media.length || images.length || main.textContent.trim() || main.querySelector('canvas,svg'));
  // Include delayed entrances. An infinite decorative loop must not keep
  // an otherwise static slide waiting indefinitely.
  const moving = main.getAnimations({subtree:true}).some(a =>
    (a.pending || a.playState === 'running') && Number.isFinite(a.effect?.getComputedTiming().endTime));
  return {page, pages, moving, media: media.length > 0, playing: Boolean(playing), ready: Boolean(ready), title: document.title.slice(0,160)};
})()
