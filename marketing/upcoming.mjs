// What is on `main` and not yet in the app that people can download. The pages mark it, so that they never
// promise what a visitor cannot find. The mark goes away by itself when a newer version is published.

/** The public version, for texts that are written without the download feed. Raise it after each release. */
export const released = '0.4.43'

/** The name of a feature row, or the file of a guide page, and the last public version that does not have it. */
const after = {
  'Songs from other programs': '0.4.26',
  'Bible translation from a file': '0.4.26',
  'Instant search in a large library': '0.4.26',
  'Last picture stays through a crash': '0.4.26',
  'Lyrics on green for a switcher': '0.4.26',
  'SDI with key and fill': '0.4.26',
  'Camera behind the lyrics': '0.4.26',
  'MIDI and OSC': '0.4.26',
  'Stream Deck through Companion': '0.4.26',
  'Rundown in pictures': '0.4.27',
  'Next slide as a picture': '0.4.27',
  'Slides fill the centre': '0.4.27',
  'Panels beside the slides': '0.4.27',
  'Verses of the sermon': '0.4.27',
  'Line art backgrounds': '0.4.28',
  'Single ProPresenter files': '0.4.29',
  'The next card below': '0.4.30',
  'Colours for song sections': '0.4.30',
  'Free Bibles to download': '0.4.30',
  'Songs in any language': '0.4.30',
  'Slide breaks in every script': '0.4.30',
  'Google Slides link': '0.4.30',
  'Chinese Bible in both scripts': '0.4.29',
  'Book names in 15 languages': '0.4.29',
  'Smooth monitors in the browser': '0.4.34',
  'New passcode': '0.4.34',
  'Fast from far away': '0.4.40',
  '23-bring-songs': '0.4.26',
  '24-camera': '0.4.26',
  '25-midi-osc': '0.4.26'
}

const number = version => version.split('.').reduce((sum, part) => sum * 1000 + Number(part), 0)
export const upcoming = (name, version = released) => name in after && number(version) <= number(after[name])
/** A sentence for the version that has something, and one for the time before. */
export const since = (name, version, now, soon) => upcoming(name, version) ? soon : now
