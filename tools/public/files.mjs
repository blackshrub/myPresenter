// What may never reach the public repository.
import fs from 'node:fs'
import path from 'node:path'

// Files by name. They are in .gitignore too; this also catches `git add -f`.
export const privateFile = file => /^data\/bibles\/(?!(?:KJV|CUVS|CUVT)\.json$)[^/]+\.json$|(^|\/)(google-services\.json|expo-owner|own-server\.sh|local-words\.txt)$|^(notes|site)\/|^\.(?!git)[^/]+\//.test(file)

// Addresses and accounts of our own servers, one per line in a file that is not in git. Someone else's clone has none.
const words = path.join(import.meta.dirname, 'local-words.txt')
export const secrets = fs.existsSync(words) ? fs.readFileSync(words, 'utf8').split('\n').filter(Boolean) : []
// E-mail addresses that may stay: ours, invented ones, links that only look like one in tests, and authors in the licences of fonts and dictionaries.
export const email = /[\w.+-]+@(?!(?:[\w-]+\.)*(?:example(?:\.\w+)?|test|invalid|local|localhost)\b)[\w-]+\.[a-z]{2,}(?:\.[a-z]{2,})*/gi
export const emailOk = (file, address) => address === 'privacy@gerejaku.org' || /@(canva\.link|docs\.google\.com|youtube\.com|errors\.gkbj\.org)$/.test(address) || /licen[cs]e|notice|OFL|README_en_US|hunspell|\.lock$|lock\.yaml$|assets\/fonts/i.test(file)
