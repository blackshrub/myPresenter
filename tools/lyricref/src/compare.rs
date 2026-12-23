//! Our song against the references: alignment per group, the evidence (what follows the references
//! by itself, what stays, what the adjudicator decides) and the JSON the CLI and the measurement read.

use crate::align::{Hunk, Kind, align};
use crate::sources::{self, Net, Reference};
use crate::text::{Word, lines, words};
use serde_json::{Value, json};

pub struct Group {
    pub name: String,
    pub words: Vec<Word>,
    pub text: String,
}

pub struct Song {
    pub name: String,
    pub groups: Vec<Group>,
    pub translation_lines: usize,
}

impl Song {
    pub fn from_groups(name: &str, groups: Vec<(String, String)>) -> Song {
        let all: Vec<&str> = groups
            .iter()
            .flat_map(|(_, t)| t.lines())
            .filter(|l| !l.trim().is_empty())
            .collect();
        let paren = all
            .iter()
            .filter(|l| l.trim().starts_with('(') && l.trim().ends_with(')'))
            .count();
        // English songs with an Indonesian line in parentheses under each line
        let drop = paren * 4 >= all.len().max(1);
        let mut line_base = 0;
        let mut translation_lines = 0;
        let mut out = Vec::new();
        for (gname, t) in groups {
            let (ls, tr) = lines(&t, drop);
            translation_lines += tr.len();
            let ws = words(&ls, line_base);
            line_base += ls.len();
            // ProPresenter songs often hold the same chorus as several groups: compare it once
            let dup = out
                .iter()
                .any(|g: &Group| g.words.iter().map(|w| &w.key).eq(ws.iter().map(|w| &w.key)));
            if !ws.is_empty() && !dup {
                out.push(Group {
                    name: gname,
                    words: ws,
                    text: t.clone(),
                });
            }
        }
        Song {
            name: name.to_owned(),
            groups: out,
            translation_lines,
        }
    }

    pub fn total(&self) -> usize {
        self.groups.iter().map(|g| g.words.len()).sum()
    }

    pub fn english(&self) -> bool {
        const EN: &[&str] = &[
            "the", "and", "you", "your", "my", "of", "to", "is", "in", "he", "me", "for", "will",
            "be",
        ];
        const ID: &[&str] = &[
            "yang", "dan", "di", "ku", "kau", "dalam", "tuhan", "tak", "bagi", "kan", "ini", "itu",
        ];
        let ws = self.groups.iter().flat_map(|g| g.words.iter());
        let (mut en, mut id) = (0, 0);
        for w in ws {
            en += EN.contains(&w.key.as_str()) as usize;
            id += ID.contains(&w.key.as_str()) as usize;
        }
        en > id
    }

    pub fn first_line(&self) -> String {
        let Some(g) = self.groups.first() else {
            return String::new();
        };
        let l = g.words[0].line;
        g.words
            .iter()
            .filter(|w| w.line == l)
            .map(|w| w.text.as_str())
            .collect::<Vec<_>>()
            .join(" ")
    }
}

/// Search title: "Kasih Allah - Welyar Kauntu" -> "Kasih Allah", "Yesus Raja Damai 1" -> "Yesus Raja Damai".
pub fn search_title(name: &str) -> String {
    let mut t = name.split(" - ").next().unwrap_or(name).to_owned();
    while let (Some(a), Some(b)) = (t.find('('), t.rfind(')')) {
        if b < a {
            break;
        }
        t.replace_range(a..=b, " ");
    }
    let t = t
        .trim()
        .trim_end_matches(|c: char| c.is_ascii_digit() || c == ' ')
        .trim();
    if t.is_empty() {
        name.trim().to_owned()
    } else {
        t.split_whitespace().collect::<Vec<_>>().join(" ")
    }
}

