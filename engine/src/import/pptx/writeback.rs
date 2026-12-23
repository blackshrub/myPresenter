//! Patch only the OOXML nodes behind editable objects. Preserve unrelated
//! parts (including themes, notes, timings, transitions and media) verbatim.
use super::*;
use std::io::{Cursor, Write};
use std::ops::Range;
use zip::{ZipArchive, ZipWriter, write::SimpleFileOptions};

pub(super) struct Anchor {
    pub start: usize,
    pub rect: [f32; 4],
    pub mapped: [f32; 4],
    pub id: Option<u32>,
    pub removable: bool,
}

pub(super) struct Insert {
    text: String,
    rect: [f32; 4],
    size: f32,
    light: bool,
    rectangle: Option<u32>,
}

impl Insert {
    fn xml(&self, id: u32, unit: f64) -> Result<String, String> {
        let [x, y, w, h] = self.rect.map(|n| (n as f64 * unit).round() as i64);
        let sz = (self.size as f64 * unit / 127.).round() as u32;
        if !(100..=400000).contains(&sz) || w <= 0 || h <= 0 {
            return Err(UNSUPPORTED.into());
        }
        let color = if self.light { "FFFFFF" } else { "161C26" };
        if let Some(rgb) = self.rectangle {
            return Ok(format!(
                r#"<p:sp xmlns:p="{P}" xmlns:a="{A}"><p:nvSpPr><p:cNvPr id="{id}" name="Rectangle {id}"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="{x}" y="{y}"/><a:ext cx="{w}" cy="{h}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="{rgb:06X}"/></a:solidFill></p:spPr></p:sp>"#
            ));
        }
        let text = escape(&self.text);
        Ok(format!(
            r#"<p:sp xmlns:p="{P}" xmlns:a="{A}"><p:nvSpPr><p:cNvPr id="{id}" name="Text Box {id}"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="{x}" y="{y}"/><a:ext cx="{w}" cy="{h}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr><p:txBody><a:bodyPr lIns="0" rIns="0" tIns="0" bIns="0" anchor="ctr"/><a:lstStyle/><a:p><a:pPr algn="ctr"><a:buNone/></a:pPr><a:r><a:rPr lang="id-ID" sz="{sz}"><a:solidFill><a:srgbClr val="{color}"/></a:solidFill><a:latin typeface="Noto Sans"/></a:rPr><a:t>{text}</a:t></a:r></a:p></p:txBody></p:sp>"#
        ))
    }
}

// Feed the runs of one paragraph in order. Retain the styles and hyperlinks
// outside the changed span, both in the preview and in the PowerPoint file.
fn run_changes(from: &str, to: &str) -> impl FnMut(&str) -> Option<String> {
    let old_len = from.chars().count();
    let new_len = to.chars().count();
    let prefix = from
        .chars()
        .zip(to.chars())
        .take_while(|(a, b)| a == b)
        .count();
    let suffix = from
        .chars()
        .rev()
        .zip(to.chars().rev())
        .take_while(|(a, b)| a == b)
        .count()
        .min(old_len.min(new_len) - prefix);
    let end = old_len - suffix;
    let mut replacement = to
        .chars()
        .skip(prefix)
        .take(new_len - prefix - suffix)
        .collect::<String>();
    let mut offset = 0;
    move |text| {
        let at = offset;
        offset += text.chars().count();
        if at > end || offset < prefix {
            return None;
        }
        let mut value: String = text.chars().take(prefix.saturating_sub(at)).collect();
        if offset > prefix || prefix == old_len {
            value.push_str(&replacement);
            replacement.clear();
        }
        value.extend(text.chars().skip(end.saturating_sub(at)));
        (value != text).then_some(value)
    }
}

