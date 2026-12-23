use super::*;

pub(super) const MP: &str = "urn:mypresenter:powerpoint:output:1";

#[derive(Clone, Debug)]
pub struct Clip {
    pub id: u32,
    /// First layer drawn above the video, even if no poster was supplied.
    pub overlay_start: usize,
    pub rect: [f32; 4],
    pub file: String,
    pub audio: bool,
    /// The off-air decoder could not read the start of the embedded stream.
    pub failed: bool,
    pub start: Option<usize>,
}

// Only internal parts. In particular, a playlist named movie.mp4 must never
// make the decoder open an external location.
fn supported(data: &[u8], file: &str, audio: bool) -> bool {
    let ext = file
        .rsplit('.')
        .next()
        .unwrap_or_default()
        .to_ascii_lowercase();
    match ext.as_str() {
        "mp4" | "m4v" | "mov" | "m4a" => data.get(4..8) == Some(b"ftyp"),
        "webm" | "mkv" => data.starts_with(&[0x1a, 0x45, 0xdf, 0xa3]),
        "avi" => data.starts_with(b"RIFF") && data.get(8..12) == Some(b"AVI "),
        "wav" if audio => data.starts_with(b"RIFF") && data.get(8..12) == Some(b"WAVE"),
        "mp3" if audio => {
            data.starts_with(b"ID3") || data.len() > 2 && data[0] == 0xff && data[1] & 0xe0 == 0xe0
        }
        "ogg" if audio => data.starts_with(b"OggS"),
        "flac" if audio => data.starts_with(b"fLaC"),
        _ => false,
    }
}

impl DeckSlide {
    pub(super) fn clip(
        &mut self,
        sp: Node,
        part: &str,
        rect: [f32; 4],
        pkg: &Package,
        media: &mut HashMap<String, Vec<u8>>,
    ) {
        let is_audio = sp
            .descendants()
            .any(|n| matches!(n.tag_name().name(), "audioFile" | "wavAudioFile"));
        let mut refs = sp
            .descendants()
            .filter(|n| {
                matches!(
                    n.tag_name().name(),
                    "videoFile" | "audioFile" | "wavAudioFile" | "media"
                )
            })
            .peekable();
        if refs.peek().is_none() {
            return;
        }
        let rels = pkg.rels(part);
        let id = sp
            .descendants()
            .find(|n| n.has_tag_name((P, "cNvPr")))
            .and_then(|n| n.attribute("id")?.parse().ok());
        let internal = refs.find_map(|n| {
            let file = rels.get(
                n.attribute((R, "embed"))
                    .or_else(|| n.attribute((R, "link")))?,
            )?;
            let base = file.strip_prefix("ppt/media/")?;
            if base.contains(['/', '\\', ':']) || base.len() > 160 {
                return None;
            }
            let data = pkg.files.get(file)?;
            supported(data, file, is_audio).then_some((file, data))
        });
        let (Some(id), Some((file, data))) = (id, internal) else {
            self.missing_media = true;
            return;
        };
        if self.clips.len() >= 8
            || rect.iter().any(|n| !n.is_finite())
            || rect[2] <= 0.
            || rect[3] <= 0.
        {
            self.missing_media = true;
            return;
        }
        media.entry(file.clone()).or_insert_with(|| data.clone());
        self.clips.push(Clip {
            id,
            overlay_start: self.slide.elements.len(),
            rect,
            file: file.clone(),
            audio: is_audio,
            failed: false,
            start: None,
        });
    }

    pub fn paragraph_ids(&self, element: usize) -> Vec<u32> {
        let Some(id) = self.anchors.get(&element).and_then(|a| a.id) else {
            return vec![];
        };
        let mut ids: Vec<_> = self
            .para_of
            .iter()
            .filter_map(|(&(shape, _), &i)| (shape == id).then_some(i as u32))
            .collect();
        ids.sort_unstable();
        ids
    }

    pub fn edit_effects(
        &mut self,
        alpha: Option<bool>,
        transition: &str,
        effect: &str,
    ) -> Result<(), String> {
        if !matches!(transition, "" | "cut" | "fade" | "wipe" | "push" | "split")
            || !matches!(effect, "" | "fade" | "wipe" | "circle" | "blinds")
            || !effect.is_empty() && self.effect_count == 0
        {
            return Err("Unsupported PowerPoint effect.".into());
        }
        if let Some(alpha) = alpha {
            self.slide.pptx_alpha = alpha;
        }
        self.transition_edit = transition.into();
        self.effect_edit = effect.into();
        Ok(())
    }
}
