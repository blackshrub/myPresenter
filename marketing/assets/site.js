'use strict'

const one = selector => document.querySelector(selector)
const all = selector => [...document.querySelectorAll(selector)]
const indonesian = document.documentElement.lang === 'id'

// A short burst of requests on a shared network can leave a broken image.
// Retry each local image only once, spacing retries across the page.
let nextRetry = 0
for (const img of all('img[src^="/assets/"]')) {
  const retry = () => {
    const now = performance.now()
    nextRetry = Math.max(now + 2000, nextRetry + 250)
    setTimeout(() => {
      if (!img.naturalWidth && img.isConnected) img.src = img.src
    }, nextRetry - now)
  }
  if (img.complete && !img.naturalWidth) retry()
  else img.addEventListener('error', retry, {once:true})
}

// The same links work as in-page navigation and as direct links to a specification.
const mast = one('.mast')
const toggle = one('.toggle')
const showingMenu = () => toggle.getAttribute('aria-expanded') === 'true'
function closeMenu(restoreFocus = false) {
  toggle.setAttribute('aria-expanded', 'false')
  if (restoreFocus) toggle.focus({preventScroll:true})
}
toggle.addEventListener('click', () => {
  if (showingMenu()) return closeMenu()
  toggle.setAttribute('aria-expanded', 'true')
  all('#navigation a').find(link => link.offsetWidth)?.focus({preventScroll:true})
})
document.addEventListener('keydown', e => {
  if (e.key === 'Escape' && showingMenu()) closeMenu(true)
})
document.addEventListener('pointerdown', e => {
  if (!mast.contains(e.target) && showingMenu()) closeMenu()
})
mast.addEventListener('focusout', e => {
  if (e.relatedTarget && !mast.contains(e.relatedTarget)) closeMenu()
})
mast.addEventListener('click', e => {
  if (e.target.closest('a')) closeMenu()
})
window.addEventListener('resize', () => {
  if (showingMenu() && !toggle.offsetWidth) closeMenu()
})

function reveal(hash) {
  if (!hash) return
  const el = document.getElementById(hash.slice(1))
  if (el instanceof HTMLDetailsElement) el.open = true
  return el
}
document.addEventListener('click', e => {
  const link = e.target.closest('a[href^="#"]')
  if (link && !e.metaKey && !e.ctrlKey && !e.shiftKey && !e.altKey) reveal(link.hash)
})
window.addEventListener('hashchange', () => reveal(location.hash))
// Use the section in view when switching languages, even after scrolling past a deep link.
const menuLinks = all('#navigation a[href^="#"]')
const chapters = all('main > section[id]')
const languages = all('a[hreflang]')
let currentChapter
function markChapter() {
  const line = window.innerHeight * .32
  const section = chapters.find(el => {
    const box = el.getBoundingClientRect()
    return box.top <= line && box.bottom > line
  })
  // A tall viewport can show the entire last section below the tracking line.
  const atEnd = window.scrollY + window.innerHeight >= document.documentElement.scrollHeight - 2
  const id = atEnd ? chapters.at(-1)?.id : section?.id
  if (id === currentChapter) return
  currentChapter = id
  for (const link of menuLinks) {
    if (link.hash === '#' + (id === 'performa' ? 'engine' : id)) link.setAttribute('aria-current', 'location')
    else link.removeAttribute('aria-current')
  }
  for (const link of languages) link.hash = id || ''
}
let queued = false
function scheduleChapter() {
  if (queued) return
  queued = true
  requestAnimationFrame(() => {
    markChapter()
    queued = false
  })
}
window.addEventListener('scroll', scheduleChapter, {passive:true})
window.addEventListener('resize', scheduleChapter)
for (const el of all('details')) el.addEventListener('toggle', scheduleChapter)
for (const link of languages) {
  link.addEventListener('click', () => {
    const target = location.hash && document.getElementById(location.hash.slice(1))
    if (target?.open && target.getBoundingClientRect().bottom > 0 && target.getBoundingClientRect().top < innerHeight) {
      link.hash = location.hash
    }
  })
}

// The visible link keeps working without the Clipboard API or permission.
const copyButton = one('.mission-share button')
if (copyButton && navigator.clipboard?.writeText) {
  const link = one('.mission-share a')
  const label = copyButton.querySelector('span')
  const initial = label.textContent
  let reset
  copyButton.hidden = false
  copyButton.addEventListener('click', async () => {
    clearTimeout(reset)
    try {
      await navigator.clipboard.writeText(link.href)
      copyButton.classList.add('copied')
      label.textContent = indonesian ? 'Tautan disalin' : 'Link copied'
    } catch {
      const field = document.createElement('input')
      field.readOnly = true
      field.value = link.href
      field.size = field.value.length
      const prompt = document.createElement('label')
      prompt.textContent = indonesian ? 'Salin tautan ini secara manual' : 'Copy this link manually'
      prompt.append(field)
      link.textContent = indonesian ? 'Buka portofolio' : 'Open portfolio'
      copyButton.replaceWith(prompt)
      field.focus()
      field.select()
      return
    }
    reset = setTimeout(() => {
      copyButton.classList.remove('copied')
      label.textContent = initial
    }, 3200)
  })
}