pub struct Scored<'a> {
    pub r: &'a Reference,
    pub agreed: usize,
    pub groups: Vec<(usize, bool, Vec<Hunk>)>, // group index, found, hunks
    pub missing_lines: Vec<String>,
    /// the reference lines our groups landed on: what an adjudicator needs to see of it
    pub excerpt: Vec<String>,
}

pub const FOUND: f64 = 0.5;

pub fn score<'a>(song: &Song, r: &'a Reference) -> Scored<'a> {
    let (mut ls, _) = lines(&r.text, false);
    // Some transcriptions put the possessive suffix in its own word.
    // Join it on the reference side only. Keep original input positions.
    for line in &mut ls {
        for i in (1..line.len()).rev() {
            if matches!(line[i].as_str(), "Mu" | "Nya") {
                let suffix = line.remove(i);
                line[i - 1].push('-');
                line[i - 1].push_str(&suffix);
            }
        }
    }
    let rw = words(&ls, 0);
    let mut agreed = 0;
    let mut groups = Vec::new();
    let mut covered = vec![false; rw.len()];
    // many lyric pages write every pronoun in lowercase; their case says nothing about God's -Mu
    let caps = rw.iter().any(|w| w.divine == Some(true));
    for (gi, g) in song.groups.iter().enumerate() {
        let mut a = align(&g.words, &rw);
        if !caps {
            a.agreed += a
                .hunks
                .iter()
                .filter(|h| h.case_only)
                .map(|h| h.len)
                .sum::<usize>();
            a.hunks.retain(|h| !h.case_only);
        }
        let found = a.ratio(g.words.len()) >= FOUND;
        if found {
            agreed += a.agreed;
            covered[a.span.0..a.span.1]
                .iter_mut()
                .for_each(|c| *c = true);
        }
        groups.push((gi, found, if found { a.hunks } else { vec![] }));
    }
    // reference lines none of our groups landed on: verses we do not sing, or lines we lack
    let mut missing_lines = Vec::new();
    let mut excerpt = Vec::new();
    for (li, l) in ls.iter().enumerate() {
        if rw
            .iter()
            .enumerate()
            .filter(|(_, w)| w.line == li)
            .all(|(i, _)| !covered[i])
        {
            missing_lines.push(l.join(" "));
        } else {
            excerpt.push(l.join(" "));
        }
    }
    Scored {
        r,
        agreed,
        groups,
        missing_lines,
        excerpt,
    }
}

pub fn hunk_json(song: &Song, gi: usize, h: &Hunk) -> Value {
    json!({"group": song.groups[gi].name, "kind": h.kind, "ours": h.ours, "reference": h.reference,
           "before": h.before, "after": h.after})
}

pub fn scored_json(song: &Song, s: &Scored) -> Value {
    let total = song.total();
    json!({
        "label": s.r.label, "url": s.r.url,
        "similarity": if total == 0 { 0.0 } else { s.agreed as f64 / total as f64 },
        "groups_found": s.groups.iter().filter(|g| g.1).count(),
        "groups_total": song.groups.len(),
        "not_found_groups": s.groups.iter().filter(|g| !g.1).map(|g| song.groups[g.0].name.clone()).collect::<Vec<_>>(),
        "hunks": s.groups.iter().flat_map(|(gi, _, hs)| hs.iter().map(|h| hunk_json(song, *gi, h))).collect::<Vec<_>>(),
        "missing_lines": s.missing_lines.len(),
    })
}

