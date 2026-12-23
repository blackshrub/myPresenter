//! Converts a Bible from the JSON files the church's FaithFlow system keeps into myPresenter's
//! format (data/bibles/<abbreviation>.json). Usage: bible_import <in.json> <abbreviation> <language>
//! <out.json> [name]

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    if a.len() < 4 {
        eprintln!(
            "usage: bible_import <in.json> <abbreviation> <language: id|en|zh> <out.json> [name]"
        );
        std::process::exit(2);
    }
    let json = std::fs::read(&a[0]).unwrap_or_else(|e| panic!("{}: {e}", a[0]));
    let mut bible = engine::bible::Bible::from_faithflow(&json, &a[1], &a[2])
        .unwrap_or_else(|e| panic!("{}: {e}", a[0]));
    if let Some(name) = a.get(4) {
        bible.name = name.clone();
    }
    let verses: usize = bible
        .books
        .iter()
        .flat_map(|b| &b.chapters)
        .map(|c| c.iter().filter(|v| !v.is_empty()).count())
        .sum();
    std::fs::write(&a[3], serde_json::to_vec(&bible).expect("serialize"))
        .unwrap_or_else(|e| panic!("{}: {e}", a[3]));
    println!(
        "{} {}: {} books, {verses} verses -> {}",
        bible.abbreviation,
        bible.name,
        bible.books.len(),
        a[3]
    );
}