impl DeckSlide {
    pub(super) fn protect_references(&mut self, doc: &Document) {
        let referenced: BTreeSet<u32> = doc
            .descendants()
            .filter_map(|n| {
                let key = if matches!(n.tag_name().name(), "stCxn" | "endCxn") {
                    "id"
                } else {
                    "spid"
                };
                n.attribute(key)?.parse().ok()
            })
            .collect();
        for anchor in self.anchors.values_mut() {
            if anchor.id.is_some_and(|id| referenced.contains(&id)) {
                anchor.removable = false;
            }
        }
    }

    pub fn removable(&self, i: usize) -> bool {
        self.anchors.get(&i).is_some_and(|a| a.removable)
            && !matches!(self.slide.elements.get(i), Some(Element::Image { name, .. }) if name == "Background")
    }

    pub fn remove_object(&mut self, i: usize) -> Result<(), String> {
        if !self.removable(i) || !self.removed.insert(i) {
            return Err(UNSUPPORTED.into());
        }
        Ok(())
    }

    pub fn add_text(
        &mut self,
        text: &str,
        rect: [f32; 4],
        size: f32,
        light: bool,
    ) -> Result<(), String> {
        let [x, y, w, h] = rect;
        let [width, height] = self.slide.size;
        if text.trim().is_empty()
            || text.len() > 4096
            || text.chars().any(char::is_control)
            || !rect.iter().all(|v| v.is_finite())
            || !(4.0..=1024.0).contains(&size)
            || w < 1.
            || h < 1.
            || w > 2. * width
            || h > 2. * height
            || x + w <= 0.
            || y + h <= 0.
            || x >= width
            || y >= height
            || self.slide.elements.len() - self.removed.len() + self.additions.len() >= 128
        {
            return Err(UNSUPPORTED.into());
        }
        self.additions.push(Insert {
            text: text.into(),
            rect,
            size,
            light,
            rectangle: None,
        });
        Ok(())
    }

    pub fn add_rectangle(&mut self, rect: [f32; 4], rgb: u32) -> Result<(), String> {
        if rgb > 0xffffff {
            return Err(UNSUPPORTED.into());
        }
        self.add_text("Rectangle", rect, 24., false)?;
        self.additions.last_mut().unwrap().rectangle = Some(rgb);
        Ok(())
    }

    /// Mirror edits to a box in its formatted runs before drawing the draft.
    /// Only changed properties override the styles of individual runs.
    pub fn sync_text_runs(&mut self) {
        self.rich.retain(|&index, lines| {
            let Some(Element::Text(edited)) = self.slide.elements.get(index) else {
                return false;
            };
            let Some(first) = lines.iter().flatten().next().cloned() else {
                return false;
            };
            let mut paragraphs = edited.text.split('\n');
            for line in lines {
                let Some(to) = paragraphs.next() else {
                    return false;
                };
                let from = line.iter().map(|run| run.text.as_str()).collect::<String>();
                if from != to {
                    let mut change = run_changes(&from, to);
                    for run in line.iter_mut() {
                        if let Some(value) = change(&run.text) {
                            run.text = value;
                        }
                    }
                    line.retain(|run| !run.text.is_empty());
                }
                for run in line {
                    if edited.font != first.font && run.font == first.font {
                        run.font.clone_from(&edited.font);
                    }
                    if edited.size != first.size && first.size > 0. {
                        run.size *= edited.size / first.size;
                    }
                    if edited.bold != first.bold {
                        run.bold = edited.bold;
                    }
                    if edited.italic != first.italic {
                        run.italic = edited.italic;
                    }
                    if edited.color != first.color {
                        run.color = edited.color;
                    }
                }
            }
            paragraphs.next().is_none()
        });
    }

    pub fn movable(&self, i: usize) -> bool {
        self.anchors.contains_key(&i)
    }
}

type Patch = (Range<usize>, String);
const UNSUPPORTED: &str = "PPTX_UNSUPPORTED";

fn escape(s: &str) -> String {
    s.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
}