/// Web pages vote: a reading that differs from ours wins when at least two pages that hold the
/// group say the same and they are more than half of those pages.
pub fn consensus(song: &Song, pages: &[Scored]) -> Vec<Value> {
    let mut out = Vec::new();
    for gi in 0..song.groups.len() {
        let voters: Vec<&Vec<Hunk>> = pages
            .iter()
            .filter_map(|p| p.groups[gi].1.then_some(&p.groups[gi].2))
            .collect();
        let mut seen: Vec<(usize, usize, String)> = Vec::new();
        for hs in &voters {
            for h in hs.iter() {
                let id = (h.at, h.len, h.sig.clone());
                if seen.contains(&id) {
                    continue;
                }
                seen.push(id);
                let votes = voters
                    .iter()
                    .filter(|v| {
                        v.iter()
                            .any(|x| x.at == h.at && x.len == h.len && x.sig == h.sig)
                    })
                    .count();
                // pages with no difference over these words agree with us
                let agree = voters
                    .iter()
                    .filter(|v| {
                        !v.iter()
                            .any(|x| x.at < h.at + h.len.max(1) && h.at < x.at + x.len.max(1))
                    })
                    .count();
                if votes >= 2 && votes * 2 > voters.len() {
                    let mut j = hunk_json(song, gi, h);
                    j["votes"] = json!(votes);
                    j["agree"] = json!(agree);
                    j["voters"] = json!(voters.len());
                    out.push(j);
                }
            }
        }
    }
    out
}

// A short generic phrase in one group is not a song match. Require a
// quarter of the song and at least twelve words, or nearly all of a short text.
fn holds_song(agreed: usize, total: usize) -> bool {
    (agreed >= 12 && agreed * 4 >= total) || (agreed >= 8 && agreed * 5 >= total * 4)
}

// A titled catalog entry can identify a short excerpt. Require the whole
// excerpt, allowing only a single pronoun difference for human review.
fn titled_excerpt(song: &Song, page: &Scored) -> bool {
    let total = song.total();
    if !(4..8).contains(&total) || song.groups.len() != 1 || page.agreed < total - 1 {
        return false;
    }
    let Some((track, _)) = page.r.label.split_once(" | ") else { return false };
    let title = search_title(&song.name);
    let key = |s: &str| s.chars().filter(|c| c.is_alphanumeric()).collect::<String>().to_lowercase();
    if title.split_whitespace().count() < 2 || key(&title) != key(&search_title(track)) {
        return false;
    }
    match page.groups[0].2.as_slice() {
        [] => page.agreed == total,
        [h] => h.kind == Kind::Pronoun && h.len == 1 && h.reference.split_whitespace().count() == 1,
        _ => false,
    }
}

fn web_pages(song: &Song, net: &mut Net, search: &str, title: &str, pages: usize) -> Vec<Reference> {
    // "free+claude": DuckDuckGo with the title, then with the first line, and the paid
    // search only when neither finds a page that holds the song
    let word = if song.english() { "lyrics" } else { "lirik" };
    // Keep a supplied artist as a search hint. The normalized title
    // remains the key for the hymnal and catalog lookups.
    let query_title = if song.name.contains(" - ") { song.name.trim() } else { title };
    let by_title = format!("{query_title} {word}");
    let by_line = format!("\"{}\" {word}", song.first_line());
    let (primary, fallback) = search.split_once('+').unwrap_or((search, ""));
    let holds = |r: &Reference| {
        let s = score(song, r);
        holds_song(s.agreed, song.total())
    };
    let mut tried = Vec::new();
    let mut refs = Vec::new();
    let rounds: Vec<(&str, Vec<String>)> = if primary == "free" {
        vec![
            ("free", vec![by_title.clone()]),
            ("free", vec![by_line.clone()]),
        ]
    } else {
        vec![(primary, vec![by_title.clone(), by_line.clone()])]
    };
    let paid = (!fallback.is_empty() && crate::adjudicate::api_key().is_some())
        .then(|| (fallback, vec![by_title.clone(), by_line.clone()]));
    for (engine, queries) in rounds.into_iter().chain(paid) {
        let found = sources::web(net, engine, &queries, pages);
        tried.push(net.last_search.take());
        let done = found.iter().any(holds);
        for r in found {
            if !refs.iter().any(|x: &Reference| x.url == r.url) {
                refs.push(r);
            }
        }
        if done {
            break;
        }
    }
    net.last_search = Some(json!(tried));
    refs
}

