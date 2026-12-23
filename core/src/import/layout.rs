//! Movable PowerPoint layers. Only booth-rendered pixels cross the connection.
//! Return the session baseline so undo and object IDs survive autosaves.
use super::*;
use engine::import::pptx::Deck;
use image::{
    ImageEncoder,
    codecs::png::{CompressionType, FilterType, PngEncoder},
};
use pb::deck_layer::Kind;

const INVALID: &str = "Open the current PowerPoint and select an editable object.";

fn geometry(element: &mut Element) -> Result<(Kind, &mut [f32; 4]), String> {
    match element {
        Element::Text(t) => Ok((Kind::Text, &mut t.rect)),
        Element::Shape { rect, .. } => Ok((Kind::Shape, rect)),
        Element::Image { name, rect, .. } => Ok((
            if name == "Background" {
                Kind::Background
            } else {
                Kind::Picture
            },
            rect,
        )),
        Element::Video { .. } => Err(INVALID.into()),
    }
}

pub(super) fn apply(deck: &mut Deck, change: &pb::DeckMove) -> Result<(), String> {
    let page = deck
        .slides
        .get_mut(change.page.wrapping_sub(1) as usize)
        .ok_or(INVALID)?;
    let [width, height] = page.slide.size;
    let item = page
        .slide
        .elements
        .get_mut(change.element as usize)
        .ok_or(INVALID)?;
    let text_size = match item {
        Element::Text(t) => Some(t.size),
        _ => None,
    };
    let (kind, rect) = geometry(item)?;
    let [x, y, w, h]: [f32; 4] = change.rect.as_slice().try_into().map_err(|_| INVALID)?;
    if kind == Kind::Background
        || ![x, y, w, h].iter().all(|v| v.is_finite())
        || w < 1.
        || h < 1.
        || w > width * 2.
        || h > height * 2.
        || x + w <= 0.
        || y + h <= 0.
        || x >= width
        || y >= height
        || rect[2] <= 0.
        || rect[3] <= 0.
    {
        return Err(INVALID.into());
    }
    // Text and pictures resize proportionally. Moving a box leaves the
    // font size and wrapping untouched, including after repeated repairs.
    let scale = w / rect[2];
    if !scale.is_finite()
        || text_size.is_some_and(|size| size * scale > 4096.)
        || kind != Kind::Shape && (rect[3] * scale - h).abs() > 0.5
    {
        return Err(INVALID.into());
    }
    *rect = [x, y, w, h];
    if let Element::Text(text) = item {
        text.size *= scale;
    }
    Ok(())
}

