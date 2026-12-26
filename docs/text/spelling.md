# Indonesian spelling in myPresenter

Status: research merged to main (684bbaf); the net wired into the core, the API and the UI on branch
`ejaan-net`, 2026-12-11, with the owner's decisions of the same day. Not merged.

The owner wants every slide standard and correct ("baku"), including text staff type in a hurry on Sunday
morning. This document compares the options, recommends one, lists the rules with their sources, gives the
counts for the church's library and describes how the check works on new input. The engine is
`engine::spelling` (engine/src/spelling.rs). Its rules and word lists are data in `data/spelling/`.

## Recommendation

Use our own rule engine in the Rust core, built on open word lists: the LibreOffice Hunspell dictionary for
Indonesian, the words of TB, TB2 and BIMK, a small list of KBBI spellings, names from the Bibles, and the
church's own lines. The first review can correct raw lyrics. After a manual edit, the operator selects
**Refine Lyrics** and decides which suggestions to accept. Typing and saving preserve the manual edits.

Why:

- It is the only option that handles the church's own forms: "kasih-Mu", elisions like "s'mua", TB's
  "sorga", names like Kalvari. Hunspell flags 1,955 elisions in the library. The small language models undo
  elisions and turn "hatiku" (my heart) into "hati-Ku" (God's heart).
- It is the only option precise enough to change text without asking. Its automatic rules made 2,834 changes
  in the library and every one I checked was right. On the hand-checked sample, 43 of 43 were right.
- It runs inside the core: about 0.2 ms per text box, 60 ms to load, 10 MB of memory, 1.4 MB of data, no
  network, no GPU. It works the same on a new PC without ProPresenter.

A local language model stays out for now. Measured below, it is too noisy for automatic use and too noisy
even as a prep-time proofreader. LanguageTool has no Indonesian. Sipebi, the official tool of Badan Bahasa,
runs only on Windows from a closed program and could not be measured here (see the table).

## Options measured

Measured on the church's library (1,340 presentations, 7,770 text boxes) and on a hand-checked sample of 300
boxes (200 lyric, 60 from the Ayat library, 40 from Others and PPT; fixed seed). I read every sample box and
marked 49 errors. For the di-/ke- rules I labelled every case in the whole library: 60 prepositions glued to
the next word and 17 prefixes written apart. Speeds are on this server; the church PC is faster for the
models.

| Option | di-/ke- rules (77 errors in the library) | Other errors (49 in the sample) | False alarms | Speed per box | Size | Runs in the Rust core |
| --- | --- | --- | --- | --- | --- | --- |
| Own rule engine (`engine::spelling`) | 75 found: 66 changed by itself, all right; 9 more as suggestions. 1 wrong suggestion ("dimampukan") | 45 of 49 found; 43 automatic changes, all right | Automatic changes: none on elisions, names or archaic words. Unknown-word suggestions in the library: 12 of 40 wrong ("cahya", "penjunan", "pemuridan") | 0.2 ms | 1.4 MB data, 10 MB memory | Yes |
| Hunspell id_ID through spellbook 0.4.2 | Flags all 60 glued forms as unknown words and offers the split for 48; misses all 17 prefixes written apart | 26 of 49 flagged, 11 with the right fix; 27 of 479 flags are errors (6 %) | In the library: 1,955 elisions, 143 names, many valid passives ("disayang", "dikenang") | 0.05 ms to check, 17 ms per suggestion | 470 KB | Yes, as a word list inside our engine |
| Hunspell id_ID through zspell 0.5.5 | Like spellbook, no suggestions | 24 of 49; 25 of 600 flags | Rejects valid words ("kemuliaan", "keselamatan"): its affix support is incomplete | 0.005 ms | same | Yes, but less complete |
| LanguageTool 6.8 | No Indonesian module: the source tree (latest tag v6.8) has modules for 35 languages, none of them Indonesian | not applicable | | | | No (Java server) |
| Sipebi (Badan Bahasa) | Not measured | Not measured | | | | No |
| Qwen3.5 4B (local, Ollama, Q4_K_M) | 30 of the 76 in its test set found, 7 wrong fixes | 20 of 49; 341 suggestions, about 24 valid (7 %) | 64 elisions written out, 35 possessives turned into God's pronoun, English lines translated | 3.4 s (median, 4 at a time on a T4) | 3.3 GB, about 4.4 GB GPU memory | No: a separate model server |
| Gemma 4 E4B (local, Ollama, Q4_K_M) | 41 of 76 found, 5 wrong fixes | 16 of 49; 137 suggestions, about 19 valid (14 %) | 29 elisions written out, 17 possessives turned into God's pronoun | 1.3 s | 6.6 GB file, about 5 GB GPU memory | No |
| Qwen3.5 9B (local) | Not finished: beside the other services on this server's T4 it ran partly on the CPU, and 60 boxes took more than 18 minutes | | | | 6.6 GB file | No |

Notes on the rows:

- Hunspell is good at one thing: telling a known word from an unknown one. The engine uses it for that,
  together with the Bible word lists, and never shows its raw flags.
- The models were told the church's rules in the prompt (God's pronouns with a hyphen and a capital, keep
  elisions, keep TB spellings, do not touch English). They broke those rules anyway. On the owner's real-word
  case, "Biarlah serial hati", Gemma flagged "serial" but proposed "seluruh"; Qwen missed it.
