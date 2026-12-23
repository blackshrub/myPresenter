//! lyricref: our song text against web references, word by word.
//!
//!   lyricref song "<presentation name>" --library library.json [--source lrclib,kidung,web]
//!            [--search free+claude | free | claude | <SearXNG URL>] [--pages 6] [--json] [--refresh]
//!   lyricref compare --ours ours.txt --ref a.txt [--ref b.txt ...] [--json]
//!
//! The library is only read. Downloads are cached under %LOCALAPPDATA%\myPresenter\cache\lyricref
//! (or ~/.cache/mypresenter/lyricref, or $LYRICREF_CACHE).

use lyricref::compare::{Scored, Song, consensus, run_sources, score, scored_json};
use lyricref::sources::{self, Net, Reference};
use lyricref::{adjudicate, text};
use serde_json::{Value, json};

fn load_song(library: &str, name: &str) -> Result<Song, String> {
    let data = std::fs::read_to_string(library).map_err(|e| format!("{library}: {e}"))?;
    let v: Value = serde_json::from_str(&data).map_err(|e| format!("{library}: {e}"))?;
    let pres = v["presentations"]
        .as_array()
        .ok_or("no presentations in the library file")?;
    let want = name.trim();
    let p = pres
        .iter()
        .find(|p| p["name"].as_str().is_some_and(|n| n.trim() == want))
        .or_else(|| {
            pres.iter().find(|p| {
                p["name"]
                    .as_str()
                    .is_some_and(|n| n.trim().eq_ignore_ascii_case(want))
            })
        })
        .ok_or_else(|| format!("no presentation named \"{want}\""))?;
    let mut groups = Vec::new();
    for g in p["groups"].as_array().into_iter().flatten() {
        let mut t = String::new();
        for s in g["slides"].as_array().into_iter().flatten() {
            if s["enabled"].as_bool() == Some(false) {
                continue;
            }
            for e in s["elements"].as_array().into_iter().flatten() {
                if e["type"] == "text" {
                    t.push_str(e["text"].as_str().unwrap_or(""));
                    t.push('\n');
                }
            }
        }
        groups.push((g["name"].as_str().unwrap_or("").to_owned(), t));
    }
    Ok(Song::from_groups(
        p["name"].as_str().unwrap_or(want),
        groups,
    ))
}

/// One reference against every group of our song.
fn mark(kind: &Value) -> &'static str {
    match kind.as_str() {
        Some("pronoun") => "!! PRONOUN",
        Some("extra") => "   only ours",
        Some("missing") => "   only ref",
        _ => "   word",
    }
}

fn print_hunks(hs: &[Value], color: bool) {
    let (red, green, bold, off) = if color {
        ("\x1b[31m", "\x1b[32m", "\x1b[1;33m", "\x1b[0m")
    } else {
        ("", "", "", "")
    };
    let mut group = "";
    for h in hs {
        let g = h["group"].as_str().unwrap_or("");
        if g != group {
            println!("  [{g}]");
            group = g;
        }
        let s = |k: &str| h[k].as_str().unwrap_or("").to_owned();
        let votes = h
            .get("votes")
            .map(|v| {
                format!(
                    "  ({v} of {} pages; {} agree with ours)",
                    h["voters"], h["agree"]
                )
            })
            .unwrap_or_default();
        let pron = h["kind"] == "pronoun";
        println!(
            "  {}{}{}  ...{} {red}[-{}-]{off}{green}{{+{}+}}{off} {}...{votes}",
            if pron { bold } else { "" },
            mark(&h["kind"]),
            off,
            s("before"),
            s("ours"),
            s("reference"),
            s("after")
        );
    }
}