fn apply(xml: &str, mut patches: Vec<Patch>) -> Result<String, String> {
    patches.sort_by_key(|(range, _)| (range.start, range.end));
    let mut output = String::with_capacity(xml.len());
    let mut cursor = 0;
    for (range, value) in patches {
        output.push_str(xml.get(cursor..range.start).ok_or(UNSUPPORTED)?);
        output.push_str(&value);
        cursor = range.end;
    }
    output.push_str(xml.get(cursor..).ok_or(UNSUPPORTED)?);
    Ok(output)
}

fn rect(item: &Element) -> [f32; 4] {
    match item {
        Element::Text(t) => t.rect,
        Element::Shape { rect, .. } | Element::Image { rect, .. } | Element::Video { rect, .. } => {
            *rect
        }
    }
}

// Expand empty properties when PowerPoint inherits the value from a layout.
fn insert_child(
    xml: &str,
    node: Node,
    body: String,
    before: Option<usize>,
) -> Result<Patch, String> {
    let r = node.range();
    if xml[r.clone()].ends_with("/>") {
        let name = xml[r.start + 1..r.end - 2]
            .split_whitespace()
            .next()
            .ok_or(UNSUPPORTED)?;
        Ok((r.end - 2..r.end, format!(">{body}</{name}>")))
    } else {
        let at = before.unwrap_or_else(|| r.start + xml[r.clone()].find('>').unwrap_or(0) + 1);
        Ok((at..at, body))
    }
}

fn position(
    xml: &str,
    shape: Node,
    coords: [i64; 4],
    edits: &mut Vec<Patch>,
) -> Result<(), String> {
    let props = child(shape, P, "spPr").ok_or(UNSUPPORTED)?;
    let [x, y, w, h] = coords;
    if w <= 0 || h <= 0 {
        return Err(UNSUPPORTED.into());
    }
    if let Some(transform) = child(props, A, "xfrm") {
        for (tag, name, n) in [
            ("off", "x", x),
            ("off", "y", y),
            ("ext", "cx", w),
            ("ext", "cy", h),
        ] {
            let a = child(transform, A, tag)
                .and_then(|n| n.attribute_node(name))
                .ok_or(UNSUPPORTED)?;
            edits.push((a.range_value(), n.to_string()));
        }
    } else {
        edits.push(insert_child(xml, props, format!(
            r#"<a:xfrm xmlns:a="{A}"><a:off x="{x}" y="{y}"/><a:ext cx="{w}" cy="{h}"/></a:xfrm>"#
        ), None)?);
    }
    Ok(())
}