- Sipebi: the public sample project (github.com/ian5666987/Sipebi-Mini-Sample) wraps the same closed
  editing program as the official Sipebi and has a command-line analyser. It needs .NET Framework on Windows.
  Under Mono on this server its module constructor fails, which points to protection against tampering. On
  the church PC it would run, but lyrics would have to pass through GitHub to get there, which the rules for
  this work forbid. Its published list of checks covers KBBI non-standard words, bound forms, conjunction
  commas, capitals at sentence start and a few number forms. It has no general typo check and no notion of
  the church's forms. If the owner wants its numbers, an encrypted run on the PC is possible.
- Kateglo (dictionary content CC BY-NC-SA, last updated 2014) was not used: KBBI data is newer.
- Other candidates checked and not used: Indonesian grammar-correction models on Hugging Face (CASTLE,
  syauqie/castle-gec, lists no downloadable files; Nestech/spell-correction-base is from 2023). A grammar
  model trained on formal prose would meet the same elision and pronoun problems as the chat models.

## Word lists and their licences

| Source | Used for | Licence |
| --- | --- | --- |
| LibreOffice `id_ID` Hunspell dictionary, 2022.09.21 | known words, affixes | LGPL-3.0 (SPDX line in the affix file) |
| LibreOffice `en_US` Hunspell dictionary (SCOWL) | telling English lines and words apart | SCOWL licence, permissive (README in `data/spelling/hunspell/`) |
| TB, TB2, BIMK in `data/bibles/` | known words, what is written apart after "di", names | already in the repo; only a word list with counts is derived |
| KBBI (Badan Bahasa), through a scraped copy on Hugging Face (Lyon28/kamus-besar-bahasa-indonesia) | 40 spelling pairs typed into `house.json` by hand | KBBI data belongs to Badan Bahasa; commercial use is not allowed. This church tool is never sold, and only the 40 pairs are kept, not the dictionary |

## The rules and their sources

Pages opened on 2026-12-11. The EYD V site moved from ejaan.kemdikbud.go.id to ejaan.kemendikdasmen.go.id.

- Preposition "di", "ke", "dari": "Kata depan, seperti di, ke, dan dari, ditulis terpisah dari kata yang
  mengikutinya." Examples include "Di mana dia sekarang?", "di mana-mana", "ke luar kota".
  https://ejaan.kemendikdasmen.go.id/eyd/penulisan-kata/kata-depan/
- Prefix di-: affixed words are written joined ("Kata yang mendapat imbuhan ... ditulis serangkai"; example
  "dijual"). https://ejaan.kemendikdasmen.go.id/eyd/penulisan-kata/kata-turunan/
- Reduplication: written with a hyphen ("anak-anak", "berjalan-jalan"); a compound repeats its first part
  ("rak-rak buku"). Same page, section 2.
- A capitalised word with a bound form takes a hyphen ("non-Indonesia", "pro-Barat"): same page, rule 1c. The
  hyphen page gives "ciptaan-Nya" as an example of joining a capitalised element.
  https://ejaan.kemendikdasmen.go.id/eyd/penggunaan-tanda-baca/tanda-hubung/
- God: capital letters for names of God, "termasuk sebutan dan kata ganti Tuhan", with the examples
  "jalan-Nya" and "Engkau". https://ejaan.kemendikdasmen.go.id/eyd/penggunaan-huruf/huruf-kapital/
- Pronouns: "ku-" and "kau-" are written joined to the next word ("kujual", "kaubaca"); "-ku", "-mu", "-nya"
  joined to the word before; "kau" that is not bound stands alone ("Kau masih muda").
  https://ejaan.kemendikdasmen.go.id/eyd/penulisan-kata/kata-ganti/
- Particles: "-lah", "-kah", "-tah" joined; "pun" apart, except in a fixed list (walaupun, meskipun,
  ataupun, sekalipun and ten more). https://ejaan.kemendikdasmen.go.id/eyd/penulisan-kata/partikel/