// One selected recording. Leave all poster links available when scripts are off.
const examples = all('.example')
const sections = examples.map(example => example.querySelector('button'))
function selectClip(index, scroll = false) {
  examples.forEach((example, i) => {
    sections[i].setAttribute('aria-expanded', String(i === index))
    sections[i].setAttribute('aria-disabled', String(i === index))
    example.querySelector('.example-inner').hidden = i !== index
  })
  if (scroll) {
    const top = examples[index].getBoundingClientRect().top
    if (top < mast.getBoundingClientRect().bottom || top > innerHeight * .6) {
      examples[index].scrollIntoView({block:'start', behavior:'instant'})
    }
  }
}
sections.forEach((button, index) => {
  button.disabled = false
  button.addEventListener('click', () => {
    if (button.getAttribute('aria-disabled') !== 'true') selectClip(index, true)
  })
})
selectClip(0)

const viewer = one('#viewer')
const video = viewer.querySelector('video')
const image = viewer.querySelector('img')
const title = one('#viewer-title')
const notes = one('#viewer-notes')
const videoFile = one('.video-file')
const fullSize = one('.full-size')
const clips = all('.play-demo')
let current = 0
let opener = null
function openViewer(picture) {
  viewer.classList.toggle('picture', picture)
  one('.clip-nav').hidden = picture
  videoFile.hidden = true
  video.hidden = picture
  fullSize.hidden = !picture
  image.hidden = !picture
  if (!viewer.open) viewer.showModal()
  viewer.scrollTop = 0
}
function playClip(index) {
  current = (index + clips.length) % clips.length
  const clip = clips[current]
  const label = sections[current].textContent.trim()
  title.textContent = label
  notes.textContent = (indonesian ? 'Rekaman tanpa suara. ' : 'Silent recording in Indonesian. ') +
    examples[current].querySelector('.video-description').textContent
  one('.current').textContent = (current+1) + ' / ' + clips.length
  one('.current').setAttribute('aria-label', label)
  videoFile.href = clip.href
  video.poster = clip.querySelector('img').src
  video.src = clip.href
  openViewer(false)
  // Platforms that disallow immediate playback still offer native controls.
  video.play().catch(() => {})
}
video.addEventListener('error', () => {
  if (video.hasAttribute('src') && video.error) videoFile.hidden = false
})
one('.prev').addEventListener('click', () => playClip(current - 1))
one('.next').addEventListener('click', () => playClip(current + 1))
if (typeof viewer.showModal === 'function') {
  for (const link of all('[data-demo], [data-image]')) {
    link.setAttribute('aria-haspopup','dialog')
    link.addEventListener('click', e => {
      if (e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return
      e.preventDefault()
      opener = link
      if (link.dataset.demo !== undefined) {
        playClip(Number(link.dataset.demo))
      } else {
        title.textContent = link.dataset.image
        notes.textContent = ''
        image.src = fullSize.href = link.href
        image.alt = link.dataset.image
        openViewer(true)
      }
    })
  }
}
// 'close' fires on a later task. Stop the decoder as soon as dismissal begins.
function pausePlayback() {
  if (!video.paused) video.pause()
}
viewer.addEventListener('cancel', pausePlayback)
viewer.addEventListener('submit', pausePlayback)
viewer.addEventListener('close', () => {
  if (viewer.open) return
  pausePlayback()
  video.removeAttribute('src')
  video.removeAttribute('poster')
  video.load()
  image.removeAttribute('src')
  // The browser can restore focus and accept another key before this event.
  if (document.activeElement === document.body || viewer.contains(document.activeElement)) {
    opener?.focus({preventScroll:true})
  }
  opener = null
})
viewer.addEventListener('click', e => {
  if (e.target !== viewer) return
  const bounds = viewer.getBoundingClientRect()
  if (e.clientX < bounds.left || e.clientX > bounds.right ||
      e.clientY < bounds.top || e.clientY > bounds.bottom) {
    pausePlayback()
    viewer.close()
  }
})
document.documentElement.classList.add('js')
// Some browsers follow the fragment before the demo list collapses.
// Align it with the final layout, preserving history restoration.
const target = reveal(location.hash)
if (target?.matches('main > section, main details') &&
    performance.getEntriesByType('navigation')[0]?.type !== 'back_forward') {
  target.scrollIntoView({behavior:'instant'})
}
markChapter()
