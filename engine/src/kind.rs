//! What a slide shows, for the automatic look and stage layouts (core::show) and the cutover's
//! choices that repeat them (engine::cutover). App terms, kept apart from look names (the church's
//! old "Khotbah" look was their full-picture look).

use crate::model::{Action, Element, Presentation, Slide};
use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Kind {
    /// Pictures or video without text (announcements, videos).
    FullPicture,
    /// Text outside scripture: songs, and text slides anywhere else.
    Lyrics,
    /// Text in the Ayat library or a MakeScripture presentation.
    Scripture,
    /// A sermon or presentation deck ("Khotbah"): picture slides of the PPT library (owner,
    /// 2026-12-11), and imported PPTX/PDF slides. Its look is the full-picture look's copy.
    Presentation,
}

/// The owner's look per kind (2026-12-11): one word for the kind, its look and its stage layout. They
/// win over what the library does most, where the library has the name.
pub const LOOK_DEFAULTS: [(Kind, &str); 4] = [
    (Kind::Lyrics, "Lirik"),
    (Kind::Scripture, "Ayat"),
    (Kind::FullPicture, "Pengumuman"),
    (Kind::Presentation, "Khotbah"),
];

/// The kind of `slide` of `p`; None for a slide with neither text nor a picture (it changes nothing).
pub fn kind(p: &Presentation, slide: &Slide) -> Option<Kind> {
    let text = slide.elements.iter().any(|e| matches!(e, Element::Text(t) if !t.text.trim().is_empty()));
    let picture = slide.elements.iter().any(|e| matches!(e, Element::Image { .. } | Element::Video { .. }))
        || slide.actions.iter().any(|a| matches!(a, Action::Media { foreground: false, .. }));
    match (text, picture) {
        (true, _) if p.library.eq_ignore_ascii_case("ayat") || p.bible_reference.is_some() => Some(Kind::Scripture),
        (true, _) => Some(Kind::Lyrics),
        // a deck: the PPT library's pictures, or an imported PPTX/PDF slide (its text kept aside)
        (false, true) if p.library.eq_ignore_ascii_case("ppt") || slide.source_text.is_some() => Some(Kind::Presentation),
        (false, true) => Some(Kind::FullPicture),
        (false, false) => None,
    }
}