fn solid(c: [f32; 4]) -> String {
    let [r, g, b, _] = c.map(|v| (v * 255.).round() as u8);
    format!(r#"<a:solidFill xmlns:a="{A}"><a:srgbClr val="{r:02X}{g:02X}{b:02X}"/></a:solidFill>"#)
}

fn replace_fill(
    xml: &str,
    parent: Node,
    c: [f32; 4],
    changes: &mut Vec<Patch>,
) -> Result<(), String> {
    let body = solid(c);
    if let Some(fill) = parent.children().find(|n| {
        matches!(
            n.tag_name().name(),
            "noFill" | "solidFill" | "gradFill" | "pattFill" | "blipFill" | "grpFill"
        )
    }) {
        changes.push((fill.range(), body));
    } else {
        let end = parent
            .children()
            .filter(|n| matches!(n.tag_name().name(), "xfrm" | "prstGeom" | "custGeom" | "ln"))
            .filter(|n| parent.tag_name().name() != "spPr" || n.tag_name().name() != "ln")
            .last()
            .map(|n| n.range().end);
        changes.push(insert_child(xml, parent, body, end)?);
    }
    Ok(())
}

fn page_settings(
    xml: &str,
    doc: &Document,
    old: &DeckSlide,
    new: &DeckSlide,
    changes: &mut Vec<Patch>,
) -> Result<(), String> {
    let root = doc.root_element();
    if !new.transition_edit.is_empty() {
        let fx = match new.transition_edit.as_str() {
            "cut" => "<p:cut/>",
            "fade" => "<p:fade/>",
            "wipe" => r#"<p:wipe dir="r"/>"#,
            "push" => r#"<p:push dir="l"/>"#,
            "split" => r#"<p:split orient="vert" dir="out"/>"#,
            _ => return Err(UNSUPPORTED.into()),
        };
        let mut found = false;
        for trans in doc
            .descendants()
            .filter(|n| n.has_tag_name((P, "transition")))
        {
            found = true;
            let body = fx.replacen("/>", &format!(r#" xmlns:p="{P}"/>"#), 1);
            if let Some(prev) = trans
                .children()
                .find(|n| n.is_element() && !matches!(n.tag_name().name(), "sndAc" | "extLst"))
            {
                changes.push((prev.range(), body));
            } else {
                changes.push(insert_child(xml, trans, body, None)?);
            }
        }
        if !found {
            let after = child(root, P, "clrMapOvr")
                .or_else(|| child(root, P, "cSld"))
                .ok_or(UNSUPPORTED)?
                .range()
                .end;
            changes.push((
                after..after,
                format!(r#"<p:transition xmlns:p="{P}" spd="fast">{fx}</p:transition>"#),
            ));
        }
    }
    if !new.effect_edit.is_empty() {
        let (filter, preset, sub) = match new.effect_edit.as_str() {
            "fade" => ("fade", "10", "0"),
            "wipe" => ("wipe(right)", "22", "8"),
            "circle" => ("circle(out)", "6", "32"),
            "blinds" => ("blinds(horizontal)", "3", "10"),
            _ => return Err(UNSUPPORTED.into()),
        };
        for n in doc.descendants().filter(|n| {
            n.has_tag_name((P, "cTn"))
                && matches!(n.attribute("presetClass"), Some("entr" | "exit"))
        }) {
            let mut changed = false;
            for attr in n
                .descendants()
                .filter(|e| e.has_tag_name((P, "animEffect")))
                .filter_map(|e| e.attribute_node("filter"))
            {
                changes.push((attr.range_value(), filter.into()));
                changed = true;
            }
            if changed {
                for (name, value) in [("presetID", preset), ("presetSubtype", sub)] {
                    if let Some(a) = n.attribute_node(name) {
                        changes.push((a.range_value(), value.into()));
                    }
                }
            }
        }
    }
    if old.slide.pptx_alpha != new.slide.pptx_alpha {
        let flag = u8::from(new.slide.pptx_alpha);
        if let Some(a) = doc
            .descendants()
            .find(|n| n.has_tag_name((objects::MP, "output")))
            .and_then(|n| n.attribute_node("transparent"))
        {
            changes.push((a.range_value(), flag.to_string()));
        } else {
            let entry = format!(
                r#"<p:ext xmlns:p="{P}" uri="{{7ACC69CB-BE23-4C13-9F94-B8D15DC46103}}"><mp:output xmlns:mp="{}" transparent="{flag}"/></p:ext>"#,
                objects::MP
            );
            if let Some(ext) = child(root, P, "extLst") {
                changes.push(insert_child(xml, ext, entry, None)?);
            } else {
                let end = xml[root.range()].rfind("</").ok_or(UNSUPPORTED)? + root.range().start;
                changes.push((
                    end..end,
                    format!(r#"<p:extLst xmlns:p="{P}">{entry}</p:extLst>"#),
                ));
            }
        }
    }
    Ok(())
}

fn run_style(
    xml: &str,
    r: Node,
    face: Option<&str>,
    size: Option<f32>,
    style: (&TextBox, &TextBox),
    edits: &mut Vec<Patch>,
) -> Result<(), String> {
    let mut attrs = String::new();
    let props = child(r, A, "rPr");
    if let Some(size) = size {
        let sz = size.round() as u32;
        if !(100..=400000).contains(&sz) {
            return Err(UNSUPPORTED.into());
        }
        if let Some(attr) = props.and_then(|p| p.attribute_node("sz")) {
            edits.push((attr.range_value(), sz.to_string()));
        } else {
            attrs = format!(r#" sz="{sz}""#);
        }
    }
    let (original, edited) = style;
    for (attr, from, to) in [
        ("b", original.bold, edited.bold),
        ("i", original.italic, edited.italic),
    ] {
        if from == to {
            continue;
        }
        if let Some(a) = props.and_then(|p| p.attribute_node(attr)) {
            edits.push((a.range_value(), u8::from(to).to_string()));
        } else {
            attrs.push_str(&format!(r#" {attr}="{}""#, u8::from(to)));
        }
    }
    let mut latin = String::new();
    if let Some(font) = face {
        if let Some(attr) = props
            .and_then(|p| child(p, A, "latin"))
            .and_then(|p| p.attribute_node("typeface"))
        {
            edits.push((attr.range_value(), escape(font)));
        } else {
            latin = format!(r#"<a:latin xmlns:a="{A}" typeface="{}"/>"#, escape(font));
        }
    }
    if original.color != edited.color {
        if let Some(p) = props {
            if xml[p.range()].ends_with("/>") {
                latin.insert_str(0, &solid(edited.color));
            } else {
                replace_fill(xml, p, edited.color, edits)?;
            }
        } else {
            latin.insert_str(0, &solid(edited.color));
        }
    }
    if let Some(props) = props {
        let range = props.range();
        if !attrs.is_empty() {
            let end = range.start + xml[range.clone()].find('>').ok_or(UNSUPPORTED)?;
            let at = if xml.as_bytes()[end - 1] == b'/' {
                end - 1
            } else {
                end
            };
            edits.push((at..at, attrs));
        }
        if !latin.is_empty() {
            let before = props
                .children()
                .find(|n| {
                    n.is_element()
                        && matches!(
                            n.tag_name().name(),
                            "ea" | "cs"
                                | "sym"
                                | "hlinkClick"
                                | "hlinkMouseOver"
                                | "rtl"
                                | "extLst"
                        )
                })
                .map(|n| n.range().start)
                .or_else(|| xml[range.clone()].rfind("</").map(|at| range.start + at));
            edits.push(insert_child(xml, props, latin, before)?);
        }
    } else {
        edits.push(insert_child(
            xml,
            r,
            format!(r#"<a:rPr xmlns:a="{A}"{attrs}>{latin}</a:rPr>"#),
            None,
        )?);
    }
    Ok(())
}

fn slide_xml(xml: &str, old: &DeckSlide, new: &DeckSlide, unit: f64) -> Result<String, String> {
    let doc = Document::parse(xml).map_err(|e| e.to_string())?;
    let mut changes = Vec::new();
    page_settings(xml, &doc, old, new, &mut changes)?;
    let mut placed = HashMap::new();
    let shapes: HashMap<_, _> = doc
        .descendants()
        .filter(|n| n.has_tag_name((P, "sp")) || n.has_tag_name((P, "pic")))
        .map(|n| (n.range().start, n))
        .collect();
    let mut deleted_ids = BTreeSet::new();
    for i in &new.removed {
        let anchor = old
            .anchors
            .get(i)
            .filter(|a| a.removable)
            .ok_or(UNSUPPORTED)?;
        let shape = shapes.get(&anchor.start).ok_or(UNSUPPORTED)?;
        deleted_ids.insert(anchor.id.ok_or(UNSUPPORTED)?);
        changes.push((shape.range(), String::new()));
    }
    if !new.additions.is_empty() {
        let mut id = doc
            .descendants()
            .filter(|n| n.has_tag_name((P, "cNvPr")))
            .filter_map(|n| n.attribute("id")?.parse::<u32>().ok())
            .max()
            .unwrap_or(1);
        let tree = child(doc.root_element(), P, "cSld")
            .and_then(|n| child(n, P, "spTree"))
            .ok_or(UNSUPPORTED)?;
        let end = child(tree, P, "extLst")
            .map(|n| n.range().start)
            .or_else(|| {
                xml[tree.range()]
                    .rfind("</")
                    .map(|at| tree.range().start + at)
            });
        let mut body = String::new();
        for item in &new.additions {
            id = id.checked_add(1).ok_or(UNSUPPORTED)?;
            body.push_str(&item.xml(id, unit)?);
        }
        changes.push(insert_child(xml, tree, body, end)?);
    }
    for (index, (before, after)) in old
        .slide
        .elements
        .iter()
        .zip(&new.slide.elements)
        .enumerate()
    {
        if before == after || new.removed.contains(&index) {
            continue;
        }
        let anchor = old.anchors.get(&index).ok_or(UNSUPPORTED)?;
        let shape = *shapes.get(&anchor.start).ok_or(UNSUPPORTED)?;
        let (a, b) = (rect(before), rect(after));
        if a != b {
            let mut coords = [0; 4];
            for i in 0..4 {
                let axis = 2 + i % 2;
                if anchor.mapped[axis] <= 0. {
                    return Err(UNSUPPORTED.into());
                }
                let scale = anchor.rect[axis] as f64 / anchor.mapped[axis] as f64;
                coords[i] =
                    (anchor.rect[i] as f64 + (b[i] as f64 - a[i] as f64) * scale).round() as i64;
            }
            if let Some(prior) = placed.insert(anchor.start, coords) {
                if prior != coords {
                    return Err(UNSUPPORTED.into());
                }
            } else {
                position(xml, shape, coords, &mut changes)?;
            }
        }
        if let (Element::Shape { color: a, .. }, Element::Shape { color: b, .. }) = (before, after)
            && a != b
        {
            replace_fill(
                xml,
                child(shape, P, "spPr").ok_or(UNSUPPORTED)?,
                *b,
                &mut changes,
            )?;
        }
        let (Element::Text(t), Element::Text(u)) = (before, after) else {
            continue;
        };
        let face = (t.font != u.font).then_some(u.font.as_str());
        let styled = t.bold != u.bold || t.italic != u.italic || t.color != u.color;
        if face.is_none() && t.size == u.size && !styled {
            continue;
        }
        for run in shape.descendants().filter(|n| n.is_element()) {
            let Some((font, sz)) = old.run_styles.get(&run.range().start) else {
                continue;
            };
            let font = face.filter(|_| font == &t.font);
            let size = (u.size != t.size).then(|| sz * u.size / t.size);
            if font.is_some() || size.is_some() || styled {
                run_style(xml, run, font, size, (t, u), &mut changes)?;
            }
        }
    }
    for (&(id, raw), &paragraph) in &old.para_of {
        if deleted_ids.contains(&id) {
            continue;
        }
        let from = &old.paragraphs[paragraph];
        let to = new.paragraphs.get(paragraph).ok_or(UNSUPPORTED)?;
        if to == from {
            continue;
        }
        let shape = shapes
            .values()
            .find(|s| {
                s.descendants()
                    .find(|n| n.has_tag_name((P, "cNvPr")))
                    .and_then(|n| n.attribute("id"))
                    .and_then(|a| a.parse().ok())
                    == Some(id)
            })
            .ok_or(UNSUPPORTED)?;
        let p = child(*shape, P, "txBody")
            .and_then(|b| b.children().filter(|n| n.has_tag_name((A, "p"))).nth(raw))
            .ok_or(UNSUPPORTED)?;
        let runs: Vec<_> = p
            .children()
            .filter(|r| r.has_tag_name((A, "r")))
            .filter_map(|r| child(r, A, "t"))
            .filter(|t| t.text().is_some())
            .collect();
        if runs.is_empty() || runs.iter().filter_map(Node::text).collect::<String>() != *from {
            return Err(UNSUPPORTED.into());
        }
        let mut change = run_changes(from, to);
        for t in runs {
            if let Some(value) = change(t.text().ok_or(UNSUPPORTED)?) {
                let range = t.range();
                let start = range.start + xml[range.clone()].find('>').ok_or(UNSUPPORTED)? + 1;
                let stop = range.start + xml[range.clone()].rfind("</").ok_or(UNSUPPORTED)?;
                changes.push((start..stop, escape(&value)));
            }
        }
    }
    if changes.is_empty() {
        return Err(UNSUPPORTED.into());
    }
    apply(xml, changes)
}

pub fn rewrite(bytes: &[u8], updated: &Deck) -> Result<Vec<u8>, String> {
    let original = read(bytes)?;
    if original.slides.len() != updated.slides.len() {
        return Err(UNSUPPORTED.into());
    }
    let mut archive = ZipArchive::new(Cursor::new(bytes)).map_err(|e| e.to_string())?;
    let mut out = ZipWriter::new(Cursor::new(Vec::new()));
    let mut seen = BTreeSet::new();
    for i in 0..archive.len() {
        let mut f = archive.by_index(i).map_err(|e| e.to_string())?;
        let name = f.name().map_err(|e| e.to_string())?.to_string();
        if name.to_lowercase().starts_with("_xmlsignatures/") || !seen.insert(name.clone()) {
            return Err(UNSUPPORTED.into());
        }
        if let Some(n) = original.slides.iter().position(|p| p.part == name) {
            let (old, new) = (&original.slides[n], &updated.slides[n]);
            if new.additions.is_empty()
                && new.removed.is_empty()
                && old.slide.pptx_alpha == new.slide.pptx_alpha
                && new.transition_edit.is_empty()
                && new.effect_edit.is_empty()
                && old.slide.elements == new.slide.elements
                && old.paragraphs == new.paragraphs
            {
                out.raw_copy_file(f).map_err(|e| e.to_string())?;
                continue;
            }
            let mut raw = Vec::new();
            f.by_ref()
                .take(MAX_PART)
                .read_to_end(&mut raw)
                .map_err(|e| e.to_string())?;
            let xml = std::str::from_utf8(raw.strip_prefix(b"\xef\xbb\xbf").unwrap_or(&raw))
                .map_err(|_| UNSUPPORTED)?;
            out.start_file(
                name,
                SimpleFileOptions::default().compression_method(f.compression()),
            )
            .map_err(|e| e.to_string())?;
            let changed = slide_xml(
                xml,
                old,
                new,
                original.size_emu[0] as f64 / old.slide.size[0] as f64,
            )?;
            out.write_all(changed.as_bytes())
                .map_err(|e| e.to_string())?;
        } else {
            out.raw_copy_file(f).map_err(|e| e.to_string())?;
        }
    }
    let data = out.finish().map_err(|e| e.to_string())?.into_inner();
    let verified = read(&data)?;
    if verified.slides.len() != updated.slides.len() {
        return Err(UNSUPPORTED.into());
    }
    for (want, got) in updated.slides.iter().zip(&verified.slides) {
        let removed: BTreeSet<_> = want
            .removed
            .iter()
            .filter_map(|i| want.anchors.get(i)?.id)
            .collect();
        let omitted: BTreeSet<_> = want
            .para_of
            .iter()
            .filter(|((id, _), _)| removed.contains(id))
            .map(|(_, &idx)| idx)
            .collect();
        let expected = want
            .paragraphs
            .iter()
            .enumerate()
            .filter(|(i, _)| !omitted.contains(i))
            .map(|(_, p)| p)
            .chain(
                want.additions
                    .iter()
                    .filter(|b| b.rectangle.is_none())
                    .map(|b| &b.text),
            );
        if want.slide.pptx_alpha != got.slide.pptx_alpha
            || !expected.eq(&got.paragraphs)
            || want.slide.elements.len() - want.removed.len() + want.additions.len()
                != got.slide.elements.len()
        {
            return Err(UNSUPPORTED.into());
        }
    }
    Ok(data)
}
