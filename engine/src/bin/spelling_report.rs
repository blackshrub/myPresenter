//! spelling_report <library.json> <data dir> <out dir>
//!
//! Runs every text box of an imported library through engine::spelling and writes what it would do,
//! without changing the library:
//! - summary.json: counts per rule (findings, boxes, automatic or suggestion), the most common
//!   corrections as short word pairs, scripture and elision tallies, timing. Safe to commit: no lines.
//! - findings.jsonl: every finding with its presentation, slide and box. Keep it local (lyrics).
use engine::spelling::{self, net, Context, Kind, LineIndex, Scripture};
use std::collections::{BTreeMap, HashMap};
use std::io::Write;
use std::time::Instant;

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    if a.first().map(String::as_str) == Some("--check") {
        // spelling_report --check <data dir> <lyric|scripture|other>: one box per stdin line ("\\n" for breaks).
        let house = spelling::House::load(std::path::Path::new(&a[1])).expect("house");
        let kind = match a.get(2).map(String::as_str) {
            Some("scripture") => Kind::Scripture,
            Some("other") => Kind::Other,
            _ => Kind::Lyric,
        };
        for line in std::io::stdin().lines().map_while(Result::ok) {
            let text = line.replace("\\n", "\n");
            let out = house.correct(&text, kind, &Context::default());
            println!("{text:?}\n  -> {:?}", out.text);
            for c in out.applied.iter().chain(&out.held) {
                println!("  {} {}: {:?} -> {:?}", if c.auto { "auto" } else { "held" }, c.rule, c.before, c.after);
            }
        }
        return;
    }
    if a.len() < 3 {
        eprintln!("usage: spelling_report <library.json> <data dir> <out dir>");
        std::process::exit(2);
    }
    let lib: engine::model::Library = serde_json::from_str(&std::fs::read_to_string(&a[0]).expect("library")).expect("library json");
    let data = std::path::Path::new(&a[1]);
    let out = std::path::Path::new(&a[2]);
    std::fs::create_dir_all(out).expect("out dir");

    let t = Instant::now();
    let mut house = spelling::House::load(data).expect("house");
    let load_ms = t.elapsed().as_secs_f64() * 1e3;
    let bibles: Vec<engine::bible::Bible> = ["TB", "TB2", "BIMK"]
        .iter()
        .map(|b| serde_json::from_str(&std::fs::read_to_string(data.join(format!("bibles/{b}.json"))).expect("bible")).expect("bible json"))
        .collect();
    let bible_refs: Vec<&engine::bible::Bible> = bibles.iter().collect();

    // Boxes: (presentation, slide, element index, text, kind). A speaker's file is not checked.
    let mut boxes = Vec::new();
    for p in lib.presentations.iter().filter(|p| !net::speakers_own(p)) {
        for g in &p.groups {
            for s in &g.slides {
                let texts = s.elements.iter().map(|e| match e {
                    engine::model::Element::Text(tb) => tb.text.as_str(),
                    _ => "",
                });
                for (i, text) in texts.enumerate() {
                    if !text.trim().is_empty() {
                        // the same decision the core makes for every edit (an announcement inside
                        // "Kejadian 1_1 (TJB)" is not a verse)
                        boxes.push((p, s, i, text, net::kind_of(p, text, &bible_refs)));
                    }
                }
            }
        }
    }
    house.learn(boxes.iter().map(|b| b.3));
    let mut index = LineIndex::default();
    for b in boxes.iter().filter(|b| b.4 != Kind::Scripture) {
        index.add(b.3);
    }

    let mut texts: HashMap<&String, Vec<&str>> = HashMap::new();
    boxes.iter().for_each(|b| texts.entry(&b.0.id).or_default().push(b.3));
    let songs: HashMap<_, _> = texts.into_iter().map(|(id, t)| (id, house.song(t))).collect();

    let mut f = std::fs::File::create(out.join("findings.jsonl")).expect("findings");
    let mut per_rule: BTreeMap<String, RuleTally> = BTreeMap::new();
    let mut boxes_auto = 0usize;
    let mut boxes_held = 0usize;
    let mut scripture: BTreeMap<String, usize> = BTreeMap::new();
    let mut scripture_kinds: BTreeMap<String, usize> = BTreeMap::new();
    let mut scripture_examples: BTreeMap<String, Vec<(String, String)>> = BTreeMap::new();
    let mut check_time = std::time::Duration::ZERO;
    let mut chains: BTreeMap<String, (usize, Vec<String>)> = BTreeMap::new();
    let mut passes_needed: BTreeMap<usize, usize> = BTreeMap::new();
    let mut kinds: BTreeMap<&str, usize> = BTreeMap::new();
    for (p, s, i, text, kind) in &boxes {
        *kinds.entry(match kind {
            Kind::Lyric => "lyric",
            Kind::Scripture => "scripture",
            Kind::Other => "other",
        })
        .or_default() += 1;
        let cx = Context { index: Some(&index), song: Some(songs[&p.id]), ..Default::default() };
        let t = Instant::now();
        let found = house.findings(text, *kind, &cx);
        // Chains: fixes that apply only after another one (pass 2 and later), keyed by the rule they follow.
        if *kind != Kind::Scripture {
            let mut cur = text.to_string();
            let mut earlier: Vec<(usize, usize, String)> = Vec::new(); // (at, len) in the current text, rule
            for pass in 0..spelling::PASSES {
                let mut auto: Vec<spelling::Change> = house.findings(&cur, *kind, &cx).into_iter().filter(|c| c.auto).collect();
                if auto.is_empty() {
                    break;
                }
                auto.sort_by_key(|c| c.at);
                *passes_needed.entry(pass + 1).or_default() += 1;
                if pass > 0 {
                    for c in &auto {
                        let after = earlier.iter().find(|(at, len, _)| *at <= c.at + c.before.len() + 1 && c.at <= at + len + 1).map(|e| e.2.clone()).unwrap_or_else(|| "(none)".into());
                        let e = chains.entry(format!("{after} -> {}", c.rule)).or_default();
                        e.0 += 1;
                        if e.1.len() < 4 {
                            e.1.push(format!("{} -> {}", short(&c.before), short(&c.after)));
                        }
                    }
                }
                // positions of this pass's fixes in the new text
                let mut delta = 0isize;
                let mut moved = Vec::new();
                for c in &auto {
                    moved.push(((c.at as isize + delta) as usize, c.after.len(), c.rule.clone()));
                    delta += c.after.len() as isize - c.before.len() as isize;
                }
                for e in &mut earlier {
                    let shift: isize = auto.iter().filter(|c| c.at < e.0).map(|c| c.after.len() as isize - c.before.len() as isize).sum();
                    e.0 = (e.0 as isize + shift) as usize;
                }
                earlier.extend(moved);
                cur = spelling::apply(&cur, &auto);
            }
        }
        check_time += t.elapsed();
        let (mut any_auto, mut any_held) = (false, false);
        for c in &found {
            any_auto |= c.auto;
            any_held |= !c.auto;
            let r = per_rule.entry(c.rule.clone()).or_default();
            r.auto = c.auto;
            r.findings += 1;
            if r.last_box != (p.id.as_str(), s.id.as_str(), *i).to_owned_key() {
                r.boxes += 1;
                r.last_box = (p.id.as_str(), s.id.as_str(), *i).to_owned_key();
            }
            *r.pairs.entry((short(&c.before), short(&c.after))).or_default() += 1;
            writeln!(f, "{}", serde_json::json!({"presentation": p.name, "library": p.library, "slide": s.id, "element": i, "rule": c.rule, "at": c.at, "before": c.before, "after": c.after, "auto": c.auto})).unwrap();
        }
        boxes_auto += usize::from(any_auto);
        boxes_held += usize::from(any_held);

        if *kind == Kind::Scripture {
            let (status, kinds_found) = scripture_status(text, p, &bible_refs);
            if let Scripture::Differs { bible, diffs, .. } = &status {
                for (k, pair) in kinds_found {
                    *scripture_kinds.entry(format!("{bible} {k}")).or_default() += 1;
                    let ex = scripture_examples.entry(k).or_default();
                    if ex.len() < 6 {
                        ex.push((short(&pair.0), short(&pair.1)));
                    }
                }
                let _ = diffs;
                writeln!(f, "{}", serde_json::json!({"presentation": p.name, "library": p.library, "slide": s.id, "element": i, "rule": "scripture.differs", "status": status})).unwrap();
            }
            let key = match &status {
                Scripture::Exact(b) => format!("exact {b}"),
                Scripture::Differs { bible, .. } => format!("differs from {bible}"),
                Scripture::Unknown if text.lines().filter(|l| net::reference_line(l).is_none()).flat_map(|l| l.split_whitespace()).count() < 3 => "reference or label only".into(),
                Scripture::Unknown if text.lines().any(|l| net::reference_line(l).is_some()) || p.name.contains('_') => "no verse matched".into(),
                Scripture::Unknown => "no reference".into(),
            };
            *scripture.entry(key).or_default() += 1;
        }
    }

    // Elisions: forms per full word, and the full word written out in lyrics.
    let mut elided: BTreeMap<String, BTreeMap<String, usize>> = BTreeMap::new();
    let mut full_counts: HashMap<String, usize> = HashMap::new();
    let mut misplaced = BTreeMap::<String, usize>::new();
    for (_, _, _, text, kind) in &boxes {
        if *kind != Kind::Lyric {
            continue;
        }
        for (_, w) in spelling::words(text) {
            let n = spelling::norm_apostrophe(w).to_lowercase();
            *full_counts.entry(n.clone()).or_default() += 1;
            if n.contains('\'') && !n.ends_with("'s") {
                match house.elision_full(&n) {
                    Some(full) => *elided.entry(full).or_default().entry(n).or_default() += 1,
                    None => *misplaced.entry(n).or_default() += 1,
                }
            }
        }
    }
    let elision_report: Vec<serde_json::Value> = elided
        .iter()
        .map(|(full, forms)| {
            let n: usize = forms.values().sum();
            serde_json::json!({"word": full, "elided": n, "forms": forms, "written_out": full_counts.get(full).copied().unwrap_or(0)})
        })
        .filter(|v| v["elided"].as_u64().unwrap_or(0) >= 3)
        .collect();
    let several_forms = elided.values().filter(|f| f.len() > 1).count();
    let mixed_full = elided.iter().filter(|(w, _)| full_counts.get(*w).copied().unwrap_or(0) > 0).count();

    // Approved corrections whose phrase no longer occurs anywhere: candidates to retire from house.json.
    let approved_unused: Vec<&str> = house
        .approved
        .iter()
        .filter(|a| !boxes.iter().any(|b| b.3.contains(&a.find) || b.3.contains(&a.replace)))
        .map(|a| a.find.as_str())
        .collect();
    let rules: Vec<serde_json::Value> = per_rule
        .iter()
        .map(|(rule, r)| {
            let mut pairs: Vec<_> = r.pairs.iter().collect();
            pairs.sort_by(|a, b| b.1.cmp(a.1));
            serde_json::json!({"rule": rule, "auto": r.auto, "findings": r.findings, "boxes": r.boxes,
                "top": pairs.iter().take(15).map(|((b, a), n)| serde_json::json!([b, a, n])).collect::<Vec<_>>()})
        })
        .collect();
    let summary = serde_json::json!({
        "library": {"presentations": lib.presentations.len(), "text_boxes": boxes.len(), "kinds": kinds},
        "boxes_with_automatic_changes": boxes_auto,
        "boxes_with_suggestions": boxes_held,
        "rules": rules,
        "approved_unused": approved_unused,
        "chains": chains.iter().map(|(k, (n, ex))| serde_json::json!({"chain": k, "fixes": n, "examples": ex})).collect::<Vec<_>>(),
        "boxes_by_passes": passes_needed,
        "scripture": scripture,
        "scripture_differences": scripture_kinds,
        "scripture_examples": scripture_examples,
        "elisions": {"words": elided.len(), "with_several_forms": several_forms, "also_written_out": mixed_full, "unresolved": misplaced, "common": elision_report},
        "timing": {"house_load_ms": load_ms, "check_us_per_box": check_time.as_secs_f64() * 1e6 / boxes.len().max(1) as f64},
    });
    std::fs::write(out.join("summary.json"), serde_json::to_string_pretty(&summary).unwrap()).expect("summary");
    println!(
        "{} boxes, {} with automatic changes, {} with suggestions; {:.1} us per box; house loads in {load_ms:.0} ms",
        boxes.len(),
        boxes_auto,
        boxes_held,
        check_time.as_secs_f64() * 1e6 / boxes.len().max(1) as f64
    );
}

