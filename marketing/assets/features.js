'use strict'
// Without this script the page shows every feature. It adds the search, the place in the chapter list and the videos.
const all = (selector, from = document) => [...from.querySelectorAll(selector)]
const one = selector => document.querySelector(selector)
const plain = text => text.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replaceAll('’', "'")

const field = one('#find'), result = one('.result'), chapters = all('.chapter')
const index = chapters.map(chapter => ({ chapter, groups: all('.group', chapter).map(group => ({ group,
  rows: all('dl > div', group).map(row => ({ row, text: plain(row.textContent + ' ' + chapter.querySelector('h2').textContent) })) })) }))
function search() {
  const words = plain(field.value).split(/\s+/).filter(Boolean)
  let found = 0
  document.body.classList.toggle('searching', words.length > 0)
  for (const { chapter, groups } of index) {
    let here = 0
    for (const { group, rows } of groups) {
      let shown = 0
      for (const { row, text } of rows) { row.hidden = !words.every(word => text.includes(word)); shown += !row.hidden }
      group.hidden = !shown; here += shown
    }
    chapter.hidden = !here; found += here
  }
  result.textContent = !words.length ? '' : !found ? result.dataset.none : found === 1 ? result.dataset.one : result.dataset.many.replace('{n}', found)
}
one('.find').hidden = false
field.addEventListener('input', () => {
  search()
  // The answers start at the top of the list, also when the reader was further down.
  const layout = one('.layout').getBoundingClientRect().top
  if (layout < 0) scrollBy({ top: layout, behavior: 'instant' })
})
field.addEventListener('keydown', event => { if (event.key === 'Escape' && field.value) { field.value = ''; search() } })
const clear = () => { if (field.value) { field.value = ''; search() } }
for (const link of all('a[href^="#"]')) link.addEventListener('click', clear)
addEventListener('pageshow', () => { if (field.value) search() })

for (const button of all('.more')) button.addEventListener('click', () => {
  const open = button.getAttribute('aria-expanded') !== 'true'
  button.setAttribute('aria-expanded', open)
  document.getElementById(button.getAttribute('aria-controls')).classList.toggle('open', open)
})

const list = one('nav ul'), links = new Map(all('nav a').map(link => [link.hash.slice(1), link]))
const language = one('[data-language]'), away = language.getAttribute('href')
let current
const spy = new IntersectionObserver(entries => entries.forEach(mark), { rootMargin: '-25% 0px -74% 0px' })
function mark({ isIntersecting, target, boundingClientRect }) {
  // Above the first chapter no chapter is the current one.
  if (!isIntersecting && target === chapters[0] && boundingClientRect.top > 0) { links.get(current)?.removeAttribute('aria-current'); current = ''; language.setAttribute('href', away) }
  if (!isIntersecting || target.id === current) return
  links.get(current)?.removeAttribute('aria-current')
  current = target.id
  const link = links.get(current)
  link.setAttribute('aria-current', 'true')
  language.setAttribute('href', away + '#' + current)
  if (list.scrollWidth > list.clientWidth) list.scrollTo({ left: link.offsetLeft - (list.clientWidth - link.offsetWidth) / 2 })
}
for (const chapter of chapters) spy.observe(chapter)

// Videos play only while they are in view, and not for people who ask for less motion.
const videos = all('video'), still = one('.still')
let moving = !matchMedia('(prefers-reduced-motion:reduce)').matches
const seen = new Set()
const play = video => { if (moving && seen.has(video)) video.play().catch(() => {}); else video.pause() }
const label = () => { still.textContent = moving ? still.dataset.pause : still.dataset.play }
const view = new IntersectionObserver(entries => {
  for (const { isIntersecting, target } of entries) { seen[isIntersecting ? 'add' : 'delete'](target); play(target) }
}, { threshold: .25 })
for (const video of videos) view.observe(video)
still.hidden = false; label()
still.addEventListener('click', () => { moving = !moving; label(); videos.forEach(play) })