- Ellipsis: three dots, spaced inside a sentence ("Maju ... jalan!"); four at the end of a sentence.
  https://ejaan.kemendikdasmen.go.id/eyd/penggunaan-tanda-baca/tanda-elipsis/
- Dash: the em dash (U+2014) without spaces in the examples.
  https://ejaan.kemendikdasmen.go.id/eyd/penggunaan-tanda-baca/tanda-pisah/
- KBBI marks non-standard spellings with an arrow to the standard one, for example "sorga → surga".
  https://kbbi.kemendikdasmen.go.id/entri/sorga

TB, the church's Bible, keeps older spellings that KBBI calls non-standard: "sorga" (244 times in TB, "surga"
never), "mujizat", "nafas", "kuatir", "hutang", "mezbah", "goncang", "taufan". These go to the owner (below).

## Automatic or suggestion

The threshold for a rule to change text by itself: at least 99.5 % precision, and no wrong change among all
of its hits in the library.

Why 99.5 %: the library holds 2,834 automatic changes over 7,770 boxes, about one change in every third box.
New and edited slides add perhaps 50 boxes a week, so about 20 automatic changes a week. At 99.5 %, one of
them is wrong about every ten weeks, and it is logged and undone with one key. At 99 %, it would be every five
weeks, on a screen the congregation reads. A missed fix costs less: the pre-service check still lists it.

What the numbers can prove: no error in n hits means, at 95 % confidence, an error rate below 3/n. Only rules
with 600 or more clean hits prove 99.5 % that way. So a rule with fewer hits applies by itself only when it
also changes nothing a person could mean otherwise: whitespace, a character form, a listed spelling, a listed
name, or an apostrophe added or moved with the letters unchanged. Rules that guess from open word classes
(any noun, any verb, any unknown word) stay suggestions until they collect enough clean hits.

Caveat: I adjusted several rules while labelling the same library (each fix is noted in the table), so these
precisions describe the library they were tuned on. The change log measures the real rate on new input: an
Undo is a wrong change.

### Automatic rules (every hit in the library labelled)

