//! One slide in the PPTX, one or more directly selectable Live cues.
//! A click has its own settled image. Any step is seekable without replaying
//! earlier clicks, including backwards and after a lost connection.
use super::*;
use engine::{import::pptx::DeckSlide, model::Transition};

pub(crate) fn pptx_page(slide: &Slide) -> Option<u32> {
    if !matches!(slide.elements.first(), Some(Element::Image { name, .. }) if name == "PowerPoint")
        || !slide.id.starts_with("deck-") && !slide.id.starts_with("plan-deck-")
    {
        return None;
    }
    slide.label.split('.').next()?.parse().ok()
}

pub(crate) fn page_number(slide: &Slide) -> Option<u32> {
    canva::page_number(slide).or_else(|| pptx_page(slide))
}

pub(super) fn step(slide: &Slide) -> usize {
    pptx_page(slide)
        .and_then(|_| slide.label.split_once('.')?.1.parse().ok())
        .unwrap_or_default()
}

/// A build transition is meaningful only from its direct predecessor.
/// A seek, replay or rewind lands on the exact saved state immediately.
pub(crate) fn can_animate(slide: &Slide, previous: Option<&Slide>) -> bool {
    let Some(page) = pptx_page(slide) else {
        return true;
    };
    let next_step = step(slide);
    let Some((old, old_page)) = previous.and_then(|s| Some((s, pptx_page(s)?))) else {
        return next_step == 0;
    };
    if old_page != page {
        return next_step == 0 && old_page.checked_add(1) == Some(page);
    }
    step(old).checked_add(1) == Some(next_step)
}

pub(super) fn path(base: &Path, n: usize, count: usize) -> PathBuf {
    if n == count {
        return base.to_owned();
    }
    base.with_extension(format!("step{n}.png"))
}

/// Intermediate images are siblings of the click's final PNG, never
/// additional slides in the rundown or the remote.
pub(crate) fn phase_path(base: &Path, n: usize) -> PathBuf {
    let mut stem = base.file_stem().unwrap_or_default().to_owned();
    stem.push(format!(".phase{n}.png"));
    base.with_file_name(stem)
}

pub(super) struct Snapshot {
    step: usize,
    phase: usize,
    pub(super) last: bool,
}

impl Snapshot {
    pub fn timing<'a>(&self, page: &'a mut DeckSlide) -> Option<&'a mut PptxPhase> {
        if self.step == 0 {
            page.opening.timing_mut(self.phase.checked_sub(1)?)
        } else {
            page.builds[self.step - 1].timing_mut(self.phase)
        }
    }

    pub fn file(&self, base: &Path, count: usize) -> PathBuf {
        let settled = path(base, self.step, count);
        if self.last {
            settled
        } else {
            phase_path(&settled, self.phase)
        }
    }
}

pub(super) fn frames(page: &DeckSlide) -> Vec<Snapshot> {
    std::iter::once(&page.opening)
        .chain(&page.builds)
        .enumerate()
        .flat_map(|(step, build)| {
            let count = build.len() + usize::from(step == 0);
            (0..count).map(move |phase| Snapshot {
                step,
                phase,
                last: phase + 1 == count,
            })
        })
        .collect()
}

/// Comparing two existing readbacks also covers line wrapping, edited text
/// and bullets. Skip equal rows before finding the left and right edges.
pub(super) fn changed_area(before: &[u8], after: &[u8], width: u32) -> Option<[f32; 4]> {
    let stride = width as usize * 4;
    let height = after.len() / stride;
    let (mut left, mut top, mut right, mut bottom) = (width as usize, height, 0, 0);
    for (row, (a, b)) in before
        .chunks_exact(stride)
        .zip(after.chunks_exact(stride))
        .enumerate()
    {
        if a == b {
            continue;
        }
        top = top.min(row);
        bottom = row + 1;
        let mut pixels = a.chunks_exact(4).zip(b.chunks_exact(4));
        let first = pixels.clone().position(|(x, y)| x != y)?;
        let last = 1 + pixels.rposition(|(x, y)| x != y)?;
        left = left.min(first);
        right = right.max(last);
    }
    if right <= left {
        return None;
    }
    Some([
        left as f32 / width as f32,
        top as f32 / height as f32,
        (right - left) as f32 / width as f32,
        (bottom - top) as f32 / height as f32,
    ])
}

pub(super) fn directional(p: &PptxPhase) -> bool {
    !matches!(p.transition.name.as_str(), "cut" | "dissolve")
}