fn print_report(r: &Value, color: bool) {
    println!(
        "{}  (searched as \"{}\", {} words, {} translation lines not compared)",
        r["song"].as_str().unwrap_or(""),
        r["title"].as_str().unwrap_or(""),
        r["words"],
        r["translation_lines"]
    );
    for (src, v) in r["sources"].as_object().into_iter().flatten() {
        println!();
        if src == "web" {
            let pages = v["pages"].as_array().cloned().unwrap_or_default();
            println!(
                "web consensus: {} of {} fetched pages hold this song",
                pages.len(),
                v["fetched"].as_array().map_or(0, Vec::len)
            );
            for p in &pages {
                println!(
                    "  {:.0}%  {}",
                    p["similarity"].as_f64().unwrap_or(0.0) * 100.0,
                    p["url"].as_str().unwrap_or("")
                );
            }
            let c = v["consensus"].as_array().cloned().unwrap_or_default();
            if c.is_empty() {
                println!("  no difference that most pages share");
            }
            print_hunks(&c, color);
            continue;
        }
        match v["best"].as_object() {
            None => println!("{src}: not found ({} candidates)", v["candidates"]),
            Some(b) => {
                println!(
                    "{src}: {}  {}\n  {:.0}% of our words agree; groups found {} of {}; reference lines we do not have: {}",
                    b["label"].as_str().unwrap_or(""),
                    b["url"].as_str().unwrap_or(""),
                    b["similarity"].as_f64().unwrap_or(0.0) * 100.0,
                    b["groups_found"],
                    b["groups_total"],
                    b["missing_lines"]
                );
                if let Some(nf) = b["not_found_groups"].as_array().filter(|a| !a.is_empty()) {
                    println!(
                        "  not in this reference: {}",
                        nf.iter()
                            .filter_map(|x| x.as_str())
                            .collect::<Vec<_>>()
                            .join(", ")
                    );
                }
                print_hunks(
                    b["hunks"].as_array().map(Vec::as_slice).unwrap_or(&[]),
                    color,
                );
            }
        }
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
            .cloned()
    };
    let flag = |name: &str| args.iter().any(|a| a == name);
    let as_json = flag("--json");
    let color = !as_json && !flag("--no-color") && std::env::var_os("NO_COLOR").is_none();
    let cache = opt("--cache")
        .map(Into::into)
        .unwrap_or_else(sources::default_cache);
    let mut net = Net::new(cache, flag("--refresh"));
    let out = match args.first().map(String::as_str) {
        Some("song") => {
            let Some(name) = args.get(1) else {
                return usage();
            };
            let library = opt("--library").unwrap_or_else(|| "library.json".into());
            let song = match load_song(&library, name) {
                Ok(s) => s,
                Err(e) => {
                    eprintln!("lyricref: {e}");
                    std::process::exit(2);
                }
            };
            let srcs = opt("--source").unwrap_or_else(|| "lrclib,kidung,alkitab,web".into());
            let which: Vec<&str> = srcs.split(',').collect();
            let search = opt("--search").unwrap_or_else(|| "free+claude".into());
            let pages = opt("--pages").and_then(|p| p.parse().ok()).unwrap_or(6);
            run_sources(&song, &mut net, &which, &search, pages)
        }
        Some("compare") => {
            let Some(ours) = opt("--ours").and_then(|p| std::fs::read_to_string(p).ok()) else {
                return usage();
            };
            // blank lines separate groups in a plain text file
            let groups: Vec<(String, String)> = ours
                .split("\n\n")
                .enumerate()
                .map(|(i, t)| (format!("part {}", i + 1), t.to_owned()))
                .collect();
            let song = Song::from_groups("ours", groups);
            let refs: Vec<Reference> = args
                .iter()
                .enumerate()
                .filter(|(_, a)| *a == "--ref")
                .filter_map(|(i, _)| args.get(i + 1))
                .filter_map(|p| {
                    std::fs::read_to_string(p).ok().map(|t| {
                        let text = if p.ends_with(".html") {
                            text::html_to_text(&t)
                        } else {
                            t
                        };
                        Reference {
                            label: p.clone(),
                            url: p.clone(),
                            text,
                        }
                    })
                })
                .collect();
            let scored: Vec<Scored> = refs.iter().map(|r| score(&song, r)).collect();
            json!({"song": "ours", "title": "", "words": song.total(), "translation_lines": song.translation_lines,
                   "refs": scored.iter().map(|s| scored_json(&song, s)).collect::<Vec<_>>(),
                   "consensus": consensus(&song, &scored)})
        }
        Some("prepare") => {
            // what the core's prep job would do to one song (nothing is written): corrections with
            // their rule, the reference verdict, the adjudicator's accepts and rejects
            let (Some(library), Some(name)) = (opt("--library"), opt("--name")) else {
                return usage();
            };
            let data = std::path::PathBuf::from(opt("--data").unwrap_or_else(|| "data".into()));
            let lib: engine::model::Library = match std::fs::read_to_string(&library)
                .map_err(|e| e.to_string())
                .and_then(|t| serde_json::from_str(&t).map_err(|e| e.to_string()))
            {
                Ok(l) => l,
                Err(e) => {
                    eprintln!("lyricref: {library}: {e}");
                    std::process::exit(2);
                }
            };
            let house = engine::spelling::House::load(&data).unwrap_or_else(|e| {
                eprintln!("lyricref: spelling data in {}: {e}", data.display());
                std::process::exit(2)
            });
            let Some(p) = lib
                .presentations
                .iter()
                .find(|p| p.name.trim() == name.trim())
                .cloned()
            else {
                eprintln!("lyricref: no presentation named \"{name}\"");
                std::process::exit(2)
            };
            let spell = engine::spelling::net::Net::new(house, &lib);
            let search = opt("--search").unwrap_or_else(|| "free+claude".into());
            match lyricref::stage::prepare(
                &p,
                &spell,
                &mut net,
                &search,
                lyricref::stage::MODEL,
                lyricref::stage::MIN_CONFIDENCE,
            ) {
                lyricref::stage::Outcome::Offline => json!({"outcome": "offline"}),
                lyricref::stage::Outcome::Unchanged => json!({"outcome": "unchanged"}),
                lyricref::stage::Outcome::Prepared(doc, made) => json!({
                    "outcome": "prepared",
                    "reference": doc.reference.as_ref().map(|r| json!({"source": r.source, "keep": r.keep, "places": r.places.iter().map(|p| json!([p.before, p.after])).collect::<Vec<_>>()})),
                    "corrections": made.iter().map(|c| json!({"rule": c.rule, "before": c.before, "after": c.after, "auto": c.auto, "decided_by": c.decided_by})).collect::<Vec<_>>(),
                    "rejected": doc.spelling.rejected.iter().skip(p.spelling.rejected.len()).map(|r| json!({"rule": r.rule, "before": r.before, "decided_by": r.decided_by})).collect::<Vec<_>>(),
                    "held_left": engine::spelling::net::held_items(&spell, &doc, &[]).iter().map(|h| json!({"rule": h.item.rule, "before": h.item.before, "after": h.item.after})).collect::<Vec<_>>(),
                }),
            }
        }
        Some("searchcheck") => {
            // the search part alone, for a measurement on the church PC: URLs and numbers, no lyrics
            let (Some(library), Some(list)) = (opt("--library"), opt("--songs")) else {
                return usage();
            };
            let search = opt("--search").unwrap_or_else(|| "free".into());
            let names: Vec<String> = std::fs::read_to_string(&list)
                .unwrap_or_default()
                .lines()
                .map(|l| l.rsplit('\t').next().unwrap_or("").to_owned())
                .filter(|n| !n.trim().is_empty() && n.trim() != "contoh")
                .collect();
            let mut rows = Vec::new();
            for name in names {
                let Ok(song) = load_song(&library, &name) else {
                    rows.push(json!({"song": name, "error": "not in the library"}));
                    continue;
                };
                let t = std::time::Instant::now();
                let r = run_sources(&song, &mut net, &["web"], &search, 6);
                let w = &r["sources"]["web"];
                let row = json!({
                    "song": name, "seconds": t.elapsed().as_secs_f64(), "search": w["search"],
                    "fetched": w["fetched"],
                    "holding": w["pages"].as_array().map(|ps| ps.iter().map(|p| json!({"url": p["url"], "similarity": p["similarity"]})).collect::<Vec<_>>()),
                });
                eprintln!(
                    "{name}: {} pages hold it, {:.1} s, {}",
                    w["pages"].as_array().map_or(0, Vec::len),
                    t.elapsed().as_secs_f64(),
                    w["search"]
                );
                rows.push(row);
            }
            json!(rows)
        }
        Some("adjudicate") => {
            // the reference stage's open questions, from `lyricref song --json` output
            let Some(ev) = opt("--evidence").and_then(|p| std::fs::read_to_string(p).ok()) else {
                return usage();
            };
            let Ok(mut ev) = serde_json::from_str::<Value>(&ev) else {
                return usage();
            };
            if ev.get("evidence").is_some() {
                ev = ev["evidence"].take();
            }
            let packet = if ev.get("items").is_some() {
                ev
            } else {
                adjudicate::reference_packet(&ev)
            };
            if packet["items"].as_array().is_none_or(|q| q.is_empty()) {
                json!({"verdicts": [], "note": "no items"})
            } else if flag("--dry-run") {
                packet
            } else {
                let model = opt("--model").unwrap_or_else(|| "claude-opus-5-6".into());
                let effort = opt("--effort").unwrap_or_else(|| "medium".into());
                adjudicate::ask(&packet, &model, &effort).unwrap_or_else(|e| json!({"error": e}))
            }
        }
        Some("held") => {
            // the house rules' held items of one presentation, decided by the adjudicator as the
            // spelling net would call it at prep time (nothing is written)
            let (Some(library), Some(name)) = (opt("--library"), opt("--name")) else {
                return usage();
            };
            let data = std::path::PathBuf::from(opt("--data").unwrap_or_else(|| "data".into()));
            let lib: engine::model::Library = match std::fs::read_to_string(&library)
                .map_err(|e| e.to_string())
                .and_then(|t| serde_json::from_str(&t).map_err(|e| e.to_string()))
            {
                Ok(l) => l,
                Err(e) => {
                    eprintln!("lyricref: {library}: {e}");
                    std::process::exit(2);
                }
            };
            let house = engine::spelling::House::load(&data).unwrap_or_else(|e| {
                eprintln!("lyricref: spelling data in {}: {e}", data.display());
                std::process::exit(2)
            });
            let notes: std::collections::HashMap<String, String> =
                std::fs::read_to_string(data.join("spelling/house.json"))
                    .ok()
                    .and_then(|t| serde_json::from_str::<Value>(&t).ok())
                    .and_then(|v| {
                        v["rules"].as_object().map(|o| {
                            o.iter()
                                .map(|(k, v)| {
                                    (k.clone(), v["note"].as_str().unwrap_or("").to_owned())
                                })
                                .collect()
                        })
                    })
                    .unwrap_or_default();
            let Some(p) = lib
                .presentations
                .iter()
                .find(|p| p.name.trim() == name.trim())
                .cloned()
            else {
                eprintln!("lyricref: no presentation named \"{name}\"");
                std::process::exit(2)
            };
            let search = opt("--search").unwrap_or_else(|| "free+claude".into());
            let stage = lyricref::stage::run(&p, &house, &mut net, &search, &[]);
            let spell = engine::spelling::net::Net::new(house, &lib);
            let items: Vec<engine::spelling::net::Held> =
                engine::spelling::net::held_items(&spell, &p, &[])
                    .into_iter()
                    .collect();
            let judge = adjudicate::Claude {
                model: opt("--model").unwrap_or_else(|| "claude-opus-5-6".into()),
                effort: opt("--effort").unwrap_or_else(|| "medium".into()),
                references: stage.found["evidence"]["references"]
                    .as_array()
                    .cloned()
                    .unwrap_or_default(),
                notes,
                last: Default::default(),
            };
            let reference = stage.reference.as_ref().map(|r| json!({"source": r.source, "keep": r.keep, "places": r.places.iter().map(|p| json!({"slide": p.slide_id, "element": p.element, "before": p.before, "after": p.after, "occurrence": p.occurrence})).collect::<Vec<_>>()}));
            if flag("--dry-run") {
                json!({"reference": reference, "packet": judge.packet(&p, &items)})
            } else {
                use engine::spelling::net::Adjudicator;
                let verdicts = judge.decide(&p, &items);
                json!({
                    "reference": reference,
                    "items": items.iter().zip(&verdicts).map(|(h, v)| json!({"rule": h.item.rule, "before": h.item.before, "after": h.item.after,
                        "verdict": v.as_ref().map(|v| json!({"accept": v.decision == engine::spelling::net::Decision::Accept, "confidence": v.confidence, "reason": v.reason}))})).collect::<Vec<_>>(),
                    "answer": judge.last.borrow().clone(),
                })
            }
        }
        _ => return usage(),
    };
    if as_json || ["adjudicate", "held", "searchcheck", "prepare"].contains(&args[0].as_str()) {
        println!("{out}");
    } else if out.get("refs").is_some() {
        for r in out["refs"].as_array().into_iter().flatten() {
            println!(
                "{}: {:.0}% agree",
                r["label"].as_str().unwrap_or(""),
                r["similarity"].as_f64().unwrap_or(0.0) * 100.0
            );
            print_hunks(
                r["hunks"].as_array().map(Vec::as_slice).unwrap_or(&[]),
                color,
            );
        }
    } else {
        print_report(&out, color);
    }
}

