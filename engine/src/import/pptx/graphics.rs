//! DrawingML shapes outside the ordinary text and picture tree.
use super::*;
type Color = [f32; 4];

pub struct Gradient {
    pub stops: Vec<(f32, Color)>,
    pub angle: f32,
    pub radial: bool,
}

impl Theme {
    pub(super) fn gradient(&self, g: Node) -> Option<Gradient> {
        let mut stops: Vec<_> = g
            .descendants()
            .filter(|n| n.has_tag_name((A, "gs")))
            .take(64)
            .filter_map(|s| {
                let p = (num(s, "pos")? / 100000.).clamp(0., 1.);
                let color = self.color(s.children().find(|n| n.is_element())?, None)?;
                Some((p, color))
            })
            .collect();
        stops.sort_by(|a, b| a.0.total_cmp(&b.0));
        if stops.len() < 2 {
            return None;
        }
        Some(Gradient {
            stops,
            angle: (child(g, A, "lin").and_then(|l| num(l, "ang")).unwrap_or(0.) / 60000.)
                .to_radians(),
            radial: child(g, A, "path").is_some(),
        })
    }
}

impl Gradient {
    pub fn sample(&self, x: f32, y: f32) -> [u8; 4] {
        let (s, c) = self.angle.sin_cos();
        let t = if self.radial {
            ((x - 0.5).hypot(y - 0.5) * 2.).min(1.)
        } else {
            0.5 + ((x - 0.5) * c + (y - 0.5) * s) / (c.abs() + s.abs())
        };
        let n = self.stops.partition_point(|(p, _)| *p < t);
        let (a, left) = self.stops[n.saturating_sub(1)];
        let (b, right) = self.stops[n.min(self.stops.len() - 1)];
        let f = ((t - a) / (b - a).max(0.00001)).clamp(0., 1.);
        std::array::from_fn(|i| ((left[i] + (right[i] - left[i]) * f) * 255.).round() as u8)
    }
}

