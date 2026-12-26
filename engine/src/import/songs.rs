//! Songs from other programs: OpenLyrics files, an OpenLP or EasyWorship 6/7 song database, OpenSong, ChordPro,
//! FreeShow, and single files of ProPresenter 6 and 7. Only the words, the sections and their order are read: a song
//! then gets this church's own style.

use super::{propresenter, rtf};
use crate::model::Element;
use crate::sections;
use serde_json::Value;
use std::collections::{HashMap, HashSet};
use std::path::{Path, PathBuf};

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Song {
    pub title: String,
    pub ccli: Option<u32>,
    pub sections: Vec<Section>,
    /// The sections as they are sung.
    pub order: Vec<usize>,
    /// The source says where each slide starts. Otherwise the church's own number of lines applies.
    pub authored: bool,
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Section {
    pub name: String,
    pub slides: Vec<Vec<String>>,
}

/// Larger than any song file; a video with the wrong extension is not read into memory.
const MOST_BYTES: u64 = 16 << 20;
const TEXT: [&str; 8] = ["xml", "openlyrics", "show", "cho", "crd", "chopro", "chordpro", "pro6"];
const DATABASE: [&str; 2] = ["sqlite", "db"];

/// The files under `paths` that can hold songs. A folder is searched with its subfolders.
pub fn find(paths: &[PathBuf]) -> Vec<PathBuf> {
    fn walk(path: &Path, chosen: bool, depth: usize, out: &mut Vec<PathBuf>) {
        if path.is_dir() {
            if depth > 8 { return; }
            let mut entries: Vec<_> = std::fs::read_dir(path).into_iter().flatten().flatten().map(|e| e.path())
                .filter(|p| !p.is_symlink() && !p.file_name().is_some_and(|n| n.to_string_lossy().starts_with('.'))).collect();
            entries.sort();
            entries.iter().for_each(|p| walk(p, false, depth + 1, out));
        } else if chosen || likely(path) {
            out.push(path.to_owned());
        }
    }
    let mut out = Vec::new();
    paths.iter().for_each(|p| walk(p, true, 0, &mut out));
    let mut seen = HashSet::new();
    out.retain(|p| seen.insert(p.clone()));
    out
}

/// The programs on this computer that have songs, with the place where they keep them. OpenLP has them in a
/// folder that Windows hides, so nobody finds it alone.
pub fn installed() -> Vec<(&'static str, PathBuf)> {
    let folder = |name: &str| std::env::var_os(name).filter(|v| !v.is_empty()).map(PathBuf::from);
    installed_in(folder("USERPROFILE").or_else(|| folder("HOME")), folder("APPDATA"), folder("PUBLIC"))
}

fn installed_in(home: Option<PathBuf>, app_data: Option<PathBuf>, public: Option<PathBuf>) -> Vec<(&'static str, PathBuf)> {
    let mut places = Vec::new();
    if let Some(data) = &app_data {
        places.push(("OpenLP", data.join("openlp/data/songs/songs.sqlite")));
    }
    if let Some(public) = &public { places.push(("EasyWorship", public.join("Documents/Softouch/EasyWorship"))); }
    for home in home.iter() {
        places.push(("OpenLP", home.join("Library/Application Support/openlp/Data/songs/songs.sqlite")));
        places.push(("OpenLP", home.join(".local/share/openlp/songs/songs.sqlite")));
        for documents in ["Documents", "OneDrive/Documents"].map(|d| home.join(d)) {
            places.push(("FreeShow", documents.join("FreeShow/Shows")));
            places.push(("OpenSong", documents.join("OpenSong/Songs")));
            places.push(("ProPresenter 6", documents.join("ProPresenter6")));
        }
    }
    places.into_iter().filter(|(_, path)| !find(std::slice::from_ref(path)).is_empty() && path.exists()).collect()
}

fn extension(path: &Path) -> String {
    path.extension().unwrap_or_default().to_string_lossy().to_lowercase()
}

/// In a folder, only what can be a song: OpenSong files have no extension, and the settings of a program are often XML.
fn likely(path: &Path) -> bool {
    let ext = extension(path);
    let name = path.file_name().unwrap_or_default().to_string_lossy().to_lowercase();
    if DATABASE.contains(&ext.as_str()) { return matches!(name.as_str(), "songs.sqlite" | "songs.db"); }
    if matches!(ext.as_str(), "show" | "cho" | "crd" | "chopro" | "chordpro" | "openlyrics" | "pro" | "pro6") { return true; }
    if ext != "xml" && !ext.is_empty() { return false; }
    let mut head = [0; 2048];
    let n = std::fs::File::open(path).and_then(|mut f| std::io::Read::read(&mut f, &mut head)).unwrap_or(0);
    // The first 2 KB can end inside a letter
    if head.starts_with(b"\xff\xfe") || head.starts_with(b"\xfe\xff") { text(&head[..n]) } else { String::from_utf8_lossy(&head[..n]).into_owned() }.contains("<song")
}

/// Every song in one file. An error says in plain words why it holds none.
pub fn read(path: &Path) -> Result<Vec<Song>, String> {
    let ext = extension(path);
    if DATABASE.contains(&ext.as_str()) { return database(path); }
    if ext != "pro" && !TEXT.contains(&ext.as_str()) && !ext.is_empty() { return Err("this kind of file holds no songs that we can read".into()); }
    let size = std::fs::metadata(path).map_err(|e| e.to_string())?.len();
    if size > MOST_BYTES { return Err("the file is too large for a song".into()); }
    let bytes = std::fs::read(path).map_err(|e| e.to_string())?;
    let words = if ext == "pro" { String::new() } else { text(&bytes) };
    let stem = path.file_stem().unwrap_or_default().to_string_lossy().into_owned();
    let mut song = match ext.as_str() {
        "pro" => propresenter7(&bytes)?,
        "pro6" => propresenter6(&words)?,
        "show" => freeshow(&words)?,
        "cho" | "crd" | "chopro" | "chordpro" => chordpro(&words),
        _ => xml(&words)?,
    };
    if song.title.trim().is_empty() { song.title = stem; }
    finish(song).map(|s| vec![s])
}

pub(super) fn text(bytes: &[u8]) -> String {
    let wide = |little: bool| {
        let units = bytes[2..].chunks_exact(2).map(|p| if little { u16::from_le_bytes([p[0], p[1]]) } else { u16::from_be_bytes([p[0], p[1]]) });
        char::decode_utf16(units).map(|c| c.unwrap_or('\u{fffd}')).collect::<String>()
    };
    match bytes {
        [0xff, 0xfe, ..] => return wide(true),
        [0xfe, 0xff, ..] => return wide(false),
        _ => {}
    }
    let body = bytes.strip_prefix(b"\xef\xbb\xbf").unwrap_or(bytes);
    match std::str::from_utf8(body) {
        Ok(s) => s.to_owned(),
        Err(_) => encoding_rs::WINDOWS_1252.decode_without_bom_handling(body).0.into_owned(),
    }
}

/// "v1", "Verse 1a", "c", "Reff 2": the kind as the app names it, and the number with its letter.
fn part(raw: &str) -> Option<(&'static str, String)> {
    let raw = sections::plain(raw).trim().trim_matches(|c: char| "[]():".contains(c)).trim().to_lowercase();
    let split = raw.find(|c: char| c.is_ascii_digit()).unwrap_or(raw.len());
    let (word, number) = raw.split_at(split);
    let number = number.trim();
    if number.len() > 4 || !number.chars().all(|c| c.is_ascii_alphanumeric()) { return None; }
    let word: String = word.chars().filter(|c| c.is_alphabetic()).collect();
    let kind = match word.as_str() {
        "" if !number.is_empty() => "Verse",
        "v" => "Verse",
        "c" => "Chorus",
        "p" | "pc" => "PreChorus",
        "b" => "Bridge",
        "i" => "Intro",
        "e" | "end" => "Ending",
        "t" => "Tag",
        word => sections::kind(word, !number.is_empty())?,
    };
    Some((kind, number.to_owned()))
}

/// Collects sections by the key that the order of the source uses.
#[derive(Default)]
struct Parts {
    sections: Vec<(Option<(&'static str, String)>, Section)>,
    keys: HashMap<String, usize>,
}

impl Parts {
    fn at(&mut self, raw: &str) -> usize {
        let part = part(raw);
        // Verse and chorus without a number are the first of their kind, as "C" and "C1" in one file.
        let key = part.as_ref().map_or_else(|| raw.trim().to_lowercase(), |(k, n)| format!("{k}{}", if n.is_empty() { "1" } else { n }));
        *self.keys.entry(key).or_insert_with(|| {
            self.sections.push((part, Section { name: raw.trim().to_owned(), slides: Vec::new() }));
            self.sections.len() - 1
        })
    }
    fn known(&self, raw: &str) -> Option<usize> {
        let key = part(raw).map_or_else(|| raw.trim().to_lowercase(), |(k, n)| format!("{k}{}", if n.is_empty() { "1".into() } else { n }));
        self.keys.get(&key).copied()
    }
    /// The number says something only when there is more than one of a kind; verses always keep it.
    fn named(self) -> Vec<Section> {
        let mut count: HashMap<&str, usize> = HashMap::new();
        self.sections.iter().flat_map(|(p, _)| p).for_each(|(k, _)| *count.entry(*k).or_default() += 1);
        let count: HashMap<String, usize> = count.into_iter().map(|(k, n)| (k.to_owned(), n)).collect();
        self.sections.into_iter().map(|(part, mut section)| {
            if let Some((kind, number)) = part {
                section.name = if number.is_empty() || kind != "Verse" && number == "1" && count[kind] == 1 { kind.to_owned() } else { format!("{kind} {number}") };
            }
            section
        }).collect()
    }
}

/// Trims, drops what has no words, and plays a section with the same words again instead of keeping it twice.
fn finish(mut song: Song) -> Result<Song, String> {
    let mut place = vec![None; song.sections.len()];
    let mut kept: Vec<Section> = Vec::new();
    let words = |s: &Section| s.slides.iter().flatten().flat_map(|l| l.split_whitespace()).collect::<Vec<_>>().join(" ").to_lowercase();
    for (i, mut section) in std::mem::take(&mut song.sections).into_iter().enumerate() {
        for slide in &mut section.slides {
            slide.iter_mut().for_each(|l| *l = l.split_whitespace().collect::<Vec<_>>().join(" "));
            slide.retain(|l| !l.is_empty());
        }
        section.slides.retain(|s| !s.is_empty());
        if section.slides.is_empty() { continue; }
        place[i] = Some(kept.iter().position(|k| words(k) == words(&section)).unwrap_or_else(|| { kept.push(section); kept.len() - 1 }));
    }
    if kept.is_empty() { return Err("there are no lyrics in it".into()); }
    let order = if song.order.is_empty() { (0..place.len()).collect() } else { std::mem::take(&mut song.order) };
    song.order = order.into_iter().filter_map(|i| place.get(i).copied().flatten()).collect();
    if song.order.is_empty() { song.order = (0..kept.len()).collect(); }
    song.title = song.title.split_whitespace().collect::<Vec<_>>().join(" ");
    song.sections = kept;
    Ok(song)
}

fn number(s: &str) -> Option<u32> {
    s.trim().trim_start_matches('#').parse().ok().filter(|n| *n > 0)
}

fn xml(words: &str) -> Result<Song, String> {
    let doc = roxmltree::Document::parse(words).map_err(|_| "it is not a song file that we can read".to_owned())?;
    let root = doc.root_element();
    if root.tag_name().name() != "song" { return Err("it is not a song file".into()); }
    let child = |name: &str| root.children().find(|n| n.tag_name().name() == name);
    if child("properties").is_some() { Ok(openlyrics(root)) } else { child("lyrics").map(|_| opensong(root)).ok_or_else(|| "there are no lyrics in it".into()) }
}

fn openlyrics(root: roxmltree::Node) -> Song {
    fn words(node: roxmltree::Node, out: &mut String) {
        for n in node.children() {
            match n.tag_name().name() {
                _ if n.is_text() => out.push_str(&n.text().unwrap_or_default().replace(['\r', '\n', '\t'], " ")),
                "br" => out.push('\n'),
                "comment" => {}
                _ => words(n, out),
            }
        }
    }
    let all = |name: &'static str| root.descendants().filter(move |n| n.tag_name().name() == name);
    let plain = |name: &'static str| all(name).find_map(|n| n.text()).unwrap_or_default().to_owned();
    let (mut parts, mut authored, mut seen) = (Parts::default(), false, HashSet::new());
    let mut first = Vec::new();
    for verse in all("verse") {
        let (name, lang) = (verse.attribute("name").unwrap_or("v1"), verse.attribute("lang").unwrap_or_default());
        // The same verse in another language stays in the song, but out of the order.
        let again = !seen.insert(name.to_lowercase());
        let i = if again { parts.at(&format!("{} {lang}", part(name).map_or(name.to_owned(), |(k, n)| format!("{k} {n}")))) } else { parts.at(name) };
        if !again { first.push(i); }
        let (mut slides, mut slide) = (Vec::new(), Vec::new());
        for lines in verse.children().filter(|n| n.tag_name().name() == "lines") {
            let mut out = String::new();
            words(lines, &mut out);
            slide.extend(out.split('\n').map(str::to_owned));
            if lines.attribute("break").is_some() { authored = true; slides.push(std::mem::take(&mut slide)); }
        }
        slides.push(slide);
        parts.sections[i].1.slides.extend(slides);
    }
    let order: Vec<usize> = plain("verseOrder").split_whitespace().filter_map(|v| parts.known(v)).collect();
    Song { title: plain("title"), ccli: number(&plain("ccliNo")), sections: parts.named(), order: if order.is_empty() { first } else { order }, authored }
}

fn opensong(root: roxmltree::Node) -> Song {
    let get = |name: &str| root.children().find(|n| n.tag_name().name() == name).and_then(|n| n.text()).unwrap_or_default().to_owned();
    let (mut parts, mut authored, mut head) = (Parts::default(), false, "V".to_owned());
    for line in get("lyrics").lines() {
        let line = line.trim_end();
        match line.chars().next() {
            None | Some('.' | ';') => continue,
            Some('[') => { head = line.trim_matches(|c| c == '[' || c == ']').trim().to_owned(); continue; }
            Some('-') if line.starts_with("---") || line.starts_with("-!!") => continue,
            _ => {}
        }
        // "1Amazing grace" under [V] is a line of verse 1
        let (head, line) = match line.chars().next().filter(char::is_ascii_digit) {
            Some(n) => (format!("{}{n}", head.trim_end_matches(|c: char| c.is_ascii_digit())), &line[1..]),
            None => (head.clone(), line),
        };
        let i = parts.at(&head);
        let slides = &mut parts.sections[i].1.slides;
        if slides.is_empty() { slides.push(Vec::new()); }
        for (n, slide) in line.replace('_', "").split("||").enumerate() {
            if n > 0 { authored = true; slides.push(Vec::new()); }
            slides.last_mut().expect("just added").extend(slide.split('|').map(str::to_owned));
        }
    }
    let order = get("presentation").split_whitespace().filter_map(|v| parts.known(v)).collect();
    Song { title: get("title"), ccli: number(&get("ccli")), sections: parts.named(), order, authored }
}

/// Takes the chords out of a line. A line with chords only becomes empty.
fn without_chords(line: &str) -> String {
    let mut out = String::new();
    let mut rest = line;
    while let Some((before, after)) = rest.split_once('[') {
        out.push_str(before);
        match after.split_once(']') { Some((_, tail)) => rest = tail, None => { out.push('['); rest = after; } }
    }
    out.push_str(rest);
    out
}

fn chordpro(words: &str) -> Song {
    let mut song = Song::default();
    let mut parts = Parts::default();
    let (mut at, mut skip, mut count, mut inside): (Option<usize>, bool, HashMap<&str, usize>, bool) = (None, false, HashMap::new(), false);
    let mut section = |parts: &mut Parts, order: &mut Vec<usize>, kind: &'static str, label: &str| {
        let label = label.trim().trim_start_matches("label=").trim_matches('"');
        let i = if part(label).is_some_and(|(_, n)| !n.is_empty()) || !label.is_empty() && part(label).is_none() { parts.at(label) } else {
            let n = count.entry(kind).or_default();
            *n += 1;
            parts.at(&format!("{kind} {n}"))
        };
        order.push(i);
        i
    };
    for line in words.lines() {
        let line = line.trim();
        if line.starts_with('#') { continue; }
        if let Some(directive) = line.strip_prefix('{').and_then(|l| l.strip_suffix('}')) {
            let (name, value) = directive.split_once([':', ' ']).unwrap_or((directive, ""));
            let (name, value) = (name.trim().to_lowercase(), value.trim());
            let start = name.strip_prefix("start_of_").or(match name.as_str() { "sov" => Some("verse"), "soc" => Some("chorus"), "sob" => Some("bridge"), "sot" => Some("tab"), "sog" => Some("grid"), _ => None });
            match (start, name.as_str()) {
                (Some(kind @ ("tab" | "grid" | "abc" | "ly" | "svg" | "textblock")), _) => { let _ = kind; skip = true; }
                (Some(kind), _) => { at = Some(section(&mut parts, &mut song.order, part(kind).map_or("Verse", |p| p.0), if part(kind).is_some() { value } else { kind })); inside = true; }
                (_, "title" | "t") => song.title = value.to_owned(),
                (_, "ccli") => song.ccli = number(value),
                (_, "meta") => match value.split_once(' ') { Some(("title", v)) => song.title = v.to_owned(), Some(("ccli", v)) => song.ccli = number(v), _ => {} },
                (_, "chorus") => { if let Some(i) = parts.known(if value.is_empty() { "chorus" } else { value }) { song.order.push(i); } at = None; }
                (_, "comment" | "c" | "ci" | "comment_italic" | "cb" | "comment_box") if !inside && part(value).is_some() => at = Some(section(&mut parts, &mut song.order, part(value).expect("just seen").0, value)),
                _ if name.starts_with("end_of_") || matches!(name.as_str(), "eov" | "eoc" | "eob" | "eot" | "eog") => { at = None; skip = false; inside = false; }
                _ => {}
            }
            continue;
        }
        if skip { continue; }
        if line.is_empty() { if !inside { at = None; } continue; }
        let plain = without_chords(line);
        if plain.trim().is_empty() { continue; }
        if !inside && line.starts_with('[') && line.ends_with(']') && part(line).is_some() && line.len() > 3 {
            at = Some(section(&mut parts, &mut song.order, part(line).expect("just seen").0, line));
            continue;
        }
        let i = *at.get_or_insert_with(|| section(&mut parts, &mut song.order, "Verse", ""));
        let slides = &mut parts.sections[i].1.slides;
        if slides.is_empty() { slides.push(Vec::new()); }
        slides[0].push(plain);
    }
    song.sections = parts.named();
    song
}

fn freeshow(words: &str) -> Result<Song, String> {
    let bad = || "it is not a FreeShow song".to_owned();
    let doc: Value = serde_json::from_str(words).map_err(|_| bad())?;
    let show = doc.get(1).filter(|v| v.is_object()).unwrap_or(&doc);
    let slides = show["slides"].as_object().ok_or_else(bad)?;
    let layouts = show["layouts"].as_object().ok_or_else(bad)?;
    let active = show["settings"]["activeLayout"].as_str().unwrap_or_default();
    let layout = layouts.get(active).or_else(|| layouts.values().next()).ok_or_else(bad)?;
    let lines = |id: &str| -> Vec<String> {
        slides.get(id).and_then(|s| s["items"].as_array()).into_iter().flatten()
            .filter(|i| i["type"].as_str().is_none_or(|t| t == "text"))
            .flat_map(|i| i["lines"].as_array().into_iter().flatten())
            .map(|l| l["text"].as_array().into_iter().flatten().filter_map(|t| t["value"].as_str()).collect::<String>())
            .collect()
    };
    let (mut song, mut parts, mut count) = (Song { authored: true, ..Default::default() }, Parts::default(), HashMap::<String, usize>::new());
    let mut seen: HashMap<&str, usize> = HashMap::new();
    for entry in layout["slides"].as_array().into_iter().flatten() {
        let Some(id) = entry["id"].as_str() else { continue };
        if entry["disabled"].as_bool() == Some(true) { continue; }
        let Some(slide) = slides.get(id) else { continue };
        let i = *seen.entry(id).or_insert_with(|| {
            let group = slide["globalGroup"].as_str().or_else(|| slide["group"].as_str()).unwrap_or("verse");
            let name = part(group).map_or_else(|| group.replace('_', " "), |p| p.0.to_owned());
            let n = count.entry(name.clone()).or_default();
            *n += 1;
            let i = parts.at(&format!("{name} {n}"));
            let children = slide["children"].as_array().into_iter().flatten().filter_map(Value::as_str);
            parts.sections[i].1.slides = std::iter::once(id).chain(children).map(lines).collect();
            i
        });
        song.order.push(i);
    }
    song.title = show["name"].as_str().unwrap_or_default().to_owned();
    song.ccli = show["meta"]["CCLI"].as_str().and_then(number);
    song.sections = parts.named();
    Ok(song)
}

fn propresenter7(bytes: &[u8]) -> Result<Song, String> {
    let file = propresenter::single(bytes)?;
    if file.bible_reference.is_some() { return Err("it holds Bible verses, not a song".into()); }
    let groups = file.groups.iter().map(|g| (g.id.as_str(), g.name.as_str(), g.slides.iter().filter(|s| s.enabled).map(|s| {
        slide_lines(s.elements.iter().filter_map(|e| match e { Element::Text(t) => Some((t.rect[1], t.text.clone())), _ => None }).collect())
    }).collect())).collect();
    let order = file.arrangements.iter().find(|a| Some(&a.id) == file.selected_arrangement.as_ref());
    let order = order.into_iter().flat_map(|a| &a.groups).map(String::as_str).collect::<Vec<_>>();
    Ok(Song { ccli: file.ccli_song_number, ..propresenter_song(groups, &order) })
}

fn propresenter6(words: &str) -> Result<Song, String> {
    use base64::Engine;
    let doc = roxmltree::Document::parse(words).map_err(|_| "it is not a ProPresenter 6 file".to_owned())?;
    let root = doc.root_element();
    if root.tag_name().name() != "RVPresentationDocument" { return Err("it is not a ProPresenter 6 file".into()); }
    fn all<'a, 'i>(node: roxmltree::Node<'a, 'i>, name: &'static str) -> impl Iterator<Item = roxmltree::Node<'a, 'i>> {
        node.descendants().filter(move |n| n.tag_name().name() == name)
    }
    let value = |node: roxmltree::Node, name: &str| node.children().find(|n| n.attribute("rvXMLIvarName") == Some(name))
        .and_then(|n| n.text()).unwrap_or_default().to_owned();
    let decoded = |node, name| base64::engine::general_purpose::STANDARD
        .decode(value(node, name).split_whitespace().collect::<String>()).ok().filter(|b| !b.is_empty());
    let text_box = |node| {
        // "{20 20 0 1880 1040}": left, top, depth, width, height
        let top = value(node, "position").split_whitespace().nth(1).and_then(|y| y.parse().ok()).unwrap_or(0.0);
        // A Mac writes only the RTF. Windows adds the same words as plain text.
        let words = decoded(node, "PlainText").map(|b| text(&b)).or_else(|| decoded(node, "RTFData").map(|b| rtf::plain_text(&b)));
        Some((top, words?))
    };
    let groups = all(root, "RVSlideGrouping").map(|g| {
        let slides = all(g, "RVDisplaySlide").filter(|s| s.attribute("enabled") != Some("false"))
            .map(|s| slide_lines(all(s, "RVTextElement").filter_map(text_box).collect())).collect();
        (g.attribute("uuid").unwrap_or_default(), g.attribute("name").unwrap_or_default(), slides)
    }).collect();
    let selected = root.attribute("selectedArrangementID").unwrap_or_default();
    let order: Vec<&str> = all(root, "RVSongArrangement").find(|a| a.attribute("uuid") == Some(selected))
        .into_iter().flat_map(|a| all(a, "NSString")).filter_map(|n| n.text()).map(str::trim).collect();
    Ok(Song { ccli: number(root.attribute("CCLISongNumber").unwrap_or_default()), ..propresenter_song(groups, &order) })
}

/// The lines of one slide, from the top text box to the bottom one.
fn slide_lines(mut boxes: Vec<(f32, String)>) -> Vec<String> {
    boxes.sort_by(|a, b| a.0.total_cmp(&b.0));
    boxes.iter().flat_map(|(_, words)| words.split(['\n', '\r', '\u{b}', '\u{2028}', '\u{2029}'])).map(str::to_owned).collect()
}

/// Groups as (ID, name, slides). ProPresenter allows two groups with one name: they stay apart. The song has no title
/// here, so it gets the name of the file, as in ProPresenter: a copied song keeps the CCLI title of the first one.
fn propresenter_song(groups: Vec<(&str, &str, Vec<Vec<String>>)>, order: &[&str]) -> Song {
    let (mut parts, mut ids) = (Parts::default(), HashMap::new());
    for (id, name, slides) in groups {
        let name = if name.trim().is_empty() { "Verse" } else { name.trim() };
        let kind = part(name).map_or(name, |(kind, _)| kind);
        let free = std::iter::once(name.to_owned()).chain((2..).map(|n| format!("{kind} {n}"))).find(|n| parts.known(n).is_none());
        let i = parts.at(&free.expect("the numbers never end"));
        parts.sections[i].1.slides = slides;
        ids.insert(id, i);
    }
    Song { order: order.iter().filter_map(|id| ids.get(id).copied()).collect(), sections: parts.named(), authored: true, ..Default::default() }
}

/// "v1 c1" in the OpenLP database; the words can hold {tags}, [chords] and [---] between slides.
fn openlp(title: String, lyrics: &str, order: &str, ccli: &str) -> Result<Song, String> {
    let doc = roxmltree::Document::parse(lyrics).map_err(|_| "its lyrics cannot be read".to_owned())?;
    let (mut parts, mut authored) = (Parts::default(), false);
    for verse in doc.descendants().filter(|n| n.tag_name().name() == "verse") {
        let i = parts.at(&format!("{}{}", verse.attribute("type").unwrap_or("v"), verse.attribute("label").unwrap_or("1")));
        let words = verse.text().unwrap_or_default().replace("[--}{--]", "[---]");
        let slides: Vec<_> = words.split("[---]").collect();
        authored |= slides.len() > 1;
        parts.sections[i].1.slides.extend(slides.into_iter().map(|s| s.lines().map(|l| without_chords(&without_tags(l))).collect()));
    }
    let order = order.split_whitespace().filter_map(|v| parts.known(v)).collect();
    finish(Song { title, ccli: number(ccli), sections: parts.named(), order, authored })
}

/// OpenLP writes colours and italics as "{r}" and "{/r}".
fn without_tags(line: &str) -> String {
    let mut out = String::new();
    let mut rest = line;
    while let Some((before, after)) = rest.split_once('{') {
        out.push_str(before);
        match after.split_once('}').filter(|(tag, _)| tag.len() < 12 && tag.chars().all(|c| c.is_ascii_alphanumeric() || c == '/')) {
            Some((_, tail)) => rest = tail,
            None => { out.push('{'); rest = after; }
        }
    }
    out.push_str(rest);
    out
}

/// EasyWorship: an empty line starts a slide, and a line such as "Verse 1" starts a section.
fn easyworship(title: String, words: &str, ccli: &str) -> Result<Song, String> {
    let (mut song, mut parts, mut at, mut verse) = (Song { title, ccli: number(ccli), authored: true, ..Default::default() }, Parts::default(), None, 0);
    let plain = if words.trim_start().starts_with("{\\rtf") { rtf::plain_text(words.as_bytes()) } else { words.to_owned() };
    let blocks = plain.lines().map(str::trim).fold(vec![Vec::new()], |mut all: Vec<Vec<&str>>, line| {
        if line.is_empty() { all.push(Vec::new()); } else { all.last_mut().expect("never empty").push(line); }
        all
    });
    for mut block in blocks.into_iter().filter(|b| !b.is_empty()) {
        // "Verse 1", "Chorus (softly)"
        let head = block[0].split('(').next().unwrap_or_default().trim();
        if head.len() > 1 && part(head).is_some_and(|p| p.0.len() > 1) && !head.chars().all(|c| c.is_ascii_digit()) {
            let i = parts.at(head);
            song.order.push(i);
            at = Some(i);
            block.remove(0);
        } else if at.is_none() {
            verse += 1;
            song.order.push(parts.at(&format!("Verse {verse}")));
        }
        let i = at.unwrap_or_else(|| *song.order.last().expect("just added"));
        parts.sections[i].1.slides.push(block.into_iter().map(str::to_owned).collect());
    }
    song.sections = parts.named();
    finish(song)
}

fn database(path: &Path) -> Result<Vec<Song>, String> {
    use rusqlite::{Connection, OpenFlags};
    let open = |p: &Path| Connection::open_with_flags(p, OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX).map_err(|_| "the database cannot be opened".to_owned());
    let has = |db: &Connection, table: &str| db.query_row("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?1", [table], |_| Ok(())).is_ok();
    // Numbers and words are kept in either type, by version
    let field = |row: &rusqlite::Row, i: usize| match row.get_ref(i) {
        Ok(rusqlite::types::ValueRef::Text(t) | rusqlite::types::ValueRef::Blob(t)) => text(t),
        Ok(rusqlite::types::ValueRef::Integer(n)) => n.to_string(),
        _ => String::new(),
    };
    let unreadable = |e: rusqlite::Error| format!("the database cannot be read: {e}");
    let db = open(path)?;
    if has(&db, "songs") {
        let mut query = db.prepare("SELECT title, lyrics, verse_order, ccli_number FROM songs ORDER BY id").map_err(unreadable)?;
        let rows = query.query_map([], |r| Ok([0, 1, 2, 3].map(|i| field(r, i)))).map_err(unreadable)?;
        return Ok(rows.flatten().filter_map(|[title, lyrics, order, ccli]| openlp(title, &lyrics, &order, &ccli).ok()).collect());
    }
    if has(&db, "song") {
        let words = path.with_file_name("SongWords.db");
        if !words.is_file() { return Err("SongWords.db must be next to Songs.db".into()); }
        let words = open(&words)?;
        let mut lyric = words.prepare("SELECT words FROM word WHERE song_id = ?1").map_err(unreadable)?;
        let mut query = db.prepare("SELECT rowid, title, vendor_id FROM song ORDER BY rowid").map_err(unreadable)?;
        let rows = query.query_map([], |r| Ok((r.get::<_, i64>(0)?, field(r, 1), field(r, 2)))).map_err(unreadable)?;
        return Ok(rows.flatten().filter_map(|(id, title, ccli)| {
            let words = lyric.query_row([id], |r| Ok(field(r, 0))).ok()?;
            easyworship(title, &words, &ccli).ok()
        }).collect());
    }
    Err("this database holds no songs that we can read".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parts_of_other_languages_get_the_group_names_of_the_app() {
        for (raw, kind, number) in [("v1", "Verse", "1"), ("Coro", "Chorus", ""), ("Estrofa 2", "Verse", "2"), ("第二節", "Verse", "2"),
            ("【副歌】", "Chorus", ""), ("2. Strophe", "Verse", "2"), ("e", "Ending", ""), ("Verse 1a", "Verse", "1a")] {
            assert_eq!(part(raw), Some((kind, number.to_owned())), "{raw}");
        }
        assert_eq!(part("Cantaré"), None);
    }

    fn data(name: &str) -> PathBuf { Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/songs").join(name) }
    fn names(s: &Song) -> Vec<&str> { s.sections.iter().map(|s| s.name.as_str()).collect() }
    fn sung(s: &Song) -> String { s.order.iter().map(|&i| s.sections[i].name.as_str()).collect::<Vec<_>>().join(", ") }

    /// openlyrics.xml and songs.sqlite were written by OpenLP 3.1.7, the .show file by FreeShow 1.6.8.
    #[test]
    fn files_of_the_programs_themselves_are_read() {
        let xml = read(&data("openlyrics.xml")).unwrap().remove(0);
        let openlp = read(&data("songs.sqlite")).unwrap().remove(0);
        for song in [&xml, &openlp] {
            assert_eq!((song.title.as_str(), song.ccli, song.authored), ("Amazing Grace", Some(22025), true));
            assert_eq!(sung(song), "Verse 1, Chorus, Verse 2, Chorus");
            let first = song.sections.iter().find(|s| s.name == "Verse 1").unwrap();
            assert_eq!(first.slides, [["Amazing grace, how sweet the sound", "That saved a wretch like me"], ["I once was lost, but now am found", "Was blind, but now I see"]]);
            assert_eq!(song.sections.iter().find(|s| s.name == "Chorus").unwrap().slides[0][0], "Praise God, praise God");
        }
        let show = read(&data("Amazing Grace.show")).unwrap().remove(0);
        assert_eq!(show.sections.iter().map(|s| s.slides.len()).sum::<usize>(), 8);
        assert_eq!(names(&show)[..4], ["Verse 1", "Verse 2", "Chorus", "Verse 3"]);
        assert_eq!(show.sections[0].slides[0], ["Amazing grace, how sweet the sound", "That saved a wretch like me"]);
    }

    /// Amazing Grace.pro6 and Come Thou Fount.pro are samples of ProPresenter-Parser (NOTICE), written by ProPresenter 6
    /// on Windows and 7 on a Mac.
    #[test]
    fn single_files_of_propresenter_are_read() {
        let song = read(&data("Amazing Grace.pro6")).unwrap().remove(0);
        assert_eq!((song.title.as_str(), sung(&song).as_str(), song.authored), ("Amazing Grace", "Verse 1, Verse 2, Verse 3, Verse 4", true));
        assert_eq!(song.sections[0].slides, [["Amazing grace how sweet the sound", "That saved a wretch like me"], ["I once was lost but now I'm found", "Was blind but now I see"]]);
        // With its arrangement selected, a Mac file (RTF only), and a slide that is switched off
        let file = text(&std::fs::read(data("Amazing Grace.pro6")).unwrap());
        let id = |name: &str| file.split(&format!("name=\"{name}\"")).nth(1).unwrap().split("uuid=\"").nth(1).unwrap().split('"').next().unwrap();
        let (groups, order) = file.split_once("<RVSongArrangement").unwrap();
        let mac = format!("{groups}<RVSongArrangement{}", order.replace(id("Verse 1"), id("Verse 4"))).replace("\"PlainText\"", "\"None\"")
            .replace("selectedArrangementID=\"\"", &format!("selectedArrangementID=\"{}\"", id("Worship")));
        let arranged = finish(propresenter6(&mac).unwrap()).unwrap();
        assert_eq!(arranged.sections, song.sections);
        assert_eq!(sung(&arranged), "Verse 4, Verse 2, Verse 3, Verse 4");
        let off = finish(propresenter6(&file.replace("enabled=\"true\"", "enabled=\"false\"")).unwrap());
        assert!(off.is_err() && propresenter6("<song/>").is_err());

        let song = read(&data("Come Thou Fount.pro")).unwrap().remove(0);
        assert_eq!((song.title.as_str(), song.ccli), ("Come Thou Fount", Some(108389)));
        let words = &song.sections.iter().find(|s| s.name == "Song").unwrap().slides;
        assert_eq!((words.len(), words[0][1].as_str()), (3, "Streams of mercy, never ceasing, Call for songs of loudest praise."));
        // Any file can end in .pro
        assert!(propresenter7(b"-keep class org.example.** { *; }").is_err() && propresenter7(b"").and_then(finish).is_err());
    }

    #[test]
    fn propresenter_groups_with_one_name_stay_apart() {
        let slide = |words: &str| vec![slide_lines(vec![(540.0, "below".into()), (20.0, words.into())])];
        let song = finish(propresenter_song(vec![("a", "Verse", slide("One\u{2028}Two")), ("b", "Chorus", slide("Three")), ("c", "Verse", slide("Four")), ("d", "", slide("Five"))], &["a", "b", "c", "b", "gone"])).unwrap();
        assert_eq!(names(&song), ["Verse", "Chorus", "Verse 2", "Verse 3"]);
        assert_eq!(sung(&song), "Verse, Chorus, Verse 2, Chorus");
        assert_eq!(song.sections[0].slides, [["One", "Two", "below"]]);
    }

    #[test]
    fn opensong_keeps_numbered_lines_the_order_and_slide_breaks() {
        let song = finish(xml(r#"<?xml version="1.0"?><song><title>Test</title><ccli>5</ccli><presentation>V1 C V2 C</presentation><lyrics>[V]
.G       C
1Amazing grace, how sweet
2'Twas grace that taught
1 That saved a wretch
2 And grace my fears
; a note
[C]
 Praise_ God||Praise him|for ever
</lyrics></song>"#).unwrap()).unwrap();
        assert_eq!(sung(&song), "Verse 1, Chorus, Verse 2, Chorus");
        assert_eq!(song.sections[0].slides, [["Amazing grace, how sweet", "That saved a wretch"]]);
        assert_eq!(song.sections[2].slides, [vec!["Praise God"], vec!["Praise him", "for ever"]]);
        assert!(song.authored);
    }

    #[test]
    fn chordpro_loses_its_chords_and_plays_the_chorus_again() {
        let song = finish(chordpro("{title: Test}\n{ccli: 77}\n# note\n{sov}\nA[G]mazing [C]grace\n[G] [C]\nhow sweet\n{eov}\n\n{soc}\nPraise [D]God\n{eoc}\n{start_of_verse: Verse 2}\nSecond\n{end_of_verse}\n{chorus}\n{sot}\ne|--1--|\n{eot}\n{comment: Bridge}\nLast\n")).unwrap();
        assert_eq!((song.title.as_str(), song.ccli), ("Test", Some(77)));
        assert_eq!(sung(&song), "Verse 1, Chorus, Verse 2, Chorus, Bridge");
        assert_eq!(song.sections[0].slides, [["Amazing grace", "how sweet"]]);
        // Without directives an empty line starts a verse, and the same words are the same section
        let plain = finish(chordpro("One\nTwo\n\nThree\n\nOne\nTwo")).unwrap();
        assert_eq!(sung(&plain), "Verse 1, Verse 2, Verse 1");
    }

    #[test]
    fn easyworship_databases_are_read() {
        let dir = std::env::temp_dir().join(format!("mp-ew-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let _ = std::fs::remove_file(dir.join("Songs.db"));
        let _ = std::fs::remove_file(dir.join("SongWords.db"));
        let songs = rusqlite::Connection::open(dir.join("Songs.db")).unwrap();
        songs.execute_batch("CREATE TABLE song (rowid INTEGER PRIMARY KEY, title TEXT, author TEXT, copyright TEXT, vendor_id INTEGER); INSERT INTO song VALUES (7, 'Test', 'A', '', 12), (8, 'Empty', '', '', 0);").unwrap();
        let words = rusqlite::Connection::open(dir.join("SongWords.db")).unwrap();
        words.execute("CREATE TABLE word (song_id INTEGER, words TEXT)", []).unwrap();
        words.execute("INSERT INTO word VALUES (7, ?1)", [r"{\rtf1\ansi\ansicpg1252{\fonttbl{\f0 Arial;}}\f0 Verse 1\par Amazing grace\par how sweet\par\par I once was lost\par\par Chorus\par God\rquote s praise\par}"]).unwrap();
        drop((songs, words));
        assert_eq!(find(&[dir.clone()]), [dir.join("Songs.db")]);
        let all = read(&dir.join("Songs.db")).unwrap();
        std::fs::remove_dir_all(&dir).unwrap();
        assert_eq!(all.len(), 1);
        assert_eq!((sung(&all[0]).as_str(), all[0].ccli), ("Verse 1, Chorus", Some(12)));
        assert_eq!(all[0].sections[0].slides, [vec!["Amazing grace", "how sweet"], vec!["I once was lost"]]);
        assert_eq!(all[0].sections[1].slides[0][0], "God\u{2019}s praise");
    }

    #[test]
    fn a_broken_file_says_why() {
        assert!(xml("<song").is_err() && xml("<settings/>").is_err() && freeshow("[]").is_err());
        assert!(finish(xml("<song><lyrics></lyrics></song>").unwrap()).is_err());
        assert_eq!(text(b"\xff\xfeA\x00"), "A");
        assert_eq!(text(b"caf\xe9"), "caf\u{e9}");
    }

    #[test]
    fn a_verse_in_a_second_language_stays_out_of_the_order() {
        let song = finish(xml(r#"<song xmlns="http://openlyrics.info/namespace/2009/song"><properties><titles><title>T</title></titles></properties><lyrics><verse name="v1" lang="en"><lines>Grace</lines></verse><verse name="v1" lang="id"><lines>Anugerah</lines></verse><verse name="b"><lines>God<comment>softly</comment> is
 good</lines></verse></lyrics></song>"#).unwrap()).unwrap();
        assert_eq!(names(&song), ["Verse 1", "Verse 1 id", "Bridge"]);
        assert_eq!(sung(&song), "Verse 1, Bridge");
        assert_eq!(song.sections[2].slides, [["God is good"]]);
    }

    #[test]
    fn songs_of_the_programs_on_this_computer_are_found() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/data/songs");
        let home = std::env::temp_dir().join(format!("mp-song-places-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&home);
        let put = |from: &str, to: &str| {
            let to = home.join(to);
            std::fs::create_dir_all(to.parent().unwrap()).unwrap();
            std::fs::copy(data.join(from), to).unwrap();
        };
        let look = || installed_in(Some(home.clone()), Some(home.join("AppData")), Some(home.join("Public")));
        assert!(look().is_empty());
        std::fs::create_dir_all(home.join("Documents/OpenSong/Songs")).unwrap();
        assert!(look().is_empty(), "a program without songs");
        put("songs.sqlite", "AppData/openlp/data/songs/songs.sqlite");
        put("Amazing Grace.show", "OneDrive/Documents/FreeShow/Shows/Amazing Grace.show");
        put("songs.sqlite", "Public/Documents/Softouch/EasyWorship/Default/v6.1/Databases/Data/Songs.db");
        put("Amazing Grace.pro6", "Documents/ProPresenter6/Amazing Grace.pro6");
        let found = look();
        assert_eq!(found.iter().map(|(name, _)| *name).collect::<Vec<_>>(), ["OpenLP", "EasyWorship", "ProPresenter 6", "FreeShow"]);
        assert!(found.iter().all(|(_, path)| path.exists()));
        std::fs::remove_dir_all(&home).unwrap();
    }
}