pub(crate) fn phase_slide(slide: &Slide, phase: usize) -> Slide {
    let mut view = Slide {
        id: format!("{}-phase{phase}", slide.id),
        label: slide.label.clone(),
        size: slide.size,
        enabled: slide.enabled,
        elements: slide.elements.clone(),
        pptx_alpha: slide.pptx_alpha,
        ..Default::default()
    };
    if let Some(Element::Image { path, .. }) = view.elements.first_mut() {
        *path = phase_path(Path::new(path), phase)
            .to_string_lossy()
            .into_owned();
    }
    view
}

pub(super) fn expand(mut base: Slide, page: usize, steps: Vec<Vec<PptxPhase>>) -> Vec<Slide> {
    let count = steps.len();
    let mut result = Vec::with_capacity(count + 1);
    let Element::Image { path: settled, .. } = &base.elements[0] else {
        unreachable!()
    };
    let mut opening = std::mem::take(&mut base.pptx_phases);
    if !opening.is_empty() {
        opening.insert(
            0,
            PptxPhase {
                delay_ms: 0,
                bounds: None,
                transition: base.transition.clone().unwrap_or_else(|| Transition {
                    name: "cut".into(),
                    duration: 0.,
                    direction: None,
                }),
            },
        );
    }
    for (n, phases) in std::iter::once(opening).chain(steps).enumerate() {
        let mut slide = base.clone();
        if n != 0 {
            slide.transition = phases.first().map(|p| p.transition.clone());
        }
        if phases.len() > 1
            || phases
                .first()
                .is_some_and(|p| p.delay_ms > 0 || directional(p))
        {
            slide.pptx_phases = phases;
        }
        slide.label = if n == 0 {
            page.to_string()
        } else {
            format!("{page}.{n}")
        };
        if n > 0 {
            slide.id.push_str(&format!("-b{n}"));
            // Search and edit the physical page once.
            slide.source_text = None;
        }
        if let Element::Image {
            name, path: file, ..
        } = &mut slide.elements[0]
        {
            *name = "PowerPoint".into();
            *file = path(Path::new(settled), n, count)
                .to_string_lossy()
                .into_owned();
        }
        result.push(slide);
    }
    result
}

/// The speaker portal uses the same settled state as a booth jump to this click.
pub fn rehearsal_step(
    page: &DeckSlide,
    step: usize,
    id: u64,
    r: &mut renderer::Renderer,
    cache: &mut crate::slides::Media,
) -> Result<renderer::Slide, String> {
    let snapshot = frames(page)
        .into_iter()
        .find(|s| s.step == step && s.last)
        .ok_or("Missing presentation step")?;
    frame(page, &snapshot, id, r, cache, 1080)
}

/// Resolve the source element index before filtering hidden objects. Keep
/// the final paragraph height even when only the first bullet is showing.
pub(super) fn frame(
    page: &DeckSlide,
    snapshot: &Snapshot,
    id: u64,
    r: &mut renderer::Renderer,
    cache: &mut crate::slides::Media,
    height: u32,
) -> Result<renderer::Slide, String> {
    layers(page, snapshot, id, r, cache, height, None, None)
}

#[allow(clippy::too_many_arguments)]
fn layers(
    page: &DeckSlide,
    snapshot: &Snapshot,
    id: u64,
    r: &mut renderer::Renderer,
    cache: &mut crate::slides::Media,
    height: u32,
    first: Option<usize>,
    filter: Option<(&[usize], bool)>,
) -> Result<renderer::Slide, String> {
    let source = &page.slide;
    let sx = WIDTH as f32 / source.size[0];
    let sy = height as f32 / source.size[1];
    let mut elements = Vec::new();
    if first.is_none()
        && let Some(gradient) = &page.background_gradient
    {
        elements.push(artwork::gradient(
            gradient,
            [0., 0., WIDTH as f32, height as f32],
            r,
        ));
    } else if first.is_none()
        && let Some(bg) = source.background
    {
        elements.push(renderer::Element::Rect {
            rect: [0., 0., WIDTH as f32, height as f32],
            color: crate::slides::linear(bg),
        });
    }
    for (index, original) in source.elements.iter().enumerate().skip(first.unwrap_or(0)) {
        if let Some((indices, include)) = filter
            && indices.contains(&index) != include
        {
            continue;
        }
        let mut placed;
        let original = if !filter.is_some_and(|(_, inclusion)| inclusion)
            && let Some(([x, y, w, h], to)) = page.position(index, snapshot.step)
        {
            placed = original.clone();
            let rc = match &mut placed {
                Element::Text(t) => &mut t.rect,
                Element::Shape { rect, .. }
                | Element::Image { rect, .. }
                | Element::Video { rect, .. } => rect,
            };
            let [a, b, c, d] = to;
            *rc = [
                a * source.size[0] + (rc[0] - x * source.size[0]) * c / w,
                b * source.size[1] + (rc[1] - y * source.size[1]) * d / h,
                rc[2] * c / w,
                rc[3] * d / h,
            ];
            if let Element::Text(t) = &mut placed {
                t.size *= (c / w).min(d / h);
            }
            &placed
        } else {
            original
        };
        let lines = if matches!(original, Element::Text(_)) {
            page.paragraph_lines(index)
        } else {
            None
        };
        let visible = lines.map(|lines| {
            lines
                .iter()
                .map(|raw| page.visible_at(index, Some(*raw), snapshot.step, snapshot.phase))
                .collect::<Vec<_>>()
        });
        if visible.as_ref().map_or_else(
            || !page.visible_at(index, None, snapshot.step, snapshot.phase),
            |v| !v.iter().any(|b| *b),
        ) {
            continue;
        }
        if let Some(g) = page.gradients.get(&index)
            && let Element::Shape {
                rect: [x, y, w, h], ..
            } = original
        {
            elements.push(artwork::gradient(g, [x * sx, y * sy, w * sx, h * sy], r));
            continue;
        }
        if let Some(runs) = page.rich.get(&index)
            && let Element::Text(t) = original
            && let Some(lines) = artwork::rich(r, t, runs, visible.as_deref(), sx, sy)
        {
            elements.extend(lines);
            continue;
        }
        let mut item = crate::slides::element(original, sx, sy, cache);
        if item.is_none() {
            cache.finish(r);
            item = crate::slides::element(original, sx, sy, cache);
        }
        let Some(mut item) = item else {
            continue;
        };
        if let Some(v) = visible
            && !r.deck_paragraphs(&mut item, &v)
        {
            return Err("PowerPoint: the paragraph build does not match the slide.".into());
        }
        elements.push(item);
    }
    Ok(renderer::Slide { id, elements })
}