fn paint(out: &mut DeckSlide, rect: [f32; 4], color: Color) {
    out.slide.elements.push(Element::Shape {
        name: "Diagram".into(),
        rect,
        color,
        style: None,
    });
}
fn label(out: &mut DeckSlide, rect: [f32; 4], value: String, size: f32, color: Color, bold: bool) {
    if value.trim().is_empty() {
        return;
    }
    out.slide.elements.push(Element::Text(TextBox {
        rect,
        text: value,
        size: size.clamp(6., 120.),
        name: "Diagram".into(),
        font: "Noto Sans".into(),
        color,
        bold,
        ..Default::default()
    }));
}
fn text(n: Node) -> String {
    n.descendants()
        .filter(|t| t.has_tag_name((A, "p")))
        .map(|p| {
            p.descendants()
                .filter(|t| t.has_tag_name((A, "t")))
                .filter_map(|t| t.text())
                .collect::<String>()
        })
        .collect::<Vec<_>>()
        .join("\n")
}
fn by_name<'a, 'b>(node: Node<'a, 'b>, name: &str) -> Option<Node<'a, 'b>> {
    node.descendants().find(|n| n.tag_name().name() == name)
}
const INK: Color = [0.06, 0.1, 0.18, 1.];
const WHITE: Color = [1.; 4];
impl Ctx<'_> {
    pub(super) fn graphic(
        &self,
        sp: Node,
        part: &str,
        rect: [f32; 4],
        out: &mut DeckSlide,
        pkg: &Package,
        px: f32,
    ) -> bool {
        let [x, y, w, h] = rect;
        if !rect.iter().all(|v| v.is_finite())
            || w <= 0.
            || h <= 0.
            || out.slide.elements.len() > 1400
        {
            return false;
        }
        let accent = self
            .theme
            .colors
            .get("accent1")
            .copied()
            .unwrap_or([0.13, 0.32, 0.63, 1.]);
        if let Some(table) = child(sp, A, "graphic")
            .and_then(|g| child(g, A, "graphicData"))
            .and_then(|d| child(d, A, "tbl"))
        {
            let cols = table
                .descendants()
                .filter(|n| n.has_tag_name((A, "gridCol")))
                .map(|c| num(c, "w").unwrap_or(1.).max(1.))
                .collect::<Vec<_>>();
            let rows: Vec<_> = table
                .children()
                .filter(|n| n.has_tag_name((A, "tr")))
                .collect();
            if rows.is_empty() || cols.is_empty() || rows.len() * cols.len() > 512 {
                return false;
            }
            let total_w = cols.iter().sum::<f32>();
            let heights: Vec<_> = rows
                .iter()
                .map(|n| num(*n, "h").unwrap_or(1.).max(1.))
                .collect();
            let total_h = heights.iter().sum::<f32>();
            let mut y0 = y;
            let header = child(table, A, "tblPr")
                .is_some_and(|p| matches!(p.attribute("firstRow"), Some("1" | "true")));
            for (i, row) in rows.iter().enumerate() {
                let mut x0 = x;
                for (j, cell) in row
                    .children()
                    .filter(|n| n.has_tag_name((A, "tc")))
                    .take(cols.len())
                    .enumerate()
                {
                    if !["hMerge", "vMerge"]
                        .iter()
                        .any(|k| matches!(cell.attribute(*k), Some("1" | "true")))
                    {
                        let span = |k| num(cell, k).unwrap_or(1.).clamp(1., 512.) as usize;
                        let cw = w * cols[j..(j + span("gridSpan")).min(cols.len())]
                            .iter()
                            .sum::<f32>()
                            / total_w;
                        let ch = h * heights[i..(i + span("rowSpan")).min(rows.len())]
                            .iter()
                            .sum::<f32>()
                            / total_h;
                        let bold = i == 0 && header;
                        let bg = child(cell, A, "tcPr")
                            .and_then(|p| child(p, A, "solidFill"))
                            .and_then(|f| self.theme.fill(f))
                            .unwrap_or(if bold {
                                accent
                            } else if i % 2 == 0 {
                                [0.91, 0.94, 0.98, 1.]
                            } else {
                                WHITE
                            });
                        paint(out, [x0, y0, (cw - 1.).max(1.), (ch - 1.).max(1.)], bg);
                        let run = by_name(cell, "rPr");
                        let fg = run
                            .and_then(|p| child(p, A, "solidFill"))
                            .and_then(|f| self.theme.fill(f))
                            .unwrap_or(if bg[0] * 0.3 + bg[1] * 0.6 + bg[2] * 0.1 > 0.55 {
                                INK
                            } else {
                                WHITE
                            });
                        let size = run
                            .and_then(|p| num(p, "sz"))
                            .map(|s| s * 127. * px)
                            .unwrap_or((ch * 0.45).min(42.));
                        label(
                            out,
                            [x0 + 3., y0 + 1., (cw - 6.).max(1.), (ch - 2.).max(1.)],
                            text(cell),
                            size,
                            fg,
                            bold,
                        );
                    }
                    x0 += w * cols[j] / total_w;
                }
                y0 += h * heights[i] / total_h;
            }
            return true;
        }
        let rels = pkg.rels(part);
        let document = |id: &str| {
            rels.get(id)
                .and_then(|p| pkg.text(p))
                .and_then(|x| Document::parse(x).ok())
        };
        // Use the chart's cached category/value pairs, never an external workbook.
        if let Some(chart) = by_name(sp, "chart")
            .and_then(|n| n.attribute((R, "id")))
            .and_then(document)
        {
            let mut data = Vec::new();
            for ser in chart
                .descendants()
                .filter(|n| n.tag_name().name() == "ser")
                .take(16)
            {
                let title = by_name(ser, "tx")
                    .and_then(|n| by_name(n, "v"))
                    .and_then(|n| n.text())
                    .unwrap_or("");
                let Some(vals) = by_name(ser, "val") else {
                    return false;
                };
                let cats: HashMap<_, _> = by_name(ser, "cat")
                    .into_iter()
                    .flat_map(|n| n.descendants())
                    .filter(|n| n.tag_name().name() == "pt")
                    .filter_map(|n| Some((n.attribute("idx")?, by_name(n, "v")?.text()?)))
                    .collect();
                for pt in vals.descendants().filter(|n| n.tag_name().name() == "pt") {
                    let Some(value) = by_name(pt, "v")
                        .and_then(|v| v.text())
                        .and_then(|s| s.parse::<f64>().ok())
                        .filter(|v| v.is_finite())
                    else {
                        return false;
                    };
                    let index = pt.attribute("idx").unwrap_or("");
                    let category = cats.get(index).copied().unwrap_or(index);
                    data.push((format!("{title}  {category}").trim().to_owned(), value));
                    if data.len() > 96 {
                        return false;
                    }
                }
            }
            if data.is_empty() {
                return false;
            }
            let min = data.iter().map(|v| v.1).fold(0., f64::min);
            let max = data.iter().map(|v| v.1).fold(0., f64::max);
            let range = (max - min).max(f64::MIN_POSITIVE);
            if !range.is_finite() {
                return false;
            }
            let rh = h / data.len() as f32;
            paint(out, rect, WHITE);
            for (i, (key, v)) in data.into_iter().enumerate() {
                let top = y + rh * i as f32;
                label(
                    out,
                    [x, top, w * 0.32, rh],
                    key,
                    (rh * 0.54).min(36.),
                    INK,
                    true,
                );
                let start = ((v.min(0.) - min) / range) as f32;
                if v != 0. {
                    paint(
                        out,
                        [
                            x + w * (0.33 + start * 0.48),
                            top + rh * 0.2,
                            w * 0.48 * (v.abs() / range) as f32,
                            rh * 0.6,
                        ],
                        accent,
                    );
                }
                label(
                    out,
                    [x + w * 0.82, top, w * 0.18, rh],
                    v.to_string(),
                    (rh * 0.5).min(36.),
                    INK,
                    false,
                );
            }
            out.approximate = true;
            return true;
        }
        if let Some(diagram) = by_name(sp, "relIds")
            .and_then(|n| n.attribute((R, "dm")))
            .and_then(document)
        {
            // Prefer authored SmartArt shapes. If the cached drawing is absent,
            // keep the exact text in reading order and flag the simplified layout.
            if let Some(drawing) = diagram
                .descendants()
                .find_map(|n| n.attribute("relId"))
                .and_then(document)
            {
                let before = out.slide.elements.len();
                for shape in drawing
                    .descendants()
                    .filter(|n| n.tag_name().name() == "sp")
                    .take(128)
                {
                    let Some(tr) = by_name(shape, "xfrm") else {
                        continue;
                    };
                    let Some((off, ext)) = child(tr, A, "off").zip(child(tr, A, "ext")) else {
                        continue;
                    };
                    let rc = [
                        x + num(off, "x").unwrap_or(0.) * px,
                        y + num(off, "y").unwrap_or(0.) * px,
                        num(ext, "cx").unwrap_or(0.) * px,
                        num(ext, "cy").unwrap_or(0.) * px,
                    ];
                    if rc[2] <= 0. || rc[3] <= 0. {
                        continue;
                    }
                    if let Some(fill) = by_name(shape, "spPr")
                        .and_then(|n| child(n, A, "solidFill"))
                        .and_then(|f| self.theme.fill(f))
                    {
                        paint(out, rc, fill);
                    }
                    label(out, rc, text(shape), 32., INK, true);
                }
                if out.slide.elements.len() > before {
                    out.approximate = true;
                    return true;
                }
            }
            let items: Vec<_> = diagram
                .descendants()
                .filter(|n| {
                    n.tag_name().name() == "pt"
                        && matches!(n.attribute("type"), None | Some("node" | "asst"))
                })
                .map(text)
                .filter(|s| !s.trim().is_empty())
                .take(97)
                .collect();
            if items.is_empty() || items.len() > 96 {
                return false;
            }
            let rh = h / items.len() as f32;
            for (i, title) in items.into_iter().enumerate() {
                let rc = [x, y + i as f32 * rh, w, rh * 0.95];
                paint(out, rc, accent);
                label(out, rc, title, (rh * 0.5).min(42.), WHITE, true);
            }
            out.approximate = true;
            return true;
        }
        false
    }
}
