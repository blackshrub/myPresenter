//! spelling_bench <hunspell dir> <corpus.json> <out dir>
//! Writes hunspell-spellbook.jsonl and hunspell-zspell.jsonl: one line per word the dictionary rejects,
//! with up to three suggestions (spellbook only), plus timing and memory lines on stdout.
use std::{fs, io::Write, time::Instant};

fn main() {
    let a: Vec<String> = std::env::args().collect();
    if a[1] == "--words" {
        let sb = spellbook::Dictionary::new(&fs::read_to_string(format!("{}/id_ID.utf8.aff", a[2])).unwrap(), &fs::read_to_string(format!("{}/id_ID.utf8.dic", a[2])).unwrap()).unwrap();
        for w in std::io::stdin().lines().map_while(Result::ok) {
            println!("{w}\t{}", if sb.check(w.trim()) { "ok" } else { "bad" });
        }
        return;
    }
    let (dir, corpus, out) = (&a[1], &a[2], &a[3]);
    let aff = fs::read_to_string(format!("{dir}/id_ID.utf8.aff")).unwrap();
    let dic = fs::read_to_string(format!("{dir}/id_ID.utf8.dic")).unwrap();
    let items: Vec<serde_json::Value> = serde_json::from_str(&fs::read_to_string(corpus).unwrap()).unwrap();

    let t = Instant::now();
    let sb = spellbook::Dictionary::new(&aff, &dic).unwrap();
    println!("spellbook load {:?}", t.elapsed());
    let t = Instant::now();
    let zs = zspell::builder().config_str(&aff).dict_str(&dic).build();
    println!("zspell load {:?} ok={}", t.elapsed(), zs.is_ok());

    run("hunspell-spellbook", out, &items, |w| sb.check(w), |w| {
        let mut s = Vec::new();
        sb.suggest(w, &mut s);
        s.truncate(3);
        s
    });
    if let Ok(zs) = zs {
        run("hunspell-zspell", out, &items, |w| zs.check_word(w), |_| Vec::new());
    }
}

/// A token passes when the whole word passes, or every part between hyphens passes (how editors fall back).
fn run(name: &str, out: &str, items: &[serde_json::Value], check: impl Fn(&str) -> bool, suggest: impl Fn(&str) -> Vec<String>) {
    let mut f = fs::File::create(format!("{out}/{name}.jsonl")).unwrap();
    let (mut words, mut flagged) = (0usize, 0usize);
    let t = Instant::now();
    let mut check_time = std::time::Duration::ZERO;
    for it in items {
        let text = it["text"].as_str().unwrap();
        for (start, w) in engine::spelling::words(text) {
            words += 1;
            let c = Instant::now();
            let ok = check(w) || (w.contains('-') && w.split('-').all(|p| p.is_empty() || check(p)));
            check_time += c.elapsed();
            if !ok {
                flagged += 1;
                let s = suggest(w);
                writeln!(f, "{}", serde_json::json!({"id": it["id"], "start": start, "word": w, "suggest": s})).unwrap();
            }
        }
    }
    println!("{name}: {} items, {words} words, {flagged} flagged, check {:?} ({:.1} us/item), total with suggestions {:?}",
        items.len(), check_time, check_time.as_secs_f64() * 1e6 / items.len() as f64, t.elapsed());
}