/// Each motion needs two extra textures only. Reuse them for the whole
/// transition and keep the same static slide for jumps, rewind and Stage.
#[allow(clippy::too_many_arguments)]
pub(super) fn save_track(
    page: &DeckSlide,
    frame: &Snapshot,
    file: &Path,
    id: u64,
    r: &mut renderer::Renderer,
    cache: &mut crate::slides::Media,
    target: &mut renderer::Output,
    height: u32,
) -> Result<(), String> {
    let Some(track) = page.tracks.iter().find(|t| t.step == frame.step) else {
        return Ok(());
    };
    for (n, (sprite, key, extension)) in [
        (false, false, "body.png"),
        (false, true, "key.body.png"),
        (true, false, "object.png"),
    ]
    .into_iter()
    .enumerate()
    {
        if key && !page.slide.pptx_alpha {
            continue;
        }
        let start = if key {
            Some(page.foreground)
        } else if sprite {
            Some(0)
        } else {
            None
        };
        let slide = layers(
            page,
            frame,
            id | ((n as u64 + 16) << 48),
            r,
            cache,
            height,
            start,
            Some((&track.layers, sprite)),
        )?;
        r.render(
            target,
            &renderer::Scene {
                slide_media: &[],
                background: (!key && !sprite).then_some(renderer::Fill::Color([0., 0., 0., 1.])),
                props: None,
                message: None,
                backdrop: None,
                slide: renderer::SlideState {
                    current: Some(&slide),
                    previous: None,
                    progress: 1.,
                    transition: renderer::Transition::Cut,
                },
                column: &[],
            },
        );
        let px = r.read_rgba(target, renderer::AlphaMode::Straight);
        let out = file.with_extension(extension);
        if sprite {
            let [x, y, w, h] = page
                .object_rect(track.layers[0])
                .ok_or("Missing motion target")?;
            let l = (x * WIDTH as f32).round() as u32;
            let t = (y * height as f32).round() as u32;
            let width = ((w * WIDTH as f32).round() as u32)
                .max(1)
                .min(WIDTH.saturating_sub(l));
            let rows = ((h * height as f32).round() as u32)
                .max(1)
                .min(height.saturating_sub(t));
            if width == 0 || rows == 0 {
                return Err("Invalid motion bounds".into());
            }
            let mut data = Vec::with_capacity((width * rows * 4) as usize);
            for row in t..t + rows {
                let at = ((row * WIDTH + l) * 4) as usize;
                data.extend_from_slice(&px[at..at + (width * 4) as usize]);
            }
            save_png(&out, &data, width, rows)?;
        } else {
            save_png(&out, &px, WIDTH, height)?;
        }
    }
    Ok(())
}

/// Separate artwork for the alpha output and for the moving video underneath.
/// Thumbnails and stage always keep the complete, settled page.
pub(crate) fn artwork(file: &Path, alpha: bool, video: bool) -> PathBuf {
    file.with_extension(match (alpha, video) {
        (true, true) => "key.video.png",
        (true, false) => "key.png",
        (false, true) => "video.png",
        _ => "png",
    })
}

