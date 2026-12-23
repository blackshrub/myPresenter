# Writing rules for the Indonesian guide and Help

The Indonesian guide pages (`docs/guide/id`) and the Indonesian answers of the assistant follow an adaptation of ASD-STE100 Simplified Technical English, Issue 9 of January 2025. The official standard exists only for English. `core/src/help/ste.rs` checks both languages. The examples below are in Indonesian, with their meaning in brackets.

## Sources

- ASD-STE100 Issue 9: 53 writing rules in nine sections and a dictionary of about 900 approved words. See [tcworld, ASD-STE100 Issue 9](https://www.tcworld.info/e-magazine/column/asd-ste100-issue-9-setting-a-standard-for-technical-documentation) and [Wikipedia, Simplified Technical English](https://en.wikipedia.org/wiki/Simplified_Technical_English). Wikipedia gives the sentence limits and the limit of six sentences per paragraph.
- Rule numbers and summaries: [rules for ASD-STE100 Issue 9](https://simplified-english.co.uk/rules-ste9.html).
- Words that are not approved, with their replacements: the dictionary at [ste.valaratomics.com](https://ste.valaratomics.com/dictionary/).
- Names in the interface: `ui/lib/l10n/app_id.arb`.

## Rules for English pages

| STE rule | What is checked |
| --- | --- |
| 1.1, 1.11, 9.4 | Use approved words. Use one word for one thing. Write interface names exactly as the app shows them. |
| 3.6 | Use the active voice. A procedure has no passive sentences. |
| 4.3 | Write complex text as a vertical list, and steps as a numbered list. |
| 5.1 | A sentence in a procedure has at most 20 words. |
| 5.2 | One sentence gives one instruction. |
| 5.3 | An instruction uses the imperative. |
| 6 | A descriptive sentence has at most 25 words. A paragraph has one topic and at most six sentences. |
| 7.2 | A warning comes before its step. |
| 8.5, 8.7 | Text in brackets counts as one word. So does a hyphenated word. |
| 9.3 | Do not use phrasal verbs. |

## Rules for Indonesian pages

1. **Sentence length.** The limits are the same: 20 words in a procedure and 25 in a description. A hyphenated word ("setia-Mu"), a key name ("Ctrl+Shift+N"), a number and text in brackets each count as one word.
2. **One instruction in one sentence.** Do not join two instructions with "dan", "lalu", "kemudian", "serta" or "atau" [and, then, after that, as well as, or]. Write "1. Tekan Ctrl+K." and "2. Ketik referensinya." and not "Tekan Ctrl+K lalu ketik referensinya." [Press Ctrl+K, then type the reference.]
3. **Imperative.** Use the base verb without a prefix: Tekan, Klik, Pilih, Ketik, Buka, Tutup, Kosongkan, Tampilkan, Urungkan, Seret [press, click, select, type, open, close, clear, show, undo, drag]. Do not use "silakan" or "mohon" [please]. A condition or purpose can come first, with a comma: "Untuk mengganti nama bagian, tekan Enter." [To rename a section, press Enter.]
4. **Active voice.** A procedure has no passive verb with di-: "Tekan F2." and not "F2 ditekan." [Press F2. / F2 is pressed.] In a description, use the passive only when the agent is unknown.
5. **Numbered steps.** Write each procedure as a numbered list with one step per number. A normal paragraph never holds two instructions. Give the result after the list, as a description.
6. **Warning first.** Put the warning before its step and start it with "Perhatian:" [Caution:].
7. **One term for one thing.** Use the terms in the app and no synonyms. Write interface names in bold, exactly as in the app: **Kosongkan semua** [Clear all]. Put names that a church chose, such as a song title, in quotation marks. Write key names as the app does: Spasi, Enter, Esc, F1, Ctrl+K.
8. **No figures of speech.** Do not use idioms, slang or words with two meanings.
9. **Paragraphs.** One topic and at most six sentences.

## Terms

The checker reads `ui/lib/l10n/app_id.arb`, so each bold name must be there. These are the main terms:

| Meaning | Indonesian term | Do not use |
| --- | --- | --- |
| on the screens now | tayang, LIVE | aktif |
| what Space shows next | berikutnya | pratinjau |
| make something next without showing it | siapkan | pilih |
| take one layer off the screens | kosongkan | hapus, bersihkan |
| the order of one service | rundown | playlist, setlist, daftar putar |
| a part of the service | segmen | header |
| one entry in the rundown | kartu | item |
| one full picture on a screen | slide | halaman |
| the way a card looks on each screen | tampilan, preset tampilan | look, tema |
| text for the people on stage | pesan | peringatan |

Use "hapus" [remove] only for removing something from the rundown or the Library.

## Checks

- The checker runs on each page in `docs/guide` (core test `every_guide_page_follows_the_writing_rules`) and on each answer of the assistant.
- The model rewrites an answer that breaks a rule once.
- A second check looks for signs of AI writing.