| Rule | What it does | Hits (boxes) | Right |
| --- | --- | --- | --- |
| space.edge | spaces and tabs at the start or end of a line | 1,253 (1,032) | 1,253 |
| god.hyphen | "kasihMu" becomes "kasih-Mu", the church's form | 528 (450) | 528. Three more were words where "-nya" is no pronoun ("segalaNya", "s'lamaNya", "tiada taraNya"); they are now excluded and suggested in lower case |
| punct.apostrophe | ’ ‘ ` ´ ′ become one apostrophe, including "‘tuk" | 362 (291) | 362 |
| elision.missing | "slalu", "Karna", "tlah", "pnuhi" become "s'lalu", "Kar'na", "t'lah", "p'nuhi" (lyrics only) | 118 (104) | 118. A first version guessed any vowel and made "me'ng" from "meng"; it now only restores a dropped "e" between consonants |
| char.hidden | zero-width spaces (83), tabs inside a line (10), U+2005 spaces (4) | 97 (44) | 97 |
| ref.case | "yesaya 9:1-6 tb" becomes "Yesaya 9:1-6 TB" | 89 (61) | 89 |
| di.split | "dimana", "dihadapan-Mu", "Kemanapun", "keatas" become "di mana", "di hadapan-Mu", "Ke mana pun", "ke atas" | 58 (57) | 58 |
| phrase.compound | "Maha tinggi" becomes "Mahatinggi"; "airmata", "dinihari", "tri tunggal" | 57 (54) | 57, after the rule stopped forcing a capital ("di tempat maha tinggi" is lowercase in TB) |
| punct.quotes | curly double quotes become straight | 50 (27) | 50 (the form is an owner question) |
| name.case | "yesus", "kalvari", "natal" get their capital | 47 (38) | 47. A short Bible name ("Tou") matched a Mandarin line; names under four letters left the list |
| replace.kbbi | "tahta", "bertahta", "Mempraktekkan", "DIPERSILAHKAN", "mahluk" | 47 (47) | 47 |
| punct.ellipsis | "…" and runs of five dots become "..." | 26 (10) | 26 |
| space.double | two or more spaces inside a line | 21 (17) | 21 |
| space.before_punct | "Haleluya !" | 15 (12) | 15 |
| replace.shorthand | "yg", "bnyk", "Tgl", "rb", "karna" in announcements | 10 (6) | 10 |
| space.after_comma | "biaya,hanya" | 10 (9) | 10 |
| caps.slip | "TUhan", "pUJIAN", "dipujI", "YAng" | 8 (8) | 8 |
| di.join.suffix | "di tinggikan", "di adakan" become "ditinggikan", "diadakan" | 8 (8) | 8 |
| di.join.root | "di siksa", "di puji", "di sesah" become "disiksa", "dipuji", "disesah" (owner, 2026-12-11) | 8 (7) | 8; none of the 1,091 prepositions in the library joined |
| replace.typo | "berserta", "Mujikzat", "besinar", "tahkta" | 6 (6) | 6 |
| space.list_number | "5.Memberikan" | 5 (5) | 5 |
| particle.join | "Dia lah", "terkabul lah", "Atau pun" | 5 (5) | 5 |
| god.case | "kepada-MU" becomes "kepada-Mu" | 4 (4) | 4 |
| elision.misplaced | "Br'i", "Ka'rna", "mem'bri", "Jurusl'amat" become "B'ri", "Kar'na", "memb'ri", "Jurus'lamat" | 4 (4) | 4 |
| space.paren | "( Tidak" | 4 (4) | 4 |
| number.unit | "150ribu" | 1 (1) | 1 |
| approved | "Biarlah serial hati" becomes "Biarlah setiap hati" (owner-approved 2026-12-11) | 1 (1) | 1 |

### Suggestions (held), with measured precision

| Rule | Example | Hits | Right | Why held |
| --- | --- | --- | --- | --- |
| proclitic.join.suffix | "Kau berikan" to "Kauberikan" (EYD; TB writes "Kauberikan" 41 times) | 111 | 111 | an owner question: the library writes it apart |
| proclitic.join.root | "Kau tebus" to "Kautebus" | 64 | 46 (72 %) | "Kau tetap", "ku jadi", "ku takut" are not bound forms |
| line.caps | a lowercase line start in a song whose lines are capitalised | 101 | not labelled | a consistency hint |
| god.lowercase | "kasih-mu" to "kasih-Mu"; "Raja-ku" to "Rajaku" | 62 | 61 | "-mu" can mean a person ("lorong glap-mu") |
| caps.word | "CARA hidupku" | 41 | 2 to 8 | mostly emphasis, headings, church names; songs only since 19 December 2026, because other text has abbreviations ("ISO" became "Iso") |
| typo.unknown | "kapadaku", "Memuluhkan", "keterbasanku", "indahnnya" | 40 | 28 (70 %) | first version flagged 161 with 30 right; pinyin, English and affixed forms are now recognised |
| redup.space | "Tinggi tinggi" | 31 | 3 | repetition is usually sung on purpose |
| punct.dash | a spaced hyphen or a spaced en dash between words | 32 | form question | owner picks the dash |
| punct.double | "Halleluya.." to "Halleluya..." | 30 | most | sung pauses; "la..la" is on purpose |
| name.held | lowercase "tuhan", "allah" | 24 | 21 | TB writes "allah" for other gods ("segala allah") |
| god.not_pronoun | "segalaNya" to "segalanya" | 10 | 4 clear, 6 in a Trinity hymn ("Ketiga-Nya") | reverence may be meant |
| di.split.noun | "dibangsa" to "di bangsa" | 2 | 1 | dictionaries miss some passives ("dimampukan") |
| elision.unknown | "ku'miliki" | 3 | 1 | English forms like "flow'rs" |
| punct.paren | an unbalanced parenthesis in a box | 2 | 0 | the pair spans two slides |
| realword.library | "serial" where other slides have "setiap" | 1 | 1 | the first version flagged 10 with 1 right |
| lines.blank | blank lines at the start or end of a box | 1 | | moves text on screen |

Not active until the owner decides: TB's spellings against KBBI (`replace` entries with rule `tb` in
house.json).

### On the hand-checked sample (300 boxes, 49 errors)

The engine found 45 of the 49 errors: 43 with automatic changes (all right) and 2 as suggestions. The four
misses: "‘tak" (an apostrophe on a whole word), "excelcis" in a Latin line, a lowercase "kau" for God that
needs context, and "Hutang ku" (a separated "-ku"). One wrong suggestion: "pemuridan" is a real church word.

## The church's library

Counts from `spelling_report` over the imported library (no
lines are quoted there).

- 7,770 text boxes: 6,551 lyric, 823 scripture, 396 other (announcements, liturgy).
- 2,069 boxes get at least one automatic change (2,834 changes); 486 boxes have suggestions (563).
- Typography: spaces at a line's edge in 1,032 boxes; double spaces 17 boxes; a space before punctuation 12;
  no space after a comma 9; a space inside parentheses 4; doubled marks 13 boxes (30, all "..");
  ellipsis "…" in 9 boxes against "..." in 27; apostrophe variants in 291 boxes against straight apostrophes
  in 1,300; curly quotes in 31 boxes against straight in 148; dashes between words in 21 boxes (spaced
  hyphen 8, spaced en or em dash 13); hidden characters in 44 boxes; unbalanced parentheses 2 boxes.
- God's pronouns: 534 glued forms ("kasihMu"; 6 of them together with another fix), 4 in capitals
  ("kepada-MU"), 62 lowercase after a hyphen.
- di/ke: 60 prepositions glued (incl. 6 with "ke"), 17 prefixes written apart.
- Elisions: 164 elided words in lyrics. Only 2 are elided in two different ways once the apostrophe form is
  made one; 126 of the 164 also appear written out in full ("t'lah" 137 times and "telah" 120). Elisions
  without an apostrophe: 118. Misplaced apostrophes: 4.
- Names in lower case: 47. Caps Lock slips: 8. Shorthand: 10. Known typos: 6, plus 28 found by the
  unknown-word check.
- Scripture: see below. Pronoun swaps: see below.

## Scripture slides

"(TJB)" in the presentation names (298 of the 400 Ayat presentations) means LAI's Terjemahan Baru, our TB:
of the scripture boxes that contain verse text, 621 match TB word for word, 12 match TB2 and 1 BIMK.

The check compares a slide literally with the verses around its reference, ignoring only whitespace, line
breaks, verse numbers and speaker labels ("Pemimpin:", "Jemaat:"). It picks the translation the slide is
closest to, so a TB2 slide is checked against TB2 and never gets TB's text forced onto it.

| Result | Boxes |
| --- | --- |
| Exact TB | 621 |
| Exact TB2 | 12 |
| Exact BIMK | 1 |
| Close to TB but different | 22 |
| Close to TB2 but different | 5 |
| Close to BIMK but different | 1 |
| Not close to any verse we have | 19 |
| Reference or label only | 142 |

The 22 boxes that differ from TB: 15 wording changes (liturgy edits like "umat-Nya" for "Israel", "Namun"
for "Tetapi"), 5 punctuation, 4 missing and 3 extra words, 3 capitals ("Tuhan" for TB's "TUHAN"), and 2
typos ("egala", "bsebab"). The owner decided that any difference from TB is an error. Each one is a
suggestion with TB's wording as the fix, so the operator replaces the box in one step. The built-in Bible
inserts TB's exact text for new scripture slides.

## Pronoun swaps: detect, verify, guard

"-Mu" typed as "-ku", or "-Nya" and "-mu" swapped, changes who a line speaks about. Both forms are words, so
no dictionary sees it, and nothing here corrects it automatically.

Detect (offline). Lines that match once the pronoun suffix is masked:

- Across the whole library: 11,727 lyric lines, 22 groups differ, 9 of them "-ku" against "-Mu" (the
  coordinator's count). Most are different songs that share a phrase ("Tuhanlah perlindunganku" against
  "Tuhanlah Perlindunganmu").
- Within one song: I grouped presentations into 892 song families (same title, or at least five identical
  lines; 143 families have copies). Only 5 groups differ inside a family. One is a Caps Lock slip
  ("mengajarkU", fixed automatically). Three look like verses that change on purpose ("Dia baik bagiku" and
  "bagimu"; "Yesus mencariku" and "mencarimu"). One needs a person: "Sangat Besar Anugrah-Nya" has
  "anug'rah-Mu" five times and "anug'rah-Nya" once.
- The heuristic "a line that addresses God but ends in -ku where a matching line has -Mu" flagged 3 lines,
  and all 3 were right as written. It has no measured precision and is dropped.

Verify. A person decides, with the competing versions side by side, once per song. Web search is not a
reliable reference for these lyrics. Better sources: the official hymnals (Kidung Jemaat, NKB, PKJ) as
text, the worship team's lead sheets, or the publisher's lyric video linked for the reviewer.

Guard. A song confirmed this way is marked verified. Before an edit to a verified song is saved, the core
calls `spelling::pronoun_swaps(old, new)`. It returns each word whose pronoun suffix (ku, mu, Mu, nya, Nya)
or God-name capital (Tuhan, Dia, Kau, Engkau and others) changed, and the UI shows a quiet but clear warning
such as "this changes the meaning: Mu to ku". Writing "kasihMu" as "kasih-Mu" is not a swap.

## Owner decisions (2026-12-11)

The principle for every text decision: the internet reference first, then our guide (KBBI and EYD), and a
person only when there is neither or it is ambiguous. As little manual work as possible: the system
filters, checks and corrects by itself.

1. TB against KBBI ("sorga", "mujizat", "nafas", "kuatir", "hutang", "mezbah"): in lyrics and other text,
   the song's internet reference when one exists, otherwise KBBI ("surga"). Scripture stays exactly TB.
   Rule `replace.tb`, automatic; a reference that writes "sorga" keeps it.
2. ku- and kau- join a verb: "Kau berikan" becomes "Kauberikan". Automatic for -kan and -i verbs (111 of
   111 right); a bare root stays a suggestion (46 of 64 right).
3. An elision without its apostrophe gets one: "slalu" becomes "s’lalu".
4. Typographic forms: the apostrophe ’, quotes “ ”, the ellipsis …. Search treats them as the plain forms
   (SQLite's word splitter breaks words at all of them; a store test covers it).
5. A dash between words is the em dash without spaces, as EYD writes it.
6. A lowercase "kau" for God becomes "Kau" when the song's reference says so; without one it stays a
   suggestion for the adjudicator (rule `god.kau`, 96 in the library).
7. Every lyric line starts with a capital (rule `line.caps`).
8. The church has no digital hymnals; the lyric-reference stage looks for them online.
9. No Sipebi.
10. "di siksa" becomes "disiksa" by itself (ruling the same day). The rule: a word after "di" joins when it
    is a verb root, meaning its plain meN- form is in the Bibles or the library (menyiksa) and the glued
    form is too (disiksa), and it is not a place, time or position word (jalan, rumah, tempat, sisi, atas,
    dalam, depan, tengah, antara, sana, mana, hadapan, surga, bumi, dunia, salib, months, days and the
    words the Bibles write apart after "di"), not a name or a capitalised word, and carries no possessive
    ("di tangan-Mu"). Measured on every "di X" in the library (1,108): 16 of the 17 prefixes written apart
    are joined and none of the 1,091 prepositions is; no error in 1,108 cases puts the false-join rate
    below 0.3 % at 95 % confidence, under the 0.5 % the threshold allows. On the hand sample, none of
    its 50 "di X" (all prepositions) is joined. The one miss is "di brikan-nya", an elision typed without
    its apostrophe. Looser definitions failed: any meN- form, or meN- or ber-, also joined "di badai",
    "di titik" and "di sinar". A word whose glued form exists but that shows no plain meN- verb stays a
    suggestion (rule `di.join.weak`, no hits in the library).
11. Owner check on that miss ("Natal yang Indah": "damai kasih sukacita semua / di brikan-nya bagi kita",
    God gives): fixes chain. The apostrophe rule skipped "brikan-nya" because the attached "-nya" made it
    a hyphenated word; it now works part by part, which also fixes "sperti-Mu", "slama-lamanya",
    "karna-Mu" and "glap-mu" (5 new, all right). The rules then run again until nothing changes, at most
    `PASSES` (4) times, in a fixed order: the first pass gives "di b’rikan-nya", the second joins it to
    "Dib’rikan-nya". The library census now has all 17 prefixes written apart joined. Whether that "-nya"
    is God's is the reference's or the adjudicator's call: it is raised as a held item (`god.lowercase`,
    "Dib’rikan-Nya"), with the song title, the whole slide and the slides before and after.

    Chains in the library: 147 boxes need a second pass and 1 a third; none needs more. The real chains
    are an elision before the di- rule (the Natal line), "Mujikzat" to "Mujizat" to "Mukjizat" (2),
    "mezbahMu" to "mazbah-Mu" (1), "Janji-Nya lah" to "Janji-Nyalah" (1), "200rb" (shorthand, then the
    number's space, 1) and a hidden character before a spacing fix (7). Most second passes are a line's
    first word getting its capital after another fix changed it. An apostrophe and a fix in the same
    word now go in one pass (10 words that needed two before).

With these decisions the net makes 6,263 automatic changes in 3,772 of the 7,770 boxes when the library
first passes through it (line capitals 1,728; apostrophes 1,708; God's hyphen 522; KBBI forms 149; ku/kau
joins 111; quotes 77; ellipses 71; dashes 32; and the measured rules above). 414 held items remain, in 342
boxes, for the adjudicator and the pre-service check.

## How it works

myPlan and myPresenter use the same lyric rules. A wording request can wait up to five seconds for the
dictionary to load. Live commands can continue. The engine checks a copy of each line and combines changes
that overlap. For example, the first suggestion for `di bangkit kan` at the start of a line is
`Dibangkitkan`. Each suggestion points to the original text. The local checks use the same reference
result throughout the review.

`api::Library::apply_presentation_with` skips automatic corrections when an operator edits songs, liturgy
or one-time rundown text. A speaker's file (PDF, PowerPoint, Canva) is never checked or corrected: its
words are the speaker's (owner, 19 December 2026, `net::speakers_own`). The following behavior applies to
other editable documents and imports.

- typed text (`SetSlideText`), also on air: the words that are finished are corrected, never the word still
  being typed (the text after the last space or punctuation) and never the trailing space;
- whole documents (`Replace`): paste, imports through the API, structural edits; every box is corrected;
- the ProPresenter import (`mypresenter --import`) corrects the imported library before it is stored and
  prints how many corrections it recorded;
- a library already in the store goes through once at the cutover: `spelling_pass --store library.db
  --data data --write` (without `--write` it only counts). The core must not be running.
- paste calls the same `engine::spelling::net::correct_presentation`.

### One language per song

The rules read Indonesian, so `House::song` first decides the language of the whole song. A short line cannot
tell: "Yo canto" or "Tu mérites" have no word that only one language has. The song is Indonesian when at least
60 % of its words are known to the Indonesian list (50 % in a text below 20 words). It is English when three of
four other words are English. All other songs are foreign and
keep their words, capitals, spaces and marks: French has a hard space before "!", and Thai and Hindi use invisible marks
between or inside words. Only tabs, double spaces, spaces at the end of a line and an open bracket are reported.
A box that is clearly Indonesian, such as a translation, still follows the Indonesian rules.

Measured on 26 December 2026. The church's library has 6,722 findings. The change removed 21 and added none: dots
in two Latin songs, the word "slido", and hidden characters in one English song. Then 300 passages of four verses
from a public-domain Bible for each of 12 languages:

| Language | Read as Indonesian | Language | Read as Indonesian |
| --- | --- | --- | --- |
| Czech | 14 | Hawaiian | 1 |
| Spanish | 11 | Portuguese | 1 |
| Vietnamese | 2 | Chinese, Dutch, French, German, Italian, Romanian, Swahili | 0 |

Malay still counts as Indonesian: the two share most of their words.

Scripture is never corrected word by word. A box is scripture when it has a reference line or reads like a
verse of its presentation's reference; MakeScripture's slides always end with their reference, so its TB
wording is stored as it came. A scripture box that differs from its Bible gets a suggestion with that
Bible's wording. An announcement inside a scripture presentation ("Kejadian 1_1 (TJB)") is corrected like
other text. Before the Bibles have loaded, a scripture presentation is left alone.

The record. Each automatic change is kept with its presentation in the store (`Presentation.spelling`):
id, slide, text box, rule, position, before and after, and for an accepted item who decided it. The
newest 500 per presentation are kept. `PresentationChanged.corrections` carries what an edit changed, and
its ops carry the stored text, so clients need no spelling rules.

Undo. The op `UndoCorrections { ids }` puts back the exact text each correction replaced, wherever the
words stand now, and remembers the decision for that text box: the same rule does not change that text
there again. The status line shows "Spelling corrected in Indah RencanaMu: 2 places." with Undo (also
Ctrl+Z), never a dialog.

Held items. `GetSuggestions { presentation_id }` lists the held rules' items for one presentation, the
Bible comparison included, without the ones decided against. `ApplySuggestion` (an item as received)
applies one as an edit with a record; `RejectSuggestion` decides against one, so the text stays and it is
not listed again. They are not a queue for a person: the adjudicator below decides them at prep time, and
only what nobody can decide confidently shows in the pre-service check. Such an item never blocks
anything; the text stays as typed.

The adjudicator (designed on branch `lyricref`). `engine::spelling::net::Adjudicator` receives the
presentation and its held items (`Held`: the item with the rule that raised it, the song title, the whole
slide, and the slides before and after), and answers per item: accept or reject, a confidence from 0 to
1, and a reason. `adjudicate(net, presentation, bibles, judge,
min_confidence)` applies accepts at or above the threshold with a record (the reason goes into
`decided_by`, and Undo works as for any correction), remembers rejects, and leaves the rest. A pronoun
change in a verified song is left to a person. No model is called here.

Private text. A box that is not a song or scripture (announcements, prayer lists, liturgy with names), or
any box with a phone or account number or an e-mail address, is marked `private`. The owner decided on
2026-12-11 that the church's texts hold nothing private, so the mark stays as data only: these items go to
the adjudicator like any other. A web reference is looked up for songs only; for other text the model decides
from the house rules.

The lyric reference. `Presentation.reference` holds a verdict from the lyric-reference stage: the source
(a URL, or a hymnal and number), the words it writes as they are (`keep`: "sorga" stays when the song's
reference writes it), and preferred forms (`prefer`: "kau" to "Kau"), which apply before the house rules
as rule `reference`. The stage sets it with the op `SetReference`; an empty source removes it.

Verified songs. `SetVerified(true)` marks a song checked against a hymnal, a lead sheet or the publisher's lyrics. An edit that changes a
pronoun suffix (ku, mu, Mu, nya, Nya) or a capital for God in it is answered with
`CONFIRM_MEANING_CHANGE` and the words that change; the client sends it again with
`confirm_meaning_change` once the operator confirms. Writing "kasihMu" as "kasih-Mu" is no change of
meaning.

Approved corrections survive a re-import: `approved` in `data/spelling/house.json` holds the exact phrase,
its replacement, who approved it and when, and applies on import and on every edit. The first entry is the
owner's "Biarlah serial hati" to "Biarlah setiap hati" (Joy to the World), approved 2026-12-11. The report
lists approved phrases that no longer occur anywhere.

House rules are data. A spelling pair, a name, a place word, a compound, an approved phrase, a rejected
suggestion, the house typography, and the switch between automatic and suggestion are edits to
`house.json`, with no code change.

The editor (Edit workspace, `ui/lib/edit`). The field applies each correction the core lists, one at a
time, so the cursor moves only with the words in front of it. The core protects the word being typed only
at the end of a box, so an automatic change that touches the cursor (the space just typed at the end of a
line, which `space.edge` takes off; a word cut short by the 1-second pause) is held back from the field,
and the next send carries the field's text. Held suggestions are underlined; Alt+Enter accepts the one
under the cursor or moves to the next, "Keep as typed" rejects it. Ctrl+Z right after a correction undoes
it in the core, as the status line's Undo does. A change to ku, mu, Mu, nya or Nya in a verified song
("Verified", the owner's "Kunci") shows a bar over the lyrics with "Keep my change" and "Put the words
back"; nothing of that song is sent until the operator chooses.

Paste lyrics (`ProposeSong`) sends the pasted text through `correct_presentation` and lists the
corrections next to the proposed slides. The saved song is that corrected text, so those corrections are
not in its record and have no Undo after saving; the text can be edited in the editor like any other.

Not built yet: the pre-service check (designed by the UI lead). The adjudicator is in `tools/lyricref`
(docs/text/lyric-references.md).

## What I could not verify

- The language models on the church PC (RTX 3080 Ti beside vMix): measured only on this server's shared T4.
  Qwen3.5 9B did not fit there beside the other services; 60 boxes took more than 18 minutes and I stopped it.
  The PC's 12 GB would hold it, next to vMix's share; not tried.
- Sipebi, for the reasons above.
- The precision of the automatic rules on new input: they were tuned on this library. The Undo log will show
  the real rate after the first weeks.
- The new rules from the owner's decisions (line capitals, typography, KBBI forms, ku/kau joins) apply by
  decision; I checked their samples by eye, not every hit.
- The wiring on the church PC: the API tests and the real-core tests ran on this server only. Nothing on
  the PC was rewritten; the cutover pass is a command for later.
- Live typing in the operator UI was tested on this server only: `ui/test/integration/edit_test.dart` types
  into the Edit workspace against the real core and the church's library. Not on the church PC.
- Whether "Ketiga-Nya" in the Trinity hymn and "anug'rah-Nya" in "Sangat Besar Anugrah-Nya" are meant: both
  need a person who knows the songs.
- The KBBI pairs come from a scraped copy of KBBI on Hugging Face; I checked the ones used against the
  KBBI website only for "sorga".

## Files

- `engine/src/spelling.rs`: the engine and its tests (cases from the library).
- `engine/src/spelling/net.rs`: the net on presentations: correct, record, undo, accept, reject,
  suggestions, the adjudicator interface, private text, the lyric reference.
- `engine/src/bin/spelling_pass.rs`: the cutover pass over a store.
- `api/src/library.rs` (`apply_presentation_with`), `api/src/server.rs` (GetSuggestions),
  `api/proto/mypresenter/api/v1/api.proto` (Correction, UndoCorrections, LyricReference, the new ops).
- `ui/lib/state/show.dart` (the note and its Undo), `ui/lib/state/live_edit.dart` (`applyCorrections`).
- `engine/src/bin/spelling_report.rs`: runs the library through the engine without changing it;
  `--check` runs single lines.
- `data/spelling/house.json`: rules (automatic or not), word lists, approved and rejected corrections.
- `data/spelling/bible-words.txt`, `bible-di-apart.txt`: made by `tools/spelling-bench/make_bible_words.py`.
- `data/spelling/hunspell/`: the two dictionaries and their sources.
- `tools/spelling-bench/`: the Hunspell bench, the model runner (`llm/run_llm.py`, local models only) and the
  measurement scripts with my labels (`measure/`). Library text, the sample and the full findings stay in a
  scratch folder on the server.
