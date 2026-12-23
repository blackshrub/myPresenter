'use strict'

const find = selector => document.querySelector(selector)
const cues = [...document.querySelectorAll('.cue')]
const screens = [...document.querySelectorAll('.output')]
const next = find('#next')
const previous = find('#previous')
const dialog = find('dialog')
const language = find('#language')
const status = find('[role="status"]')

// Only the position in this fixed sample travels with a language change.
let index, primary, hidden
function loadSample() {
  const state = /^#([1-5])-([0-2])-([0-7])$/.exec(location.hash)
  primary = state ? Number(state[2]) : 0
  hidden = state ? Number(state[3]) : 0
  showSlide(state ? Number(state[1]) - 1 : 0, false)
}

function showSlide(number, report = true) {
  index = number
  const cue = cues[index]
  const last = index === cues.length - 1
  const title = `${index + 1} / ${cues.length} · ${cue.querySelector('strong').textContent}`
  const lines = [...cue.querySelector('.cue-text').children].map(line => line.textContent)
  cues.forEach((el, i) => {
    if (index === i) el.setAttribute('aria-current', 'step')
    else el.removeAttribute('aria-current')
  })
  for (const screen of screens) {
    const current = screen.querySelector('.current')
    current.firstElementChild.textContent = lines[0]
    current.lastElementChild.textContent = lines[1]
  }
  find('.screens').dataset.cue = index
  const upcoming = find('.upcoming')
  upcoming.hidden = last
  upcoming.lastElementChild.textContent = last ? '' : cues[index + 1].querySelector('.cue-text span').textContent
  find('#step').textContent = title
  if (!index && document.activeElement === previous) next.focus({preventScroll:true})
  previous.disabled = !index
  next.firstElementChild.hidden = last
  next.children[1].hidden = !last
  updateScreens()
  if (report) status.textContent = [title, ...lines, find('#hint').textContent].join('. ')
}

function updateScreens() {
  screens.forEach((screen, i) => {
    const off = Boolean(hidden & (1 << i))
    screen.dataset.position = i === primary ? 0 : i === 0 ? primary : i
    screen.querySelector('.enlarge').disabled = i === primary
    screen.classList.toggle('cleared', off)
    screen.querySelector('.picture').setAttribute('aria-hidden', off)
    const control = screen.querySelector('.visibility')
    control.firstElementChild.hidden = off
    control.lastElementChild.hidden = !off
    const action = control.children[Number(off)].textContent.trim()
    control.title = `${action} · ${screen.dataset.name}`
    control.setAttribute('aria-label', control.title)
  })
  const hint = find('#hint')
  const guidance = index === 1 && primary === 1 ? hint.dataset.stage
    : index === 2 && primary === 2 ? hint.dataset.broadcast : cues[index].dataset.hint
  hint.textContent = hidden ? hint.dataset.restore : guidance
  language.hash = `${index + 1}-${primary}-${hidden}`
}

screens.forEach((screen, i) => {
  const visibility = screen.querySelector('.visibility')
  screen.querySelector('.enlarge').addEventListener('click', event => {
    primary = i
    updateScreens()
    if (!event.detail) visibility.focus()
    status.textContent = screen.dataset.name
  })
  visibility.addEventListener('click', () => {
    hidden ^= 1 << i
    updateScreens()
  })
})
cues.forEach((cue, i) => cue.addEventListener('click', event => {
  showSlide(i)
  // Keep the result in view after choosing a slide low on a phone.
  if (event.detail && find('.screens').getBoundingClientRect().top < 0) {
    find('.screens').scrollIntoView({block:'start'})
  }
}))
previous.addEventListener('click', () => { if (index) showSlide(index - 1) })
next.addEventListener('click', () => {
  if (index === cues.length - 1) {
    primary = 0
    hidden = 0
    showSlide(0)
  } else showSlide(index + 1)
})
find('#setup').addEventListener('click', () => dialog.showModal())
dialog.addEventListener('click', event => {
  if (event.target !== dialog) return
  const box = dialog.getBoundingClientRect()
  if (event.clientX < box.x || event.clientX > box.right ||
      event.clientY < box.y || event.clientY > box.bottom) dialog.close()
})

// Preserve native activation when someone tabs to a button. After a pointer
// selection, Space continues the service instead of repeating that click.
let pointerControl = null
document.addEventListener('pointerdown', event => { pointerControl = event.target.closest('button') })
document.addEventListener('keydown', event => {
  if (event.key === 'Tab') pointerControl = null
  if (event.defaultPrevented || dialog.open || event.ctrlKey || event.altKey || event.metaKey || event.shiftKey) return
  const space = event.key === ' '
  if (space && event.target.closest('button,a') && event.target !== pointerControl) return
  if (!space && event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return
  event.preventDefault()
  if (event.repeat) return
  if (event.key === 'ArrowLeft') previous.click()
  else if (index < cues.length - 1 || space) next.click()
})
window.addEventListener('hashchange', loadSample)
loadSample()