fn catalog(src: &str, net: &mut Net, title: &str) -> Vec<Reference> {
    match src {
        "lrclib" => sources::lrclib(net, title),
        "kidung" => sources::kidung(net, title),
        "alkitab" => sources::alkitab(net, title),
        _ => Vec::new(),
    }
}

pub fn run_sources(
    song: &Song,
    net: &mut Net,
    which: &[&str],
    search: &str,
    pages: usize,
) -> Value {
    let title = search_title(&song.name);
    let mut result = json!({
        "song": song.name, "title": title, "english": song.english(), "words": song.total(),
        "groups": song.groups.len(), "translation_lines": song.translation_lines, "sources": {},
    });
    // Search immediately. A slow hymnal must not consume the interactive
    // budget before the web search even starts. Join in source order, not
    // network completion order. Bulk reviews keep their serial behavior.
    let fetched = std::thread::scope(|scope| {
        let mut work = Vec::new();
        for &src in which {
            if !matches!(src, "lrclib" | "kidung" | "alkitab" | "web") {
                eprintln!("unknown source {src}");
                continue;
            }
            let title = title.as_str();
            let job = if src != "web" {
                net.catalog_worker().and_then(|mut worker| {
                    std::thread::Builder::new().spawn_scoped(scope, move || {
                        let refs = catalog(src, &mut worker, title);
                        (refs, worker.answered, worker.connected)
                    }).ok()
                })
            } else {
                None
            };
            let refs = match src {
                "web" => web_pages(song, net, search, title, pages),
                _ if job.is_some() => Vec::new(),
                _ => catalog(src, net, title),
            };
            work.push((src, refs, job));
        }
        work.into_iter().map(|(src, mut refs, job)| {
            if let Some(job) = job {
                let (found, answered, connected) = job.join().unwrap_or_default();
                net.answered |= answered;
                net.connected |= connected;
                refs = found;
            }
            (src, refs)
        }).collect::<Vec<_>>()
    });
    // the references that hold the song: the best LRCLIB and hymnal match, every web page
    let mut chosen: Vec<(&str, Scored)> = Vec::new();
    for (src, refs) in &fetched {
        let scored: Vec<Scored> = refs.iter().map(|r| score(song, r)).collect();
        let v = if *src == "web" {
            let all: Vec<Value> = scored
                .iter()
                .map(|s| json!({"url": s.r.url, "agreed": s.agreed}))
                .collect();
            // a page holds the song when it holds a quarter of our words (a medley's one hymn counts)
            let found: Vec<Scored> = scored
                .into_iter()
                .filter(|s| holds_song(s.agreed, song.total()))
                .take(pages)
                .collect();
            let v = json!({
                "pages": found.iter().map(|s| scored_json(song, s)).collect::<Vec<_>>(),
                "fetched": all,
                "search": net.last_search.clone(),
                "consensus": consensus(song, &found),
            });
            chosen.extend(found.into_iter().map(|s| (*src, s)));
            v
        } else {
            let best = scored
                .into_iter()
                .max_by_key(|s| s.agreed)
                .filter(|s| holds_song(s.agreed, song.total()) || (*src == "lrclib" && titled_excerpt(song, s)));
            let v = json!({"candidates": refs.len(), "best": best.as_ref().map(|s| scored_json(song, s))});
            chosen.extend(best.map(|s| (*src, s)));
            v
        };
        result["sources"][*src] = v;
    }
    result["evidence"] = evidence(song, &chosen);
    result
}

/// Hymnal texts: SABDA's kidung.co and alkitab.sabda.org, the Alkitab app's hymnals, kidung.web.id.
pub fn hymnal(source: &str, label: &str) -> bool {
    const HOSTS: &[&str] = &[
        "kidung.co",
        "alkitab.sabda.org",
        "alkitab.app",
        "kidung.web.id",
        "alkitab.mobi",
    ];
    source == "kidung"
        || source == "alkitab"
        || HOSTS.iter().any(|h| label.trim_start_matches("www.") == *h)
}