#[derive(Default)]
struct RuleTally {
    auto: bool,
    findings: usize,
    boxes: usize,
    last_box: (String, String, usize),
    pairs: HashMap<(String, String), usize>,
}

trait OwnedKey {
    fn to_owned_key(&self) -> (String, String, usize);
}
impl OwnedKey for (&str, &str, usize) {
    fn to_owned_key(&self) -> (String, String, usize) {
        (self.0.to_owned(), self.1.to_owned(), self.2)
    }
}

/// At most four words, so the summary quotes no lines.
fn short(s: &str) -> String {
    let w: Vec<&str> = s.split(' ').collect();
    if w.len() > 4 { format!("{} …", w[..4].join(" ")) } else { s.to_owned() }
}

fn scripture_status(text: &str, p: &engine::model::Presentation, bibles: &[&engine::bible::Bible]) -> (Scripture, Vec<(String, (String, String))>) {
    let mut passages = Vec::new();
    let mut body = String::new();
    for l in text.lines() {
        match net::reference_line(l) {
            Some(ps) => passages.extend(ps),
            None => {
                body.push_str(l);
                body.push('\n');
            }
        }
    }
    if passages.is_empty() {
        passages = net::passages(p, text);
    }
    if passages.is_empty() {
        return (Scripture::Unknown, Vec::new());
    }
    let status = spelling::scripture_check(&body, bibles, &passages);
    let mut kinds = Vec::new();
    if let Scripture::Differs { diffs, .. } = &status {
        for (a, b) in diffs {
            let k = if a.is_empty() {
                "missing words"
            } else if b.is_empty() {
                "extra words"
            } else if a.to_lowercase() == b.to_lowercase() {
                "capitals"
            } else if a.chars().all(|c| !c.is_alphanumeric() || c == ' ') && b.chars().all(|c| !c.is_alphanumeric() || c == ' ') {
                "punctuation"
            } else if !a.contains(' ') && !b.contains(' ') && (a.replace('-', "") == b.replace('-', "") || lev(a, b) <= 2) {
                "typo or spelling"
            } else {
                "other wording"
            };
            kinds.push((k.to_owned(), (a.clone(), b.clone())));
        }
    }
    (status, kinds)
}

fn lev(a: &str, b: &str) -> usize {
    let (a, b): (Vec<char>, Vec<char>) = (a.chars().collect(), b.chars().collect());
    let mut prev: Vec<usize> = (0..=b.len()).collect();
    for i in 1..=a.len() {
        let mut cur = vec![i; b.len() + 1];
        for j in 1..=b.len() {
            cur[j] = (prev[j] + 1).min(cur[j - 1] + 1).min(prev[j - 1] + usize::from(a[i - 1] != b[j - 1]));
        }
        prev = cur;
    }
    prev[b.len()]
}