#[allow(clippy::too_many_arguments)]
pub(super) fn save_outputs(
    page: &DeckSlide,
    frame: &Snapshot,
    file: &Path,
    full: &[u8],
    id: u64,
    r: &mut renderer::Renderer,
    cache: &mut crate::slides::Media,
    target: &mut renderer::Output,
    height: u32,
) -> Result<(), String> {
    let clips: Vec<_> = page
        .clips
        .iter()
        .filter(|c| !c.failed && !c.audio && c.start == Some(frame.step))
        .collect();
    if clips.is_empty() && !page.slide.pptx_alpha {
        return Ok(());
    }
    let mut layer = |first: usize, seq: u64| -> Result<Vec<u8>, String> {
        let slide = layers(
            page,
            frame,
            id | (seq << 48),
            r,
            cache,
            height,
            Some(first),
            None,
        )?;
        r.render(
            target,
            &renderer::Scene {
                slide_media: &[],
                background: None,
                props: None,
                message: None,
                backdrop: None,
                slide: renderer::SlideState {
                    current: Some(&slide),
                    previous: None,
                    progress: 1.,
                    transition: renderer::Transition::Cut,
                },
                column: &[],
            },
        );
        Ok(r.read_rgba(target, renderer::AlphaMode::Straight))
    };
    let mut alpha = if page.slide.pptx_alpha {
        let key = layer(page.foreground, 1)?;
        save_png(&artwork(file, true, false), &key, WIDTH, height)?;
        Some(key)
    } else {
        None
    };
    if clips.is_empty() {
        return Ok(());
    }
    let mut live = full.to_vec();
    for (index, c) in clips.iter().enumerate() {
        let [x, y, w, h] = c.rect;
        let clamp = |v: f32, max: u32| v.round().clamp(0., max as f32) as usize;
        let x0 = clamp(x, WIDTH);
        let x1 = clamp(x + w, WIDTH);
        let top = layer(c.overlay_start, index as u64 + 2)?;
        for row in clamp(y, height)..clamp(y + h, height) {
            let start = 4 * (row * WIDTH as usize + x0);
            let end = start + 4 * x1.saturating_sub(x0);
            live[start..end].copy_from_slice(&top[start..end]);
            if let Some(key) = alpha.as_mut() {
                key[start..end].copy_from_slice(&top[start..end]);
            }
        }
    }
    save_png(&artwork(file, false, true), &live, WIDTH, height)?;
    if let Some(key) = alpha {
        save_png(&artwork(file, true, true), &key, WIDTH, height)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wipe_region_tracks_only_the_changed_pixels_and_step_images_are_distinct() {
        let a = vec![0; 8 * 4 * 4];
        let mut b = a.clone();
        assert_eq!(changed_area(&a, &b, 8), None);
        b[(8 + 1) * 4] = 255;
        b[(16 + 4) * 4] = 255;
        assert_eq!(changed_area(&a, &b, 8), Some([0.125, 0.25, 0.5, 0.5]));
        let page = Path::new("002.png");
        assert_eq!(
            phase_path(&path(page, 1, 2), 0),
            Path::new("002.step1.phase0.png")
        );
        assert_eq!(
            phase_path(&path(page, 2, 2), 0),
            Path::new("002.phase0.png")
        );
    }

    #[test]
    fn only_advance_animates_a_powerpoint_build() {
        let base = Slide {
            id: "deck-test-s2".into(),
            elements: vec![Element::Image { group: String::new(),
                name: "Slide".into(),
                path: "002.png".into(),
                rect: [0.; 4],
                opacity: 1.,
            }],
            ..Default::default()
        };
        let fade = Transition {
            name: "dissolve".into(),
            duration: 0.4,
            direction: None,
        };
        let click = vec![PptxPhase {
            delay_ms: 0,
            transition: fade,
            bounds: None,
        }];
        let cues = expand(base, 2, vec![click.clone(), click]);
        let other = |label: &str| Slide {
            label: label.into(),
            ..cues[0].clone()
        };
        assert!(can_animate(&cues[0], Some(&other("1.2"))));
        assert!(!can_animate(&cues[0], Some(&other("3"))));
        assert!(!can_animate(&other("4"), Some(&cues[0])));
        assert!(can_animate(&cues[0], None));
        assert!(can_animate(&cues[1], Some(&cues[0])));
        assert!(can_animate(&cues[2], Some(&cues[1])));
        assert!(!can_animate(&cues[2], Some(&cues[0])));
        assert!(!can_animate(&cues[1], Some(&cues[2])));
        assert!(!can_animate(&cues[2], None));
        assert!(!can_animate(&cues[0], Some(&cues[2])));
        assert!(!can_animate(&cues[0], Some(&cues[0])));
    }
}
