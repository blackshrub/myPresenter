//! Just enough RTF for ProPresenter text boxes: the words (paragraphs, hex and Unicode escapes) and
//! the formatting of the first run (font from the font table, bold, italic, size, colour from the
//! colour table). ProPresenter renders from the RTF, so these win over the structured attributes.

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Rtf {
    pub text: String,
    pub font: Option<String>,
    pub bold: Option<bool>,
    pub italic: Option<bool>,
    /// Points (RTF stores half-points).
    pub size: Option<f32>,
    pub color: Option<[f32; 4]>,
}

#[derive(Clone, Copy, PartialEq)]
enum Dest {
    Text,
    FontTable,
    ColorTable,
    Skip,
}

#[derive(Clone, Copy)]
struct State {
    dest: Dest,
    uc: usize,
    font: i32,
    bold: bool,
    italic: bool,
    half_points: i32,
    color: i32,
}

pub fn plain_text(rtf: &[u8]) -> String {
    parse(rtf).text
}

pub fn parse(rtf: &[u8]) -> Rtf {
    const SKIP: [&str; 7] = ["stylesheet", "info", "pict", "expandedcolortbl", "listtable", "listoverridetable", "generator"];
    let mut out = Rtf::default();
    let mut fonts: Vec<(i32, String)> = Vec::new();
    let mut colors: Vec<[f32; 4]> = Vec::new();
    let (mut rgb, mut font_name, mut font_def) = ([0u8; 3], String::new(), 0i32);
    let mut stack = vec![State { dest: Dest::Text, uc: 1, font: 0, bold: false, italic: false, half_points: 24, color: 0 }];
    let mut first_run: Option<State> = None;
    let mut pending_skip = 0usize; // fallback characters still to drop after a \u
    let mut i = 0;
    let emit = |c: char, st: &State, out: &mut Rtf, first: &mut Option<State>| {
        if !c.is_whitespace() && first.is_none() {
            *first = Some(*st);
        }
        out.text.push(c);
    };
    while i < rtf.len() {
        let st = *stack.last().unwrap_or(&stack[0]);
        match rtf[i] {
            b'{' => {
                stack.push(st);
                if rtf.get(i + 1..i + 3) == Some(b"\\*") {
                    stack.last_mut().expect("group").dest = Dest::Skip; // optional destination we do not know
                }
                i += 1;
            }
            b'}' => {
                if st.dest == Dest::FontTable && !font_name.trim().is_empty() {
                    fonts.push((font_def, font_name.trim().trim_end_matches(';').to_owned()));
                    font_name.clear();
                }
                stack.pop();
                if stack.is_empty() {
                    break;
                }
                i += 1;
            }
            b'\\' => {
                let next = rtf.get(i + 1).copied().unwrap_or(0);
                if next.is_ascii_alphabetic() {
                    let start = i + 1;
                    let mut j = start;
                    while j < rtf.len() && rtf[j].is_ascii_alphabetic() {
                        j += 1;
                    }
                    let word = std::str::from_utf8(&rtf[start..j]).unwrap_or("");
                    let num_start = j;
                    if j < rtf.len() && (rtf[j] == b'-' || rtf[j].is_ascii_digit()) {
                        j += 1;
                        while j < rtf.len() && rtf[j].is_ascii_digit() {
                            j += 1;
                        }
                    }
                    let param: Option<i32> = std::str::from_utf8(&rtf[num_start..j]).ok().and_then(|s| s.parse().ok());
                    if j < rtf.len() && rtf[j] == b' ' {
                        j += 1; // the delimiter space belongs to the control word
                    }
                    i = j;
                    let top = stack.last_mut().expect("group");
                    match word {
                        "fonttbl" => top.dest = Dest::FontTable,
                        "colortbl" => {
                            top.dest = Dest::ColorTable;
                            rgb = [0; 3];
                        }
                        w if SKIP.contains(&w) => top.dest = Dest::Skip,
                        _ if top.dest == Dest::Skip => {}
                        "f" if top.dest == Dest::FontTable => font_def = param.unwrap_or(0),
                        "red" | "green" | "blue" if top.dest == Dest::ColorTable => {
                            rgb[["red", "green", "blue"].iter().position(|w| *w == word).expect("channel")] = param.unwrap_or(0).clamp(0, 255) as u8
                        }
                        _ if top.dest != Dest::Text => {}
                        "par" | "line" => emit('\n', top, &mut out, &mut first_run),
                        "tab" => emit('\t', top, &mut out, &mut first_run),
                        "lquote" => emit('\u{2018}', top, &mut out, &mut first_run),
                        "rquote" => emit('\u{2019}', top, &mut out, &mut first_run),
                        "ldblquote" => emit('\u{201c}', top, &mut out, &mut first_run),
                        "rdblquote" => emit('\u{201d}', top, &mut out, &mut first_run),
                        "endash" => emit('\u{2013}', top, &mut out, &mut first_run),
                        "emdash" => emit('\u{2014}', top, &mut out, &mut first_run),
                        "uc" => top.uc = param.unwrap_or(1).max(0) as usize,
                        "u" => {
                            let code = param.unwrap_or(0);
                            let code = if code < 0 { code + 65536 } else { code } as u32;
                            if let Some(c) = char::from_u32(code) {
                                let s = *top;
                                emit(c, &s, &mut out, &mut first_run);
                            }
                            pending_skip = top.uc;
                        }
                        "f" => top.font = param.unwrap_or(0),
                        "b" => top.bold = param.unwrap_or(1) != 0,
                        "i" => top.italic = param.unwrap_or(1) != 0,
                        "fs" => top.half_points = param.unwrap_or(24),
                        "cf" => top.color = param.unwrap_or(0),
                        "plain" => {
                            top.bold = false;
                            top.italic = false;
                        }
                        _ => {}
                    }
                } else {
                    let text = st.dest == Dest::Text;
                    match next {
                        b'\'' => {
                            if let Some(hex) = rtf.get(i + 2..i + 4).and_then(|h| std::str::from_utf8(h).ok()).and_then(|h| u8::from_str_radix(h, 16).ok()) {
                                if pending_skip > 0 {
                                    pending_skip -= 1;
                                } else if text {
                                    emit(cp1252(hex), &st, &mut out, &mut first_run);
                                } else if st.dest == Dest::FontTable {
                                    font_name.push(cp1252(hex));
                                }
                            }
                            i += 4;
                        }
                        b'\\' | b'{' | b'}' => {
                            if text {
                                emit(next as char, &st, &mut out, &mut first_run);
                            }
                            i += 2;
                        }
                        b'~' => {
                            if text {
                                emit('\u{a0}', &st, &mut out, &mut first_run);
                            }
                            i += 2;
                        }
                        b'\n' | b'\r' => {
                            if text {
                                emit('\n', &st, &mut out, &mut first_run);
                            }
                            i += 2;
                        }
                        _ => i += 2,
                    }
                }
            }
            b'\r' | b'\n' => i += 1,
            c => {
                match st.dest {
                    Dest::Text => {
                        if pending_skip > 0 {
                            pending_skip -= 1;
                        } else {
                            emit(c as char, &st, &mut out, &mut first_run); // 7-bit text; escapes cover the rest
                        }
                    }
                    Dest::FontTable => {
                        if c == b';' {
                            fonts.push((font_def, font_name.trim().to_owned()));
                            font_name.clear();
                        } else {
                            font_name.push(c as char);
                        }
                    }
                    Dest::ColorTable if c == b';' => {
                        colors.push([rgb[0] as f32 / 255.0, rgb[1] as f32 / 255.0, rgb[2] as f32 / 255.0, 1.0]);
                        rgb = [0; 3];
                    }
                    _ => {}
                }
                i += 1;
            }
        }
    }
    out.text = out.text.trim_end_matches(['\n', ' ']).to_owned();
    if let Some(run) = first_run {
        out.font = fonts.iter().find(|(n, _)| *n == run.font).map(|(_, name)| name.clone());
        out.bold = Some(run.bold);
        out.italic = Some(run.italic);
        out.size = Some(run.half_points as f32 / 2.0);
        // \cf0 is "auto"; entries are counted from the first ';' of the table, which is entry 0
        out.color = (run.color > 0).then(|| colors.get(run.color as usize).copied()).flatten();
    }
    out
}

