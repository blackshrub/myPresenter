//! Word-prefix search in memory, for the prototypes that have no index of their own.
//! shortcut: no diacritic folding and only title-first ranking; enough to time a scan of the library.

use engine::model::Presentation;
use engine::store::{slide_text, Hit};

struct Doc {
    hit: Hit,
    title: String,
    text: String,
}

#[derive(Default)]
pub struct MemSearch {
    docs: Vec<Doc>,
}

/// Lowercase words, each after a space, so " word" finds a word prefix.
fn norm(s: &str) -> String {
    let mut out = String::from(" ");
    for c in s.chars() {
        if c.is_alphanumeric() {
            out.extend(c.to_lowercase());
        } else if !out.ends_with(' ') {
            out.push(' ');
        }
    }
    out
}

impl MemSearch {
    pub fn put(&mut self, p: &Presentation) {
        let doc = Doc { hit: Hit { id: p.id.clone(), name: p.name.clone(), library: p.library.clone() }, title: norm(&p.name), text: norm(&slide_text(p)) };
        match self.docs.iter_mut().find(|d| d.hit.id == p.id) {
            Some(d) => *d = doc,
            None => self.docs.push(doc),
        }
    }

    pub fn remove(&mut self, id: &str) {
        self.docs.retain(|d| d.hit.id != id);
    }

    pub fn search(&self, query: &str, limit: usize) -> Vec<Hit> {
        let words: Vec<String> = norm(query).split_whitespace().map(|w| format!(" {w}")).collect();
        if words.is_empty() {
            return Vec::new();
        }
        let mut hits: Vec<(bool, &Hit)> = self
            .docs
            .iter()
            .filter(|d| words.iter().all(|w| d.title.contains(w.as_str()) || d.text.contains(w.as_str())))
            .map(|d| (!words.iter().all(|w| d.title.contains(w.as_str())), &d.hit))
            .collect();
        hits.sort_by_key(|h| h.0);
        hits.into_iter().take(limit).map(|h| h.1.clone()).collect()
    }
}