pub fn preview_page(
    dir: &Path,
    request: pb::GetDeckPage,
    current: Option<SourceDeck>,
    system_fonts: bool,
) -> Result<pb::DeckPagePreview, String> {
    let changes = request.changes.ok_or(INVALID)?;
    if !changes.path.is_empty()
        || !changes.moves.is_empty()
        || !changes.inserts.is_empty()
        || !changes.removals.is_empty()
        || changes.edit_card.is_some()
        || changes.source_revision == 0
    {
        return Err(INVALID.into());
    }
    let (source, edits, order) = repair::source(dir, &changes, current.as_ref())?;
    let index = *order
        .get(request.page.wrapping_sub(1) as usize)
        .ok_or(INVALID)?;
    let (bytes, _) = native::input(&source, &changes)?;
    let mut deck = engine::import::pptx::read(&bytes)?;
    if deck.slides.len() != order.len() {
        return Err(INVALID.into());
    }
    repair::apply(&mut deck, &edits)?;
    let mut r = import_device(system_fonts);
    let (mut missing, _) = font_check(&deck, &mut r);
    if system_fonts && !missing.is_empty() {
        font_bank::resolve(
            &dir.join("font-cache"),
            &mut deck,
            &mut missing,
            &mut r,
            None,
        );
    }
    let mut page = deck.slides.swap_remove(index);
    let media = source.with_file_name("media");
    check_pptx_clips(std::slice::from_mut(&mut page), &media);
    let movable: Vec<_> = (0..page.slide.elements.len())
        .map(|i| page.movable(i))
        .collect();
    let removable: Vec<_> = (0..page.slide.elements.len())
        .map(|i| page.removable(i))
        .collect();
    let paragraphs: Vec<_> = (0..page.slide.elements.len())
        .map(|i| page.paragraph_ids(i))
        .collect();
    let mut issues = vec![];
    for (flag, code) in [
        (page.missing_media, "media"),
        (page.skipped > 0, "missing"),
        (page.approximate, "diagram"),
        (page.simplified_motion, "motion"),
        (page.mixed_fonts, "fonts"),
    ] {
        if flag {
            issues.push(code.into());
        }
    }
    let mut slide = page.slide;
    let mut cache = crate::slides::Media::default();
    let mut result = pb::DeckPagePreview {
        alpha: slide.pptx_alpha,
        animations: page.effect_count as u32,
        transition: slide
            .transition
            .as_ref()
            .map(|t| t.name.clone())
            .unwrap_or_default(),
        videos: page.clips.iter().filter(|c| !c.audio).count() as u32,
        audio: page.clips.iter().filter(|c| c.audio).count() as u32,
        issues,
        size: slide.size.to_vec(),
        background: slide.background.unwrap_or([0., 0., 0., 1.]).to_vec(),
        ..Default::default()
    };
    let limit = "This slide has too many objects for a layout preview.";
    if slide.elements.len() > 128 {
        return Err(limit.into());
    }
    let mut pixels = 0;
    let mut bytes = 0;
    for (index, item) in slide.elements.iter_mut().enumerate() {
        let label = match item {
            Element::Text(t) => &t.text,
            Element::Image { name, path, .. } => {
                let file = path.strip_prefix("pptx:").ok_or(INVALID)?.replace('/', "_");
                if file.contains(['\\', ':']) || file == "." || file == ".." {
                    return Err(INVALID.into());
                }
                *path = media.join(file).to_string_lossy().into_owned();
                name
            }
            Element::Shape { name, .. } => name,
            _ => continue,
        }
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
        .chars()
        .take(80)
        .collect();
        let (kind, rect) = geometry(item)?;
        let kind = if movable[index] {
            kind
        } else {
            Kind::Background
        };
        let [_, _, w, h] = *rect;
        if !rect.iter().all(|v| v.is_finite()) || w < 1. || h < 1. {
            continue;
        }
        let original = rect.to_vec();
        let factor = (1280.0 / w.max(h)).min(1.);
        let (pw, ph) = (
            (w * factor).round().max(1.) as u32,
            (h * factor).round().max(1.) as u32,
        );
        pixels += pw * ph;
        if pixels > 12_000_000 {
            return Err(limit.into());
        }
        rect[0] = 0.;
        rect[1] = 0.;
        let mut element = crate::slides::element(item, factor, factor, &mut cache);
        if element.is_none() {
            cache.finish(&mut r);
            element = crate::slides::element(item, factor, factor, &mut cache);
        }
        let elements = if let Some(g) = page.gradients.get(&index) {
            vec![artwork::gradient(g, [0., 0., pw as f32, ph as f32], &mut r)]
        } else if let Element::Text(t) = item
            && let Some(lines) = page.rich.get(&index)
            && let Some(parts) = artwork::rich(&mut r, t, lines, None, factor, factor)
        {
            parts
        } else if let Some(element) = element {
            vec![element]
        } else if matches!(item, Element::Image { .. }) {
            if !result.issues.iter().any(|issue| issue == "media") {
                result.issues.push("media".into());
            }
            continue;
        } else {
            return Err(INVALID.into());
        };
        let layer = renderer::Slide {
            id: index as u64 + 1,
            elements,
        };
        let mut target = r.output(pw, ph);
        r.render(
            &mut target,
            &renderer::Scene {
                background: None,
                slide_media: &[],
                props: None,
                message: None,
                backdrop: None,
                slide: renderer::SlideState {
                    current: Some(&layer),
                    previous: None,
                    progress: 1.,
                    transition: renderer::Transition::Cut,
                },
                column: &[],
            },
        );
        let data = r.read_rgba(&target, renderer::AlphaMode::Straight);
        let mut png = vec![];
        PngEncoder::new_with_quality(&mut png, CompressionType::Fast, FilterType::Sub)
            .write_image(&data, pw, ph, image::ExtendedColorType::Rgba8)
            .map_err(|_| INVALID)?;
        bytes += png.len();
        if bytes > 10 << 20 {
            return Err(limit.into());
        }
        let rgb = |color: [f32; 4]| {
            color[..3]
                .iter()
                .fold(0u32, |v, x| (v << 8) | ((x * 255.).round() as u8 as u32))
        };
        let mut layer = pb::DeckLayer::default();
        match item {
            Element::Text(t) => {
                layer.bold = t.bold;
                layer.italic = t.italic;
                layer.rgb = rgb(t.color);
                layer.font_size = t.size;
                layer.paragraphs = paragraphs[index].clone();
            }
            Element::Shape { color, .. } => layer.rgb = rgb(*color),
            _ => {}
        }
        result.layers.push(pb::DeckLayer {
            element: index as u32,
            label,
            rect: original,
            png,
            kind: kind as i32,
            removable: removable[index],
            ..layer
        });
    }
    keep_device(r, system_fonts);
    Ok(result)
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::{import::pptx::DeckSlide, model::TextBox};

    #[test]
    fn layout_moves_are_bounded_and_keep_type_and_picture_proportions() {
        let mut slide = DeckSlide::default();
        slide.slide.size = [1920., 1080.];
        let rect = [10., 20., 200., 100.];
        slide.slide.elements = vec![
            Element::Text(TextBox {
                rect,
                size: 24.,
                ..Default::default()
            }),
            Element::Image { group: String::new(),
                name: "Photo".into(),
                path: "photo.png".into(),
                rect,
                opacity: 1.,
            },
            Element::Shape {
                name: "Box".into(),
                color: [0.; 4],
                rect,
                style: None,
            },
            Element::Image { group: String::new(),
                name: "Background".into(),
                path: "bg.png".into(),
                rect,
                opacity: 1.,
            },
        ];
        let mut deck = Deck {
            size_emu: [1, 1],
            slides: vec![slide],
            embedded: vec![],
            media: Default::default(),
        };
        let change = |element, rect| pb::DeckMove {
            page: 1,
            element,
            rect,
        };
        let original = deck.slides[0].slide.elements.clone();
        for invalid in [
            change(0, vec![f32::NAN, 50., 200., 100.]),
            change(0, vec![1920., 50., 200., 100.]),
            change(0, vec![1., 2., 0., 0.]),
            change(1, vec![10., 50., 200., 200.]),
            change(3, rect.to_vec()),
            change(4, rect.to_vec()),
            change(0, vec![1., 2.]),
        ] {
            assert!(apply(&mut deck, &invalid).is_err());
        }
        assert_eq!(original, deck.slides[0].slide.elements);
        apply(&mut deck, &change(0, vec![100., 90., 400., 200.])).unwrap();
        apply(&mut deck, &change(0, vec![103., 95., 400., 200.])).unwrap();
        apply(&mut deck, &change(1, vec![100., 90., 100., 50.])).unwrap();
        apply(&mut deck, &change(2, vec![100., 90., 17., 90.])).unwrap();
        let Element::Text(text) = &deck.slides[0].slide.elements[0] else {
            panic!()
        };
        assert_eq!(text.size, 48.);
        assert_eq!(text.rect, [103., 95., 400., 200.]);
    }
}