fn usage() {
    eprintln!(
        "usage: lyricref song \"<name>\" --library library.json [--source lrclib,kidung,alkitab,web] [--search free+claude] [--pages N] [--json] [--refresh]\n       lyricref compare --ours ours.txt --ref ref.txt [--ref ...] [--json]\n       lyricref adjudicate --evidence song.json [--model claude-opus-5-6] [--effort medium] [--dry-run]\n       lyricref held --library library.json --data data --name \"<name>\" [--model ...] [--dry-run]   (key: ANTHROPIC_API_KEY)\n       lyricref searchcheck --library library.json --songs names.txt [--search free]\n       lyricref prepare --library library.json --data data --name \"<name>\" [--search free+claude]"
    );
    std::process::exit(2);
}

#[cfg(test)]
mod tests {
    #[test]
    fn titles() {
        assert_eq!(
            lyricref::compare::search_title("Kasih Allah - Welyar Kauntu"),
            "Kasih Allah"
        );
        assert_eq!(
            lyricref::compare::search_title("Yesus Raja Damai 1"),
            "Yesus Raja Damai"
        );
        assert_eq!(
            lyricref::compare::search_title("Krituslah Harapanku (Living Hope)"),
            "Krituslah Harapanku"
        );
        assert_eq!(
            lyricref::compare::search_title("10.000 Reasons (Bless The Lord)"),
            "10.000 Reasons"
        );
    }
}
