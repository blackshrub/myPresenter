//! Imports a ProPresenter 7 data folder and prints what came across; with a second argument it also
//! writes the whole library as JSON. Usage: pp_import <ProPresenter folder> [library.json]

use engine::model::{Action, Element, PlaylistItem, PlaylistNode};
use std::collections::BTreeMap;

fn main() {
    let mut args = std::env::args().skip(1);
    let root = std::path::PathBuf::from(args.next().expect("usage: pp_import <ProPresenter folder> [library.json]"));
    let t = std::time::Instant::now();
    let (lib, report) = engine::import::propresenter::import(&root);
    println!("imported in {:.2} s", t.elapsed().as_secs_f64());

    let mut per_library: BTreeMap<&str, (usize, usize)> = BTreeMap::new();
    let (mut texts, mut images, mut shapes, mut videos, mut empty_slides) = (0, 0, 0, 0, 0);
    let mut actions: BTreeMap<&str, usize> = BTreeMap::new();
    let mut fonts: BTreeMap<String, usize> = BTreeMap::new();
    for p in &lib.presentations {
        let slides: usize = p.groups.iter().map(|g| g.slides.len()).sum();
        let e = per_library.entry(&p.library).or_default();
        e.0 += 1;
        e.1 += slides;
        for s in p.groups.iter().flat_map(|g| &g.slides) {
            if s.elements.is_empty() {
                empty_slides += 1;
            }
            for el in &s.elements {
                match el {
                    Element::Text(t) => {
                        texts += 1;
                        *fonts.entry(format!("{} {}", t.font, t.size)).or_default() += 1;
                    }
                    Element::Image { .. } => images += 1,
                    Element::Shape { .. } => shapes += 1,
                    Element::Video { .. } => videos += 1,
                }
            }
            for a in &s.actions {
                let kind = match a {
                    Action::Media { .. } => "media",
                    Action::AudienceLook { .. } => "audience look",
                    Action::StageLayout { .. } => "stage layout",
                    Action::Timer { .. } => "timer",
                    Action::Clear { .. } => "clear",
                    Action::Prop { .. } => "prop",
                    Action::Message { .. } => "message",
                    Action::ClearGroup { .. } => "clear group",
                    Action::SlideDestination { .. } => "slide destination",
                    Action::Other { .. } => "other",
                };
                *actions.entry(kind).or_default() += 1;
            }
        }
    }
    println!("presentations by library (documents, slides): {per_library:?}");
    println!("elements: {texts} text, {images} image, {videos} video, {shapes} shape; {empty_slides} slides without visible elements");
    println!("slide actions: {actions:?}");
    let mut fonts: Vec<_> = fonts.into_iter().collect();
    fonts.sort_by(|a, b| b.1.cmp(&a.1));
    println!("top text styles: {:?}", &fonts[..fonts.len().min(6)]);
    let count = |nodes: &[PlaylistNode]| -> (usize, usize) {
        fn walk(n: &PlaylistNode, acc: &mut (usize, usize)) {
            acc.0 += 1;
            acc.1 += n.items.len();
            n.children.iter().for_each(|c| walk(c, acc));
        }
        let mut acc = (0, 0);
        nodes.iter().for_each(|n| walk(n, &mut acc));
        acc
    };
    println!("playlists (nodes, items): library {:?}, media {:?}, audio {:?}", count(&lib.playlists), count(&lib.media_playlists), count(&lib.audio_playlists));
    let service = lib.playlists.iter().find(|p| p.name == "IBADAH");
    if let Some(p) = service {
        let names: Vec<&str> = p.items.iter().map(|i| match i {
            PlaylistItem::Presentation { name, .. } | PlaylistItem::Media { name, .. } | PlaylistItem::Header { name } | PlaylistItem::Placeholder { name } | PlaylistItem::Cue { name } | PlaylistItem::StageNote { text: name } | PlaylistItem::Laptop { name } => name.as_str(),
        }).collect();
        println!("playlist IBADAH: {names:?}");
    }
    for s in &lib.screens {
        println!("screen {:<12} {:<28} {}x{} @ {} alpha {}{}", s.name, s.output, s.width, s.height, s.fps, s.alpha, if s.premultiplied_alpha { " premultiplied" } else { "" });
    }
    println!("looks: {:?}", lib.looks.iter().map(|l| l.name.as_str()).collect::<Vec<_>>());
    println!("timers: {:?}", lib.timers.iter().map(|t| (t.name.as_str(), t.countdown_seconds, t.allows_overrun)).collect::<Vec<_>>());
    println!("stage layouts: {:?}", lib.stage_layouts.iter().map(|l| (l.name.as_str(), l.elements.len())).collect::<Vec<_>>());
    println!("props: {:?}; messages: {:?}", lib.props.iter().map(|p| p.name.as_str()).collect::<Vec<_>>(), lib.messages);
    println!("skipped: {}", report.skipped.len());
    for (file, why) in report.skipped.iter().take(5) {
        println!("  {file}: {why}");
    }
    if let Some(out) = args.next() {
        std::fs::write(&out, serde_json::to_vec(&lib).expect("serialise")).expect("write json");
        println!("wrote {out} ({} KB)", std::fs::metadata(&out).map_or(0, |m| m.len() / 1024));
    }
}
