# Lyric references: which sources to trust, and what decides by itself

Measured 2026-12-11 on the 70 songs the church used since 2026-09-10 (from ProPresenter's last-used dates; the
71st entry, "contoh", is an example slide and was skipped) plus 12 more songs so that Sunday-school songs and
English songs with Indonesian lines are represented. Tool: `tools/lyricref`. Lyrics are quoted only as the
differing words with two words around them.

## The owner's two questions

1. **"Ketiga-Nya yang Esa" (Doxology, "Hormat Bagi Allah Bapa").** Use **Ketiga-Nya yang Esa**: capital N, with
   the hyphen, "Esa" capitalised. Both songs are in Kidung Puji-Pujian Kristen (KPPK, © Seminari Alkitab Asia
   Tenggara): our Doxology matches KPPK 53 word for word, and verses 1 and 3 of our "Hormat Bagi Allah Bapa"
   match KPPK 391. KPPK writes "Ketiga-Nya yang Esa" in both
   ([KPPK 391](https://alkitab.app/KPPK/391), [KPPK 53](https://alkitab.app/KPPK/53), the same on
   [kidung.web.id](https://www.kidung.web.id/KPPK/391) and
   [GKY Sydney](https://www.gkysydney.org/lagu-kppk/2017/8/19/kppk-53-doxology)). The older hymnal Puji-Pujian
   Kristen writes "KetigaNya" (PPK 16 on [kidung.co](https://www.kidung.co/Puji-Pujian_Kristen_(PPK)_16_-_Doksologi)).
   So "KeTiga-Nya" (a Shift slip) and "Ketiga-nya yang esa" (verse 2 of "Hormat") are wrong. Verse 2 itself comes
   from PPK 10, not KPPK. House rule `god.not_pronoun` lists "ketiga" in `nya_words` and proposes "ketiganya"; for
   these two songs the reference wins, as the owner's order says. Both adjudicator models rejected the rule's
   proposal.
2. **"Sangat Besar Anugrah-Nya", chorus "Dan kasih-Mu tak berhenti / Sangat besar anug'rah-Mu".** Keep **-Mu**. The
   verses are KPPK 335 word for word, and KPPK 335 is only the hymn: it has no chorus
   ([KPPK 335](https://alkitab.app/KPPK/335), [GKY Sydney](https://www.gkysydney.org/lagu-kppk/2017/8/19/kppk-335-sangat-besar-anugrah-nya)).
   The chorus is an Indonesian version of the "My Chains Are Gone" chorus; I found no published text with these
   lines (searches for "Yesusku Kau tebusku" and "kasih-Mu tak berhenti" return nothing like it), so it is most
   likely the church's own translation. Inside the chorus the -Mu is consistent: the line before it says "Oh
   Yesusku, Kau tebusku", so the chorus speaks to Jesus, and "kasih-Mu", "anug'rah-Mu" follow. Changing them to
   -Nya would break the address. Both models kept -Mu with confidence 0.88 to 0.92.

Also settled: "di siksa" becomes "disiksa" (main now joins it by itself; the adjudicator, asked before that change,
accepted it at 0.96), and "dib'rikan-nya" in "Natal yang Indah" becomes "dib'rikan-Nya" (accepted at 0.86 and
0.85: the slide before says what God gives).

## Summary

- **Coverage.** 67 of the 70 songs have at least one reference online. Web pages found through search hold 64 of
  them, LyricFind's public search 51, LRCLIB 32, hymnal and songbook sites 32. Missing: two Indonesian
  translations of English songs ("ON THAT DAY", "Krituslah Harapanku") and one hymn in a version no site has.
- **Who was wrong.** Across the 70 songs the references differ from our text in 260 places. We were wrong in 21
  (in 10 of them the case of a pronoun for God: nine lowercase where God is meant, one capital where the song
  addresses a star), the reference was wrong in 14, our version deliberately differs in 54 (other translations,
  arrangements, repeats), 1 is a house-style spelling choice and 12 stay open. In the other 158 places a single
  site differed while two or more agreed with us; in a sample of 30 of those the site was wrong or showed another
  version every time.
- **Web consensus works, single sources do not.** A difference that two or more references share, with no
  hymnal keeping our words, was right 13 times out of 13 (one of them, "mujizat", by the owner's rule that the
  reference beats KBBI; KBBI writes "mukjizat"). Single sites carry typos ("s'tap", "Suraya",
  "exelsis", "jalankuku"), lowercase every pronoun, mix chords into the text, or show another version.
- **The adjudicator.** Claude Opus 5.5 decided the 96 open items with checkable answers: 94 right. At confidence
  0.8 or more it decided 80 of them, all right; the other 16 stay as typed and go to the pre-service check (6 of
  those would change meaning, so a person looks at them). Claude Sonnet 5.5: 87 right, 2 wrong at 0.8 or more.
  Opus costs about USD 0.015 per song (median 3.8 s); Sonnet USD 0.006 (1.9 s).
- **Recommendation.** References first (hymnal sites, then web consensus), Opus 5.5 at confidence 0.8 for what
  they leave open (Opus 5.6 since 22 December 2026), a person only for meaning changes the model is unsure of. LyricFind, Musixmatch and Genius are
  not needed.
- **Search without an account.** The church PC searches DuckDuckGo itself, free and without a key; Claude's web
  search tool runs only when that finds nothing, at about USD 0.12 a song. No Brave account.
- **In the core.** The stage now runs as a prep job on a low-priority thread of the core (branch lyricref-core):
  playlist songs at start, edited songs once typing settles, never a song on air. Its verdicts are exact places
  (this box, these words), so a change in one line or across several words is kept as decided, and a hymnal's
  "Ketiga-Nya yang Esa" stays. The key is read from Windows Credential Manager.

## How the measurement ran

For each song the tool searched, aligned and compared:

- **LRCLIB**: its search API by title; the closest record counts.
- **Hymnal wiki**: kidung.co (SABDA), MediaWiki search by title, then the hymn's verse fields.
- **Web consensus**: two searches through a SearXNG container on this server ("<title> lirik" and the first line
  in quotes), then up to six lyric pages from different sites, read only where robots.txt allows. Sites whose
  terms forbid automated reading (YouTube, Spotify, Musixmatch, Genius, LyricFind, Smule, Facebook) are skipped.
- **LyricFind**: its public site search by title. It returns the title, artist and the first lines; those lines
  were compared with ours. The full lyric pages were not read (see terms below).

Comparison: every group of our song (verse, chorus) is aligned word by word with the whole reference, so verse
order, repeats and extra verses do not matter. Before comparing, case, punctuation, line breaks, chord lines and
repeat markers ("2x", "Reff:", "Kembali ke Reff") are ignored; elisions equal the full word (s'mua = semua,
t'rima = terima, 'Kau = Engkau, ku = aku); spacing variants are equal (ku datang = kudatang); the case of God's
pronouns is kept apart (kasih-Mu is not kasihmu). Lines wholly in parentheses under English lines are Indonesian
translation lines: they are left out of the comparison and reported as a count.

A difference applies by itself only when at least two references agree on it, they are the majority of the
references holding that part, the change is the same word in another form (a typo, a case, a pronoun), one
reference matches at least 85 % of what it holds, and no hymnal site keeps our words. Added or dropped words and
other words never apply by themselves: "kekal" for "baka" may be the church's own version. A lone site against
two or more that keep our words is ignored. Everything else goes to the adjudicator.

## Coverage per source

| Group | Songs | LyricFind (search) | LRCLIB | Hymnal or songbook site | Web: 1+ page | Web: 2+ pages | Any |
|---|---|---|---|---|---|---|---|
| Used since 2026-09-10 | 70 | 51 | 32 | 32 | 64 | 58 | 67 |
| Contemporary Indonesian | 38 | 35 | 24 | 12 | 36 | 35 | 38 |
| Hymns (KJ, KPPK, NP, KPRI and others) | 22 | 11 | 5 | 19 | 21 | 19 | 21 |
| Sunday school | 9 | 6 | 5 | 3 | 8 | 8 | 8 |
| English | 4 | 4 | 2 | 0 | 3 | 2 | 4 |
| English with Indonesian lines | 5 | 2 | 3 | 0 | 5 | 4 | 5 |
| Indonesian translations of English songs | 4 | 0 | 0 | 0 | 2 | 0 | 2 |
| All 82 measured | 82 | 58 | 39 | 34 | 75 | 68 | 78 |

"Hymnal or songbook site": kidung.co, alkitab.sabda.org, alkitab.app, kidung.web.id or alkitab.mobi. alkitab.app
also carries contemporary songbooks, which is why 12 contemporary songs count. A page counts when it holds at
least a quarter of our words (a medley's one hymn counts). Where a reference was found, the median closeness was
100 % for LRCLIB and for the best web page.

Time per song (first run, nothing cached): LRCLIB 1.9 s, kidung.co 0.6 s, web consensus 6.8 s median and 26 s at
most. Everything is cached afterwards, so a second check of the same song costs nothing.

## What the references got wrong

- SABDA's transcriptions (kidung.co, alkitab.sabda.org, gema.sabda.org share them): KJ 99 "Suraya" for "Surya",
  KJ 2 with a line doubled. They are still the best free KJ source.
- LRCLIB (crowd-sourced, anyone can publish): "jalankuku", "menggelegar" where KJ 120 has "menggegar", other
  artists' versions ("Amazing Grace" by another choir).
- Lyric blogs: "s'tap", "exelsis", "Bernyayi", "Kalvary", chord names inside the text, pronouns in lowercase
  throughout ("Darahmu", "Padamu"), and other versions presented as the song.
- LyricFind's search lines are good for finding the song and its first lines ("terbilang", "mengagumkan" agreed
  with the web majority), but they include user submissions and headers such as "LYRIK".

What we got wrong, in short: lowercase pronouns for God ("kebenaran-mu", "roh-mu", "kau" in "Engkaulah Tuhan";
four in "S'lamanya Kau Tuhanku"; "nama-mu" in "Nyanyi dan Bersoraklah"), a capital where the song addresses the
star of Bethlehem ("sinarMu" in "Seribu Lilin": the adjudicator caught that, my own first verdict missed it),
real-word typos ("hari" for "hati", "Kan" for "Kau"), plain typos ("menggagumkan", "Takhlukkan", "Kunaikan",
"tahkta") and KBBI spellings (napas, takhta, surga).

## Web consensus and the search behind it

**Google's lyrics panel.** Google licenses the panel text and does not scrape it ([Google, 2019](https://blog.google/products/search/how-we-help-you-find-lyrics-google-search/));
the provider is LyricFind ([Digital Trends, 2016](https://www.digitaltrends.com/web/google-lyricfind-partnership/)).
There is no API for the panel. Search APIs and SearXNG return titles, links and snippets, not the panel.
Reading Google result pages with a program is against Google's terms (they forbid automated access that ignores
robots.txt, and `google.com/robots.txt` disallows `/search`), and it is blocked in practice: SearXNG's Google
engine got "access denied" on its first query from this server. I did not try further.

**Search backends.**

| Backend | Key | Result here |
|---|---|---|
| SearXNG (self-hosted, tested in a throwaway container, removed afterwards) | None | Works, but fragile: of its engines only "google cse" and Yahoo answered; DuckDuckGo and GMX asked for a CAPTCHA, Qwant and Google refused, PrivacyWall rate-limited, Bing gave unrelated results. "google cse" was suspended for too many requests after about twenty test queries, so the whole measurement ran on Yahoo. |
| DuckDuckGo HTML and lite pages, searched by the core itself from the church PC | None | Measured from the church PC through a workflow on the 70 songs: 77 searches, all answered, no CAPTCHA and no block. Pages holding the song for 61 of the 70 songs, two or more for 57 (SearXNG from this server earlier: 64 and 58). 8.9 s a song (median; 22 s at most), 11 minutes for all 70. From this server's datacenter address DuckDuckGo asked for a CAPTCHA after about ten searches. |
| Claude API web search tool (fallback) | The adjudicator's key | USD 10 per 1,000 searches, and the result text counts as input tokens. Measured from this server on 15 of the songs with Opus 5.5: about 24,000 input tokens for the two searches of a song, so USD 0.12 a song, 2.5 s; pages holding the song for 12 of the 15. |
| Brave Search API | Account (sign-up) | Dropped: the owner prefers no new account. USD 5 per 1,000 searches with USD 5 of free credit a month. |
| Google Programmable Search JSON API | Not available | Closed to new customers, ends on 1 January 2027. |

**The free search, from the church PC.** The core searches DuckDuckGo's HTML page itself (its lite page when the
first does not answer): the title with "lirik" first, the first line in quotes only when the title finds no page
with the song, one search every 8 seconds, ten minutes of quiet after a CAPTCHA, answers cached. The workflow
`lyricref-search-check` ran it on the church PC at idle priority on the 70 songs: every one of the 77 searches
was answered, with no CAPTCHA. Pages that hold the song came back for 61 songs (two or more for 57), against 64
and 58 for the SearXNG run from this server. The nine it missed: the two Indonesian translations of English songs,
the two versions of "Suci, Suci, Suci" sung in English, and "Pandanglah Pada Yesus", "Kami Memuji Kebesaran-Mu",
"TERPUJILAH NAMA YESUS", "Sampai Kapan Pun", "Kasih Allah". For those the stage asks Claude's web search, which
found pages for 12 of 15 songs in its own test; the hymns among them are also on alkitab.app, which the stage
now reads directly. From this server's datacenter address DuckDuckGo blocked after about ten searches, which is
why the search runs on the church PC.

**Consensus compared with the other sources.** Web consensus found 64 of the 70 songs; LRCLIB 32. For hymns the
hymnal sites matter more than the count of pages: they hold the published wording, and several blogs agreeing
with each other can still be wrong ("berlutut" on three blogs, "bertelut" in KPPK). Consensus breaks when sites
change layout (the page text is read generically and aligned, so layout changes cost little) or when the search
engines block the searcher (that happened within one run). LyricFind would be the licensed alternative, but its
API is not available without a contract (below), and its public pages may not be read by a program.

## Hymnal sources, by trust

1. The printed hymnals: Kidung Jemaat, Pelengkap Kidung Jemaat and Kidung Keesaan (YAMUGER), Nyanyikanlah Kidung
   Baru (GKI), Kidung Puji-Pujian Kristen (SAAT). No official full-text edition is online.
2. [alkitab.app](https://alkitab.app/KPPK/391) (the Alkitab app's songbooks: KPPK, KJ, PKJ, NKB, KK, PPK, NP,
   KPRI and more), with the copyright line of each book. Its robots.txt allows search and reference use
   (`Content-Signal: search=yes, ai-train=no, use=reference`). Many of the church's hymns follow KPPK, which
   kidung.co does not carry, so this is the most useful hymnal source for this church.
3. [kidung.web.id](https://www.kidung.web.id/KPPK/391): KK, KJ, NKB, PKJ, KPPK; matched alkitab.app wherever both
   had a hymn.
4. SABDA: [kidung.co](https://kidung.co/Kidung_Jemaat_2) (a MediaWiki with an API: KJ, PKJ, NKB, KK, KPRI, NP,
   PPK) and [alkitab.sabda.org](https://alkitab.sabda.org/resource.php?res=kidung_jemaat) (KJ 1-478, NKB). Wide
   coverage, some transcription errors.
5. Church websites with hymn texts (GKY Sydney for KPPK, GKI congregations for KJ).
6. hymnary.org: its only hymnal tagged Indonesian is Sound the Bamboo (STB2000, Christian Conference of Asia,
   2000). It has no KJ, PKJ or NKB, and it answers programs with a browser check. STB2000/287 is "O God Our
   Father (Ya Allah Bapa)", not "Hormat bagi Allah Bapa".

## The adjudicator, measured

The cases: the 98 open questions the reference stage left in the 82 songs, plus the held house-rule items of
Doxology, "Hormat Bagi Allah Bapa" and "Natal yang Indah", "di siksa" and the two "Sangat Besar" chorus pronouns:
108 items in 48 requests, one request per song. 12 items have no checkable answer (for example two versions of
"Satu Injil"); 96 count. Each request holds only what the owner listed: the song's lyric text with notice lines
withheld, the reference excerpts with their source, the house rules in short, and per item the rule, our words,
the proposal and the slide with its neighbours. The instructions are cached between requests.

| | Claude Opus 5.5 | Claude Sonnet 5.5 |
|---|---|---|
| Right, all 96 | 94 (97.9 %) | 87 (90.6 %) |
| Decided at confidence 0.8 or more | 80, all right | 69, 2 wrong |
| Left for the pre-service check at 0.8 | 16 (6 change meaning) | 27 (5 change meaning) |
| Cost per song request | USD 0.015 | USD 0.006 |
| Latency, median and 90th percentile | 3.8 s, 9.1 s | 1.9 s, 3.5 s |
| Tokens, 48 requests | 82,805 in (50,880 more read from cache), 19,308 out | 82,805 in (49,820 from cache), 10,298 out |

Opus's two mistakes were at confidence 0.6 and 0.65 (it preferred the KPRI wording of "Pandanglah Pada Yesus" over
the church's version), so the 0.8 threshold kept them out. Sonnet's two mistakes at 0.8: it kept "sinarMu" where
the song addresses the star, and changed KPPK's "bertelut" to "berlutut".

**The six items a person would see.** At 0.8, six of the checkable items would change meaning and stayed below
the threshold, so they stay as typed and go to the pre-service check. Opus's verdicts:

| Song | Ours → proposed | Opus | Reason it gave | My verdict |
|---|---|---|---|---|
| Hormat Bagi Allah Bapa (house rule) | *Ketiga-nya* → *Ketiganya* | reject, 0.60 | "The KPPK hymnal reads Ketiga-Nya; 'ketiganya' goes against the hymnal" | right; the stage now writes *Ketiga-Nya* by itself, so this item no longer reaches the model |
| Hanya Oleh Darah Yesus | Luput dari *hukuman* → *dosaku* | reject, 0.70 | "the church's own stanza ... its wording stays" | right |
| Hanya Oleh Darah Yesus | *Yang dapat s'lamatkanku hanyalah darah-Nya* → *S'lamat suci hidupku ...* | reject, 0.75 | "the church's own verse line" | right |
| Ku Percaya Pada Yesus - Viona | firman-Nya yang *kekal* → *baka* | reject, 0.60 | "artist arrangement (Viona) with its own wording" | right |
| Pandanglah Pada Yesus | suram *Dalam* sinar → *oleh* | accept, 0.65 | "the KPRI hymnal reads 'oleh sinar kemuliaan-Nya'" | the church sings another version; below 0.8, so nothing changes |
| Terpujilah Allah | *berdosa dijanjikan-nya ...* → *terhina pun dijanji-Nya ...* | reject, 0.75 | "a different version of the line; one web reference" | right |

**Opus 5.6, 22 December 2026.** The stage has used Claude Opus 5.6 since 0.4.22, so the measurement was repeated
with the production request (effort medium). The cases were built again from the same library with the references
the web gave that day. 72 of the 96 checkable items came up again, each with the same proposal as before. The other
24 no longer reach the model: 12 show no difference with the references found that day, 11 are settled by the
references, and a house rule now settles "di siksa".

| | Claude Opus 5.6 |
|---|---|
| Right, 72 items | 70 (97.2 %) |
| Decided at confidence 0.8 or more | 63, all right |
| Left for the pre-service check at 0.8 | 9 (2 change meaning) |
| Cost per song request | USD 0.016 |
| Latency, median and 90th percentile | 3.0 s, 6.9 s |

Its two mistakes were at confidence 0.66 ("kekal" to "baka" in "Ku Percaya Pada Yesus - Viona") and 0.55
("Ketiga-nya" to "Ketiganya"), so the 0.8 threshold keeps them out. On these same 72 items Opus 5.5 was right every
time, both of these at 0.60; its two mistakes were in "Pandanglah Pada Yesus", which did not come up again. One run
each and two low-confidence items are too little to call either model better. What the stage relies on is the same for
both: no wrong decision at 0.8 or more. The threshold stays.

To repeat it: build the cases with `lyricref song --json` and `lyricref held --dry-run`, then run
`measure_adjudicator.py` with `tools/lyricref/testdata/adjudicator-truth.json`. Item ids count words in our own
text, so they stay valid while the library text does.

Two request details matter. With structured output (a JSON schema) Opus 5.5 answered one item and folded the
other fields into the reason; without the schema, told to answer in JSON and checked in code, it answered every
item. Sonnet worked with the schema in the first run, but less well once the reason came first. Both models now
get the same request: JSON as text, checked field by field. Prices are the Claude API rates of 2026-11-03 (Opus
5.5 USD 4 / 20 per million tokens in / out, Sonnet 5.5 USD 2 / 10).

Small local models were measured before for spelling (Qwen 4B, Gemma E4B: 7 to 14 % right, and they turned
"hatiku" into "hati-Ku"); they were not tried again here.

## How the stage plugs into the spelling net

The stage runs in the core as a prep job (`core::prep`), on a thread of its own at the lowest priority, never on
the frame thread:

- **Which presentations.** At start, every one in the playlists (the coming services); when a playlist changes,
  its items; when a presentation is created or edited, that one once it has been quiet for 20 seconds, so
  half-typed lines are not looked up. Songs (Song and SING) get web references and the model; other text, such
  as announcements, gets the model on the house rules' held items; scripture none. Text that was already checked
  is not checked again, and every download and every model answer is cached on disk, so a restart costs nothing.
- **What it does to a song** (`lyricref::stage::prepare`): look the song up (LRCLIB, kidung.co, alkitab.app,
  DuckDuckGo; Claude's web search only when nothing else holds the song), align, ask the adjudicator about what
  the references leave open, write the verdict into `Presentation.reference`, run the net over the song
  (`net::correct_presentation`: the reference first, then the house rules), and give the house rules' held items
  to the adjudicator (`net::adjudicate` with `lyricref::adjudicate::Claude`, confidence 0.8).
- **The verdict is positional.** `LyricReference.places` (new) says: in this box, the n-th occurrence of these
  words becomes those words. "hari" to "hati" in one line of a song that sings "hari" elsewhere, or a phrase, is
  kept exactly. `keep` lists the words a house rule would change but the reference writes as we do ("sorga" in a
  KJ hymn, "Ketiga-Nya" in KPPK); it now matches letter for letter except the first letter, so a Shift slip or a
  lowercase "-nya" is still fixed. The house style (typography, elisions, di- and ke-, a capital at the start of
  a line) applies to a reference's words too (`net::house_style`); spellings, God's pronouns and names give way
  to the reference. So "Ketiga-nya yang esa" becomes "Ketiga-Nya yang Esa" and never "ketiganya", and
  "di brikan-nya" becomes "Dib’rikan-Nya".
- **Changes reach the song like an edit.** The prepared song goes to the frame thread as `api::Command::Prepared`;
  it replaces the stored song only if nothing changed since (revision check), its event lists the corrections
  with their ids, so the operator sees "Spelling corrected in <song>" with Undo, and the store saves it. A song
  that is on air is held back until it leaves the air; the screens never change under the operator.
- **Held items.** Accepts below 0.8 stay held: the text stays as typed and the item is in the pre-service check.
  Rejects are remembered, so the rule does not ask again.
- **No key, no network.** Without the key the stage does not run and the core says so once at start. Without a
  network the job says so once, waits 30 minutes and tries again. Everything else works as before.

Privacy: the owner decided on 2026-12-11 that the church's texts hold nothing private. Announcements, prayer
lists and other text now go to the adjudicator as well; the `private` mark stays on held items as data only. A
web reference is looked up for songs only (Song and SING): for other text the model decides from the house
rules. Scripture follows TB and is not sent. Search engines get song titles and first lines only.

## What production needs

- **The Anthropic key in Windows Credential Manager.** The core reads the generic credential
  "myPresenter/anthropic" of the operator's user with CredRead (`core::secrets::anthropic_key`, shared with
  in-app Help); elsewhere, or without it, `ANTHROPIC_API_KEY`. The workflow `set-ai-key` (weekdays only) writes it
  from the repository secret ANTHROPIC_API_KEY with CredWrite; the value goes from the step's environment to the
  API call only, never to a command line, a file or the log. It is ready on branch lyricref-core and has not been
  run.
- **Search costs nothing** while DuckDuckGo answers the church PC. The fallback costs about USD 0.12 a song
  (Opus 5.5; a smaller model would make it about USD 0.02, the owner's choice).
- **Expected cost.** First pass over the playlists and the library: adjudicator about USD 3 to 10 once, plus the
  fallback for the songs the free search misses. After that, 5 to 20 checks a week: about USD 0.10 to 0.30 for
  the adjudicator and, at most, a few songs a week on the fallback (USD 0.12 each).
- **Nothing for LyricFind, Musixmatch, Genius or Brave.**

## When to follow the reference and when to ask

- **Follow by itself**: a typo, case or pronoun form that two or more references share and no hymnal contradicts
  (13 of 13 right here), and anything the adjudicator accepts at 0.8 or more (80 of 80 right).
- **Keep ours by itself**: a lone site against two or more that agree with us; added or dropped lines, repeats and
  sung syllables; Indonesian lines under English lines.
- **Own versions**: translations (ON THAT DAY, Satu Injil, Every Step), artists' arrangements ("Suci, Suci, Suci -
  Viona", "Ku Percaya Pada Yesus - Viona"), kids' versions and medleys. Nothing changes by itself in them: the
  85 % rule and "other words never apply by themselves" keep the reference out, and the adjudicator recognised
  them as own versions in most cases. A per-song "own version" mark, set once by a person, would make that
  certain.
- **A person**: only when the adjudicator is below 0.8 and the change alters meaning (ku/Mu/Nya, Kau/Dia, another
  word). Nothing waits on it: the text stays as typed and the item is listed in the pre-service check. In this
  test that was 6 of 108 items.

## Cost, terms and what needs an account

Pages opened on 2026-12-11.

| Source | Account or key | Cost | Terms that matter here |
|---|---|---|---|
| LRCLIB | None. Optional app registration for higher limits | Free | [API docs](https://lrclib.net/docs): no key, identify the client in `User-Agent`, about 90 requests a minute per IP for a named client. Anyone can publish lyrics through `POST /api/publish`, so the texts are crowd-sourced. No licence for the texts is stated. |
| kidung.co (SABDA hymnal wiki) | None | Free | MediaWiki API, no robots.txt. Site © Yayasan Lembaga SABDA, "All Rights Reserved"; the hymn texts belong to YAMUGER (KJ, PKJ, KK) and GKI (NKB). The same KJ and NKB texts are on [alkitab.sabda.org](https://alkitab.sabda.org/resource.php?res=kidung_jemaat). |
| LyricFind public site | None for search | Free to read | [Site terms](https://lyrics.lyricfind.com/terms): "Reproduction is prohibited unless otherwise stated" and "The Site is not to be used for any commercial purpose". Every page carries `tdm-reservation: 1` (text and data mining reserved). Lyric pages answer an automated client with a CloudFront 403. The site also takes user-submitted transcriptions. |
| LyricFind API | Search key and display key from LyricFind | Not published | No self-service sign-up: the [Lyric Display page](https://www.lyricfind.com/products/lyric-display) ends in a contact form. Music Story's partner page ([archived 2019](https://web.archive.org/web/20190916140954/https://developers.music-story.com/partners/lyricfind)) says use "is free for development purposes (LyricFind Evaluation License)" and commercial use goes through their sales address. |
| Musixmatch API | API key after registration | Basic USD 49 a month (500 lyric calls a day, no caching); Grow 199; Scale 499; Enterprise from USD 2,000 (the only plan that may cache lyrics) | [Pricing](https://www.musixmatch.com/pro/api/pricing) lists no free plan today; the "30 % of the lyrics" free key is the old developer plan. [API terms](https://about.musixmatch.com/apiterms): licence for non-commercial use unless agreed in writing (1.1, 2.2.1); no scraping of the site (2.2.4); "powered by Musixmatch" credit (2.1.5). [Getting started](https://docs.musixmatch.com/getting-started). |
| Genius | Client access token (account) | Free for non-commercial use | The API answers `401 This call requires an access_token`. [API docs](https://web.archive.org/web/20261030225208/https://docs.genius.com/): "Commercial use of the Genius API is not allowed without a license"; songs come back as metadata and annotations, not lyric text. [Terms](https://web.archive.org/web/20261210031513/https://genius.com/static/terms) (updated 2026-01-13): no "data mining, robots, scraping". genius.com itself answers bots with a challenge page. |
| YouTube descriptions | Google Cloud API key | Free quota: 100 `search.list` calls a day | [Quota costs](https://developers.google.com/youtube/v3/determine_quota_cost). The [YouTube terms](https://www.youtube.com/static?template=terms) forbid access "using any automated means (such as robots, botnets or scrapers)" outside the API. |
| SearXNG (self-hosted) | None | Free, runs anywhere Docker runs | It scrapes the engines it queries, so each engine's terms apply. From this server: Google "access denied" on the first query, DuckDuckGo and GMX CAPTCHA, Qwant "access denied", PrivacyWall "too many requests", Bing unrelated results, Brave broken links. Only "google cse" (the Programmable Search page widget) and Yahoo answered. |
| DuckDuckGo (html.duckduckgo.com, lite.duckduckgo.com) | None | Free | Both hosts' robots.txt allow all paths; the main host disallows /html and /lite. The [Acceptable Use Policy](https://duckduckgo.com/acceptable-use) forbids hacking, disrupting the service and reselling it; it says nothing against a few searches by a program. We send one search every 8 seconds and pause 10 minutes after a CAPTCHA. Bing, Yahoo, Mojeek, Qwant and Startpage disallow their search pages in robots.txt, so the core does not use them. |
| Claude API web search tool | The adjudicator's key | USD 10 per 1,000 searches plus tokens | [Web search tool](https://platform.claude.com/docs/en/agents-and-tools/tool-use/web-search-tool): "web search costs $10 USD per 1,000 searches, plus standard token costs for search-generated content". |
| Brave Search API | Account | USD 5 per 1,000 searches, USD 5 credit free each month | [Pricing](https://api-dashboard.search.brave.com/documentation/pricing). Not used: no new account. |
| Google Programmable Search JSON API | Not available | (existing customers: 100 free queries a day, then USD 5 per 1,000) | [Overview](https://developers.google.com/custom-search/v1/overview), updated 2026-11-19: "closed to new customers", discontinued on 1 January 2027. |
| Google's lyrics panel | No API exists | | Google licenses the panel text ([Google blog, 2019](https://blog.google/products/search/how-we-help-you-find-lyrics-google-search/): "we ... license the lyrics text from third parties", "We do not crawl or scrape websites"); the provider is LyricFind ([Digital Trends, 2016](https://www.digitaltrends.com/web/google-lyricfind-partnership/)); Musixmatch is not named as a Google supplier in anything I found. `google.com/robots.txt` has `Disallow: /search`, and the [Google terms](https://policies.google.com/terms) (effective 2026-07-30) forbid "using automated means to access content ... in violation of the machine-readable instructions on our web pages (for example, robots.txt files ...)". |

## The tool

`tools/lyricref` (Rust; `cargo build --release`). It only reads the library.

```
lyricref song "<presentation name>" --library library.json [--source lrclib,kidung,web] [--searx URL] [--json]
lyricref compare --ours ours.txt --ref ref.txt [--ref ...]
lyricref adjudicate --evidence song.json [--model claude-opus-5-6] [--dry-run]
lyricref held --library library.json --data data --name "<presentation name>" [--dry-run]
```

`song` prints, per source, how much of our song the reference holds and each difference with a few words around
it; pronoun differences are marked `!! PRONOUN`. `--dry-run` prints the request the adjudicator would get without
sending it. `measure.py` and `measure_adjudicator.py` reproduce the measurement (their outputs hold lyric
fragments and stay outside git).

## All 70 songs used since 2026-09-10

Found in: LF = LyricFind search (title and first lines match), LR = LRCLIB with how much of our song it holds,
web n = pages from web search that hold the song, songbook = a hymnal or songbook site. Each difference shows our
words in italics with the reference's reading after the arrow, then the verdict. "Applied by itself" marks the
changes the stage makes without the adjudicator. "contoh" (19 October) is an example slide, not a song.

| Song | Found in | Differences and verdicts |
|---|---|---|
| Gita Sorga Bergema 1 | LF, LR 69%, web 6, songbook | yang besar *Surya* Hidup yang → *Suraya*: reference wrong<br>Raja Mulia *Muliakan Tuhan*  → *(nothing)*: intended variant (our version or arrangement)<br>Menyembuhkan dunia *Di* naungan sayap-Nya → *Dalam*: reference wrong<br>4 more places where one site differs and the others agree with us (site wrong) |
| Doxology | web 4, songbook | 1 more place where one site differs and the others agree with us (site wrong)<br>House rule god.not_pronoun proposes *Ketiga-Nya* → *Ketiganya*; KPPK 53 writes *Ketiga-Nya*: rule wrong, keep ours |
| ON THAT DAY | none | none |
| Yesus Raja Damai 1 | LR 100%, web 4 | none |
| Natal di Hatiku | LF, LR 100%, web 6 | 2 more where one site differs and the others agree with us (site wrong) |
| Seribu Lilin | LF, web 6 | sorga Wartakan *kepada* dunia Kabar → *pada*: we are wrong (applied by itself)<br>kirimkan Di *hari* yang beku → *hati*: we are wrong (applied by itself)<br>Menyatakan kemuliaan *sorga* Wartakan kepada → *Surga*: we are wrong<br>**pronoun** Betlehem Kiranya *sinarMu* Bawa harapan → *sinarmu*: we are wrong<br>5 more places where one site differs and the others agree with us (site wrong) |
| Hai Siarkan Di Gunung | LF, LR 98%, web 6, songbook | Nyanyian bala *Surga* Gempita menggegar → *sorga*: spelling choice (KBBI surga; hymnals differ)<br>1 more place where one site differs and the others agree with us (site wrong) |
| Dari Pulau dan Benua | LF, LR 74%, web 6 | ria IN *EXcELSIS* DEO Glo → *exelsis*: reference wrong<br>ria in *excelsis* deo → *exelsis*: reference wrong<br>2 more places where one site differs and the others agree with us (site wrong) |
| Nyanyi dan Bersoraklah | LF, LR 98%, web 6, songbook | **pronoun** bergelora mendengar *nama-mu* Kubersuka atas → *nama-Mu*: we are wrong<br>6 more places where one site differs and the others agree with us (site wrong) |
| Harapanku | LF, LR 98%, web 6 | 2 more where one site differs and the others agree with us (site wrong) |
| Nama-Mu Dahsyat | LF, web 6, songbook | lautan menderu *Bernyanyi* bagi-Mu Mari → *Bernyayi*: reference wrong<br>Langit adalah *tahta-Mu* Tuhan Dalam → *takhta-Mu*: we are wrong<br>kaki-Mu Sungguh *menggagumkan*  → *mengagumkan*: we are wrong<br>3 more places where one site differs and the others agree with us (site wrong) |
| O Datanglah Imanuel - Xmas Eve | LF, web 5, songbook | berkeluh kesah *menantikan* penolongnya → *menanti*: unsure: a person decides<br>1 more place where one site differs and the others agree with us (site wrong) |
| Go Tell It On The Mountain 1 | LF, LR 100%, web 6 | 2 more where one site differs and the others agree with us (site wrong) |
| Engkaulah Tuhan 1 | LF, LR 89%, web 5 | **pronoun** waktu hidupi *kebenaran-mu* bukan dengan → *kebenaran-Mu*: we are wrong (applied by itself)<br>**pronoun** namun kar'na *roh-mu* yesus kau → *Roh-Mu*: we are wrong (applied by itself)<br>**pronoun** roh-mu yesus *kau* yang ku → *Kau*: we are wrong (applied by itself) |
| Besarkan Nama Tuhan | LF, web 5, songbook | menolong hidupku *Haleluya* Tuhan yang → *(nothing)*: intended variant (our version or arrangement)<br>besar tiada *terkira* Aku tak → *terbilang*: unsure: a person decides<br>2 more places where one site differs and the others agree with us (site wrong) |
| Sungai Sukacitamu | LF, web 6, songbook | **pronoun** dan bersuka *Puji-Mu* di setiap → *Puji Hu*: reference wrong<br>3 more places where one site differs and the others agree with us (site wrong) |
| Sgala Puji Syukur | LF, LR 100%, web 6, songbook | **pronoun** Tuhan Sebab *Kau* yang layak → *kaulah*: intended variant (our version or arrangement)<br>tinggikan Nama-Mu *Haleluya*  → *Haleluyah*: intended variant (our version or arrangement)<br>2 more places where one site differs and the others agree with us (site wrong) |
| Berbahagialah | LF, web 3 | Taurat Tuhan *Dan* yang merenungkannya → *(nothing)*: intended variant (our version or arrangement)<br>**pronoun** Dan yang *merenungkannya* Siang dan → *MERENUNGKAN FIRMAN-NYA*: unsure: a person decides<br>Pasti berhasil *Yesus cinta saya Yesus cinta kamu Yesus cinta semuanya Firman-Nya digenapi*  → *APA SAJA*: intended variant (our version or arrangement)<br>8 more places where one site differs and the others agree with us (site wrong) |
| Biar Bumi akan Berlalu | LF, web 5 | 4 more where one site differs and the others agree with us (site wrong) |
| Kau Rajaku | LF, LR 100%, web 5 | none |
| Hanya Oleh Darah Yesus | web 6, songbook | darah Yesus *Aku disempurnakan* hanya oleh → *Menjadi orang kudus*: intended variant (our version or arrangement)<br>Luput dari *hukuman* hanya oleh → *dosaku*: intended variant (our version or arrangement)<br>**pronoun** darah Yesus *Yang dapat s'lamatkanku hanyalah darah-Nya* Yesus → *S'lamat suci hidupku Hanya oleh darah*: intended variant (our version or arrangement)<br>Dosaku *diampuni* hanya oleh → *(nothing)*: intended variant (our version or arrangement)<br>darah Yesus *Tutur dan perbuatanku* hanya oleh → *Menjadi orang kudus*: intended variant (our version or arrangement)<br>**pronoun**  *Dosa dapat dihapus* hanya oleh → *dosaku*: intended variant (our version or arrangement)<br>Yesus Aku *disempurnakan* hanya oleh → *pulih dan sembuh*: intended variant (our version or arrangement)<br>darah Yesus *Tutur* dan perbuatanku → *aku pulih*: intended variant (our version or arrangement)<br>Tutur dan *perbuatanku* hanya oleh → *sembuh*: intended variant (our version or arrangement)<br>1 more place where one site differs and the others agree with us (site wrong) |
| Rayakan KasihMu | LF, LR 98%, web 6, songbook | Haleluya haleluya *oh* Haleluya haleluya → *(nothing)*: intended variant (our version or arrangement)<br>4 more places where one site differs and the others agree with us (site wrong) |
| SUCI SUCI SUCI | web 2, songbook | BAGI-MU S'GENAP *NAFAS* MULIAKAN-MU SURGA → *napas*: we are wrong<br>Mahakuasa Kami *dini hari memuji rahmat-Mu* Suci suci → *naikkan di pagi yang sepi*: intended variant (our version or arrangement)<br>Allah Tritunggal *patut dipuji*  → *(nothing)*: intended variant (our version or arrangement)<br>suci Allah *Mahakuasa Langit bumi semua memuji nama-Mu* Suci suci → *Mahatinggi Alam seluruhnya menyanyi tak henti*: intended variant (our version or arrangement)<br>Allah Tritunggal *patut dipujI*  → *(nothing)*: intended variant (our version or arrangement)<br>11 more places where one site differs and the others agree with us (site wrong) |
| Kuasa Salib-Mu | LF, web 5 | Mengalir di *kalvari*  → *Kalvary*: reference wrong<br>**pronoun** milik-Mu Tuhan *Darah-Mu* sucikanku Kuasa → *Darahmu*: reference wrong<br>5 more places where one site differs and the others agree with us (site wrong) |
| S'lamanya Kau Tuhanku | web 5 | **pronoun** dalam *anug'rah-mu* dalam naungan-mu → *anugrahMu*: we are wrong (applied by itself)<br>**pronoun** kudapat merasakan *kemuliaan-mu* tuhan → *KemuliaanMu*: we are wrong (applied by itself)<br>kuasa dari *taKhta-mu* membangkitkan rohku → *tahtaMu*: we are wrong (applied by itself)<br>**pronoun** anug'rah-mu dalam *naungan-mu* kudapat merasakan → *naunganMu*: we are wrong<br>3 more places where one site differs and the others agree with us (site wrong) |
| Tuhan yang Benar | LF, LR 100%, web 6, songbook | 3 more where one site differs and the others agree with us (site wrong) |
| Terpujilah Allah | LF, web 1, songbook | cemar sehingga *dib'rikan* Putra-Nya Kudus → *dib'rilah*: intended variant (our version or arrangement)<br>Orang yang *berdosa dijanjikan-nya beroleh anugerah saat* percaya → *terhina pun dijanji-Nya Sesaat*: intended variant (our version or arrangement)<br>2 more places where one site differs and the others agree with us (site wrong) |
| Suci, Suci, Suci - Viona | LF, web 2, songbook | bagi-Mu seg'nap *nafas* muliakan-Mu Surga → *napas*: we are wrong<br>Mahakuasa Kami *dinihari memuji rahmat-Mu* Suci Suci → *naikkan di pagi yang sepi*: intended variant (our version or arrangement)<br>Allah Tritunggal *patut dipuji*  → *(nothing)*: intended variant (our version or arrangement)<br>Suci Allah *Mahakuasa Langit bumi semua memuji nama-Mu* Suci Suci → *Mahatinggi Alam seluruhnya menyanyi tak henti*: intended variant (our version or arrangement)<br>Allah Tritunggal *patut dipuji*  → *(nothing)*: intended variant (our version or arrangement)<br>11 more places where one site differs and the others agree with us (site wrong) |
| O Roh Kudus, Ajar Kami | web 5, songbook | 2 more where one site differs and the others agree with us (site wrong) |
| Ku Percaya Pada Yesus - Viona | web 5, songbook | firman-Nya yang *kekal* ku bersandarkan → *baka*: intended variant (our version or arrangement)<br>Sabda yang *kekal*  → *(nothing)*: intended variant (our version or arrangement)<br>Yesus darah-Nya *dicurahkan* hanya oleh → *dikorbankan*: intended variant (our version or arrangement)<br>dicurahkan hanya *oleh* kar'na iman → *(nothing)*: intended variant (our version or arrangement)<br>kar'na iman *(nothing)* hatiku disucikan → *saja*: intended variant (our version or arrangement)<br>kupercaya selamanya *setia* Yesus Yesus → *setiawan*: intended variant (our version or arrangement)<br>sangkal diriku *hanya mendapatkan* Yesus bahagialah → *Oleh*: intended variant (our version or arrangement)<br>mendapatkan Yesus *bahagialah* hidupku → *dib'ri damai Bahagia*: intended variant (our version or arrangement)<br>2 more places where one site differs and the others agree with us (site wrong) |
| Ku heran Allah mau memb'ri  | LF, web 6, songbook | 2 more where one site differs and the others agree with us (site wrong) |
| Krituslah Harapanku (Living Hope) | none | none |
| Yesus Bayar Smua | web 5, songbook | s'karang ku *bertelut* ku jadi → *berlutut*: intended variant (our version or arrangement)<br>kau kan *dapat* sentosa → *dapatkan*: unsure: a person decides<br>1 more place where one site differs and the others agree with us (site wrong) |
| Sangat Besar Anugrah-Nya | web 4, songbook | 2 more where one site differs and the others agree with us (site wrong)<br>Chorus *anug'rah-Mu*, *kasih-Mu*: no published text found; the chorus addresses Yesus as *Kau*, so -Mu stays (see verdict 2) |
| Besar Setia-Mu | LF, web 6, songbook | besarlah kasih-Mu *yang melimpah* Tiada kurang → *berk'limpahan*: intended variant (our version or arrangement)<br>5 more places where one site differs and the others agree with us (site wrong) |
| Christ The Lord is Risen Today | LF, web 2 | today Alleluia *Earth* and heaven → *Sons of men*: intended variant (our version or arrangement)<br>Earth and *heaven in chorus* say Alleluia → *angels*: intended variant (our version or arrangement) |
| Suci, Suci, Suci (English) | LF, web 1 | none |
| Rahmat Yesus Yang Indah | web 4, songbook | yang indah *meny'lamatkanku*  → *(nothing)*: unsure: a person decides<br>5 more places where one site differs and the others agree with us (site wrong) |
| Amazing Grace (Chris Tomlin) | LF, LR 56% | but now *I'm* found Was → *am*: unsure: a person decides |
| Tenanglah Kini Hatiku | LF, LR 100%, web 6, songbook | Sebab Engkau *tetap* dekat Tangan-Mu → *(nothing)*: intended variant (our version or arrangement)<br>4 more places where one site differs and the others agree with us (site wrong) |
| Pandanglah Pada Yesus | none | **pronoun** pada Yesus *Pandanglah wajah mulia-Nya* Isi dunia → *Oh pandang wajah-Nya mulia*: intended variant (our version or arrangement)<br>menjadi suram *Dalam* Sinar kemuliaan-Nya → *oleh*: intended variant (our version or arrangement) |
| Every Step | web 1 | Kristus di *s'tiap* langkahku → *s'tap*: reference wrong<br>Percaya Kristus *di s'tiap* langkahku → *d s'tap*: reference wrong<br>Kristus di *s'tiap* langkahku → *s'tap*: reference wrong |
| Allah sumber kuatku | LF, LR 100%, web 4 | yang pasti *Kan* tetap s'lamanya → *Kau*: we are wrong (applied by itself) |
| Di Badai Topan Dunia | LF, LR 77%, web 6, songbook | 7 more where one site differs and the others agree with us (site wrong) |
| Kami Memuji Kebesaran-Mu | LF | none |
| bapa engkau sungguh baik | LF, LR 100%, web 5, songbook |  *Ku naikkan* syukur ku → *(nothing)*: intended variant (our version or arrangement)<br>2 more places where one site differs and the others agree with us (site wrong) |
| Hormat Bagi Allah Bapa | web 4, songbook | Hormat bagi *Raja surga* Tuhan Atas → *Kristus*: intended variant (our version or arrangement)<br>surga Tuhan *Atas* manusia Hormat → *Kalam jadi*: unsure: a person decides<br>Raja g'reja *Di seluruh* dunia Haleluya → *Jurus'lamat*: intended variant (our version or arrangement)<br>3 more places where one site differs and the others agree with us (site wrong)<br>*KeTiga-Nya* and *Ketiga-nya yang esa* → *Ketiga-Nya yang Esa* (KPPK 391): we are wrong; house rule proposal *Ketiganya*: rule wrong |
| Salibnya | web 2, songbook | Salib-nya salib-nya *selama* mulia Dosaku → *TERAMAT*: unsure: a person decides |
| TERPUJILAH NAMA YESUS | LF, web 1 | **pronoun** nama Yesus *Malaikat bersujud* Sembahkan mahkota → *sujud malaikatNya malaikatNya semua*: intended variant (our version or arrangement)<br>B'ri hormat *pada-Nya*  → *(nothing)*: intended variant (our version or arrangement)<br>hormat pada-Nya *(nothing)* B'ri hormat → *Anug'rah-Nya s'lamatkanku*: intended variant (our version or arrangement)<br>hormat pada-Nya *Kristus Sang Raja Kristus Sang Raja* B'ri hormat → *Bangsa-bangsa di dunia berhimpun bersujud pandanglah hormat mulia-Nya*: intended variant (our version or arrangement)<br>B'ri hormat *B'ri* hormat B'ri → *pada-Nya Pandanglah*: intended variant (our version or arrangement)<br>B'ri hormat *(nothing)* B'ri hormat → *mulia-Nya*: intended variant (our version or arrangement) |
| Satu Injil | web 1 | di salib-Nya *Tak bermegah* kan yang → *Takkan ku bangga*: unsure: a person decides<br>bermegah kan *yang kubawa* Tak lagi → *harta*: unsure: a person decides<br> *Puji Raja* Dia Jurus'lamat → *(nothing)*: unsure: a person decides<br>Raja Dia *Jurus'lamat* Dalam Injil → *(nothing)*: unsure: a person decides |
| Berkat Kemurahan Mu | LF, web 6 | none |
| Ajarilah Kami Saling Mengasihi | LF, web 6, songbook | none |
| Mulia bagi Anak Domba | LF, LR 97%, web 5, songbook | duduk di *tahkta* dan yang → *tahta*: we are wrong (applied by itself); our typo; reference tahta, KBBI takhta |
| Mengenal-Mu | LF, LR 96%, web 6 | 3 more where one site differs and the others agree with us (site wrong) |
| Through it All | LR 56%, web 3 | it all *Melewati semua*  → *(nothing)*: intended variant (our version or arrangement)<br>Hallelujah *Haleluya*  → *Hallelujah*: intended variant (our version or arrangement) |
| Walau Seribu Rebah | LF, LR 100%, web 6 | 3 more where one site differs and the others agree with us (site wrong) |
| Sampai Kapan Pun | LF | none |
| Yang Terutama | LF, LR 100%, web 6 | none |
| Bukti Kasih-Mu | LF, LR 100%, web 4 | 2 more where one site differs and the others agree with us (site wrong) |
| Penulis Hidupku | LF, LR 100%, web 1 | tak terlihat *Namun kukenal* penulisnya Setiap → *Mengukirkan*: reference wrong<br>yang kudapat *Biarlah* berkenan bagi-Mu → *S'karang*: reference wrong<br>Biarlah berkenan *bagi-Mu* Sbab hidupku → *bagiaMu*: reference wrong |
| Kasih Allah - Welyar Kauntu | LF, LR 97%, web 2 | sorak-sorai memuji *Kunaikan* pujian haleluya → *Kunaikkan*: we are wrong (applied by itself)<br>4 more places where one site differs and the others agree with us (site wrong) |
| Kau Tetap Allah | LF, LR 100%, web 6 | none |
| S'bab kau Besar | LF, LR 100%, web 5 | none |
| Yesusku Kau Terindah | LF, LR 100%, web 5 | ku menyembah-Mu *Yesus*  → *(nothing)*: intended variant (our version or arrangement)<br>4 more places where one site differs and the others agree with us (site wrong) |
| Sukacita Surga | LF, LR 100%, web 6 | saksikan kuasa-Nya *Takhlukkan* badai yang → *Taklukkan*: we are wrong<br>2 more places where one site differs and the others agree with us (site wrong) |
| Pengorbanan-Mu Sempurna | LF, web 6, songbook | 8 more where one site differs and the others agree with us (site wrong) |
| Langit dan Bumi Pujilah Tuhan | LF, LR 100%, web 5, songbook | 1 more place where one site differs and the others agree with us (site wrong) |
| Kau Kekuatanku | LR 98%, web 6 | 2 more where one site differs and the others agree with us (site wrong) |
| Ya Allah Baik | LF, web 4, songbook | none |
| Kumasuk GerbangNya | LF, web 5 | Dia girangkanku *oh-ho* Dia girangkanku → *(nothing)*: intended variant (our version or arrangement)<br>6 more places where one site differs and the others agree with us (site wrong) |

## The 12 extra songs

| Song | Found in | Differences and verdicts |
|---|---|---|
| Allah Itu Baik | LF, LR 100%, web 6 | 7 more where one site differs and the others agree with us (site wrong) |
| Hati Yang Gembira Adalah Obat | LF, LR 100%, web 6 | 5 more where one site differs and the others agree with us (site wrong) |
| Kucinta keluarga Tuhan | none | none |
| Tanganku Kerja Buat Tuhan | LF, web 4 | Tuhan Mulutku *memuji* nama-Nya Kakiku → *PUJI*: we are wrong<br>1 more places where one site differs and the others agree with us (site wrong) |
| Sayang Sayang Disayang | LR 76%, web 5, songbook | disayang Tuhan *Glori glori glori* haleluya Glori → *Glory glory glory*: intended variant (our version or arrangement)<br>12 more places where one site differs and the others agree with us (site wrong) |
| Yesus Ajaib | LF, LR 100%, web 5 | berkuasa Ada *mukjizat* sebab Yesus → *mujizat*: we are wrong (applied by itself); follows the reference (mujizat); KBBI writes mukjizat<br>ajaib Rahmat-Nya *tetap* selamanya → *kekal*: intended variant (our version or arrangement)<br>2 more places where one site differs and the others agree with us (site wrong) |
| Ada Satu Sobatku | LF, LR 100%, web 6, songbook | 5 more where one site differs and the others agree with us (site wrong) |
| Kau 1, 2, 3 | web 5 | none |
| What a Beautiful Name | LR 100%, web 6 | You You *silenced* the (…) → *silence*: we are wrong (applied by itself)<br>4 more places where one site differs and the others agree with us (site wrong) |
| Here I'm to Worship | LF, LR 97%, web 6 |  *So* here I → *(nothing)*: intended variant (our version or arrangement)<br>7 more places where one site differs and the others agree with us (site wrong) |
| Forever | web 1 | One final *breath* He gave → *breathe*: reference wrong |
| Joy To The World With Translate | LF, web 6 | to the *Earth* the Savior → *world*: reference wrong<br>reigns Let *man* their songs → *men*: we are wrong<br>Savior reigns *Let man their* songs employ → *Our mortal*: intended variant (our version or arrangement)<br>10 more places where one site differs and the others agree with us (site wrong) |