/// Windows-1252, the code page ProPresenter's RTF uses for \'hh escapes.
pub(super) fn cp1252(b: u8) -> char {
    const HIGH: [char; 32] = [
        '€', '\u{81}', '‚', 'ƒ', '„', '…', '†', '‡', 'ˆ', '‰', 'Š', '‹', 'Œ', '\u{8d}', 'Ž', '\u{8f}', '\u{90}', '‘', '’', '“', '”', '•', '–', '—', '˜', '™', 'š', '›',
        'œ', '\u{9d}', 'ž', 'Ÿ',
    ];
    if (0x80..0xa0).contains(&b) { HIGH[(b - 0x80) as usize] } else { b as char }
}

#[cfg(test)]
mod tests {
    // Lyrics are the product: wrong words or a lost bold/size show on every imported slide.
    #[test]
    fn words_and_first_run_formatting() {
        let rtf = br"{\rtf0\ansi\ansicpg1252{\fonttbl\f0\fnil GillSansMT-Bold;}{\colortbl;\red255\green255\blue255;\red0\green0\blue0;}{\*\expandedcolortbl;;}\uc1\pard\qc\f0\b\i0\fs120\cf1 Gita sorga bergema\par \'93Lahir Raja mulia!\'94\line Caf\u233?}";
        let r = super::parse(rtf);
        assert_eq!(r.text, "Gita sorga bergema\n\u{201c}Lahir Raja mulia!\u{201d}\nCaf\u{e9}");
        assert_eq!(r.font.as_deref(), Some("GillSansMT-Bold"));
        assert_eq!((r.bold, r.italic, r.size, r.color), (Some(true), Some(false), Some(60.0), Some([1.0, 1.0, 1.0, 1.0])));
    }
}
