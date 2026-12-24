//! Converts a Bible file (OSIS, Zefania, OpenSong, USFM or JSON, as the app reads them) into data/bibles/<abbreviation>.json.
//! Usage: bible_import <in> <abbreviation> <language: id|en|zh> <out.json> [name]

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    if a.len() < 4 {
        eprintln!("usage: bible_import <in> <abbreviation> <language: id|en|zh> <out.json> [name]");
        std::process::exit(2);
    }
    let mut bible = engine::import::bibles::read(std::path::Path::new(&a[0])).unwrap_or_else(|e| panic!("{}: {e}", a[0]));
    (bible.abbreviation, bible.language) = (a[1].clone(), a[2].clone());
    if let Some(name) = a.get(4) { bible.name = name.clone(); }
    let verses = bible.books.iter().flat_map(|b| &b.chapters).flatten().filter(|v| !v.is_empty()).count();
    std::fs::write(&a[3], serde_json::to_vec(&bible).expect("serialize")).unwrap_or_else(|e| panic!("{}: {e}", a[3]));
    println!("{} {}: {} books, {verses} verses -> {}", bible.abbreviation, bible.name, bible.books.len(), a[3]);
}
