//! lyricref: the lyric-reference stage of the spelling net. Finds published references for a song
//! (LRCLIB, the kidung.co hymnal wiki, web pages through SearXNG), compares them word by word with
//! our text, and lets a Claude adjudicator decide what the references leave open. Runs at prep time,
//! never on a live edit. See docs/text/lyric-references.md.

pub mod adjudicate;
pub mod align;
pub mod compare;
pub mod sources;
pub mod stage;
pub mod text;