/// Differences across every reference, sorted three ways: what the reference stage applies by
/// itself (at least two references, and most of those holding the part, agree on one other form of
/// the same word, one reference matches 85 % of what it holds, and no hymnal keeps our words; added,
/// dropped or other words never apply by themselves),
/// what it leaves (one reference, or fewer than half as many as keep our words, against two or
/// more that keep them), and the questions for
/// the adjudicator (everything else).
pub fn evidence(song: &Song, refs: &[(&str, Scored)]) -> Value {
    struct Site {
        gi: usize,
        h: Hunk,
        readings: Vec<(String, String, Vec<usize>)>, // sig, text, reference indexes
    }
    let mut sites: Vec<Site> = Vec::new();
    for (ri, (_, s)) in refs.iter().enumerate() {
        for (gi, found, hs) in &s.groups {
            if !found {
                continue;
            }
            for h in hs {
                let i = match sites
                    .iter()
                    .position(|x| x.gi == *gi && x.h.at == h.at && x.h.len == h.len)
                {
                    Some(i) => i,
                    None => {
                        sites.push(Site {
                            gi: *gi,
                            h: h.clone(),
                            readings: vec![],
                        });
                        sites.len() - 1
                    }
                };
                match sites[i].readings.iter_mut().find(|r| r.0 == h.sig) {
                    Some(r) => r.2.push(ri),
                    None => sites[i]
                        .readings
                        .push((h.sig.clone(), h.reference.clone(), vec![ri])),
                }
            }
        }
    }
    let (mut auto, mut kept, mut questions) = (Vec::new(), Vec::new(), Vec::new());
    // below this the church sings another version (own translation, an artist's arrangement):
    // nothing changes by itself, the adjudicator sees every difference
    let close = refs.iter().any(|(_, s)| {
        let held: usize = s
            .groups
            .iter()
            .filter(|g| g.1)
            .map(|g| song.groups[g.0].words.len())
            .sum();
        held > 0 && s.agreed as f64 >= 0.85 * held as f64
    });
    for x in &sites {
        let voters: Vec<usize> = (0..refs.len())
            .filter(|&ri| refs[ri].1.groups[x.gi].1)
            .collect();
        let differ: Vec<usize> = x
            .readings
            .iter()
            .flat_map(|r| r.2.iter().copied())
            .collect();
        let keep: Vec<usize> = voters
            .iter()
            .copied()
            .filter(|ri| !differ.contains(ri))
            .collect();
        let words = x.h.len.max(x.h.reference.split_whitespace().count());
        if matches!(x.h.kind, Kind::Extra | Kind::Missing) && words >= 3 {
            continue; // a line more or less: arrangement, our version stays
        }
        let label = |ri: &usize| format!("r{ri}");
        let mut j = json!({
            "id": format!("g{}:{}:{}", x.gi, x.h.at, x.h.len),
            "group": song.groups[x.gi].name, "kind": x.h.kind,
            "ours": x.h.ours, "before": x.h.before, "after": x.h.after,
            "readings": x.readings.iter().map(|(_, t, rs)| json!({"text": t, "references": rs.iter().map(label).collect::<Vec<_>>()})).collect::<Vec<_>>(),
            "keep_ours": keep.iter().map(label).collect::<Vec<_>>(),
        });
        let top = x.readings.iter().map(|r| r.2.len()).max().unwrap_or(0);
        let words_only = !matches!(x.h.kind, Kind::Extra | Kind::Missing);
        // a hymnal that keeps our words outweighs any number of lyric blogs
        let hymnal_keeps = keep
            .iter()
            .any(|&ri| hymnal(refs[ri].0, &refs[ri].1.r.label));
        // a typo, a case or a pronoun: mechanical; another word (kekal for baka) may be the church's version
        let key = |t: &str| {
            t.split_whitespace()
                .map(crate::text::key)
                .collect::<String>()
        };
        let mechanical = x
            .readings
            .first()
            .is_some_and(|r| crate::align::near(&key(&x.h.ours), &key(&r.1)));
        if x.readings.len() == 1
            && top >= 2
            && top * 2 > voters.len()
            && words_only
            && mechanical
            && close
            && !hymnal_keeps
        {
            auto.push(j); // most references, and at least two, agree on one other reading
        } else if keep.len() >= 2 && (top == 1 || top * 2 < keep.len()) {
            kept.push(j); // a lone reference, or a small minority, against those that keep our words
        } else {
            j["trigger"] = json!(if x.readings.len() > 1 {
                "the references disagree"
            } else if x.readings[0].2.len() == 1 && keep.is_empty() {
                "only one reference holds this part"
            } else if x.readings[0].2.len() == 1 {
                "one reference differs, the others keep our words"
            } else {
                "some references differ, others keep our words"
            });
            questions.push(j);
        }
    }
    json!({
        "song": song.name,
        "ours": song.groups.iter().map(|g| json!({"group": g.name, "text": g.text.lines()
            .map(str::trim).filter(|l| !l.is_empty())
            .collect::<Vec<_>>().join("\n")})).collect::<Vec<_>>(),
        "references": refs.iter().enumerate().map(|(ri, (src, s))| json!({"id": format!("r{ri}"), "source": src, "label": s.r.label, "url": s.r.url, "text": s.excerpt.join("\n")})).collect::<Vec<_>>(),
        "auto": auto,
        "kept": kept,
        "questions": questions,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_titled_excerpt_can_flag_a_pronoun_but_not_an_unrelated_word() {
        let song = Song::from_groups("Bukti KasihMu", vec![(
            "Verse".into(), "darah-ku dicurahkan menggantikan nyawaku".into(),
        )]);
        let mut page = Reference {
            label: "Bukti Kasih-Mu (Live) | NDC Worship".into(),
            url: "https://example.org/1".into(),
            text: "Darah-Mu dicurahkan\nMenggantikan nyawaku".into(),
        };
        assert!(titled_excerpt(&song, &score(&song, &page)));
        let report = evidence(&song, &[("lrclib", score(&song, &page))]);
        assert!(report["auto"].as_array().unwrap().is_empty());
        assert!(crate::stage::pronoun_question(&report["questions"][0]));
        page.label = "Another song | NDC Worship".into();
        assert!(!titled_excerpt(&song, &score(&song, &page)));
        page.label = "Bukti KasihMu | Singer".into();
        page.text = "Hidupku dicurahkan menggantikan nyawaku".into();
        assert!(!titled_excerpt(&song, &score(&song, &page)));
    }

    #[test]
    fn a_split_suffix_agrees_with_a_joined_pronoun_in_the_same_line() {
        let song = Song::from_groups("Nyanyian Baru", vec![(
            "Verse".into(), "Darah-ku dicurahkan menggantikan nyawaku".into(),
        )]);
        let pages = ["Darah Mu", "DarahMu", "Darah-Mu"].map(|word| Reference {
            label: word.into(), url: String::new(), text: format!("{word} dicurahkan menggantikan nyawaku"),
        });
        let refs: Vec<_> = pages.iter().map(|r| ("web", score(&song, r))).collect();
        let report = evidence(&song, &refs);
        let q = &report["questions"][0];
        assert_eq!(q["readings"][0]["text"], "Darah-Mu");
        assert_eq!(q["readings"][0]["references"].as_array().unwrap().len(), 3);
        assert!(crate::stage::pronoun_question(q));
        let mut disputed = q.clone();
        disputed["keep_ours"] = json!(["r3"]);
        assert!(!crate::stage::pronoun_question(&disputed));
    }
}
