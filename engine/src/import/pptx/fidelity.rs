use super::*;
use std::io::{Cursor, Write};
use zip::{ZipWriter, write::SimpleFileOptions};

const SPEAKER: &[u8] = include_bytes!("../../../../tools/pptx-bench/decks/speaker-missing.pptx");

fn sample(pages: &[String], media: bool) -> Vec<u8> {
    let pkg = Package::open(SPEAKER).unwrap();
    let mut zip = ZipWriter::new(Cursor::new(Vec::new()));
    let mut part = |name: &str, data: &[u8]| {
        zip.start_file(name, SimpleFileOptions::default()).unwrap();
        zip.write_all(data).unwrap();
    };
    for (name, bytes) in pkg.files {
        if let Some(i) = name
            .strip_prefix("ppt/slides/slide")
            .and_then(|s| s.strip_suffix(".xml"))
            .and_then(|s| s.parse::<usize>().ok())
            && let Some(page) = pages.get(i - 1)
        {
            let s = format!(r#"<p:sld xmlns:a="{A}" xmlns:p="{P}" xmlns:r="{R}">{page}</p:sld>"#);
            part(&name, s.as_bytes());
        } else if media && name == "ppt/slides/_rels/slide1.xml.rels" {
            part(&name,br#"<Relationships><Relationship Id="values" Target="../charts/chart99.xml"/><Relationship Id="nodes" Target="../diagrams/data99.xml"/><Relationship Id="sound" Target="../media/s.wav"/><Relationship Id="film" Target="../media/v.mp4"/><Relationship Id="remote" TargetMode="External" Target="../media/v.mp4"/></Relationships>"#);
        } else {
            part(&name, &bytes);
        }
    }
    if media {
        part("ppt/charts/chart99.xml",br#"<chart><ser><cat><pt idx="1"><v>Sunday</v></pt></cat><val><pt idx="1"><v>-15</v></pt></val></ser></chart>"#);
        part("ppt/diagrams/data99.xml",format!(r#"<diagram xmlns:a="{A}"><pt><a:p><a:r><a:t>Welcome</a:t></a:r></a:p></pt><pt type="asst"><a:p><a:r><a:t>Offering</a:t></a:r></a:p></pt></diagram>"#).as_bytes());
        part("ppt/media/s.wav", b"RIFF0000WAVE");
        part("ppt/media/v.mp4", b"0000ftypmp42");
    }
    zip.finish().unwrap().into_inner()
}
fn content(x: usize) -> String {
    format!(
        r#"<p:cSld><p:spTree><p:sp><p:nvSpPr><p:cNvPr id="2" name="!!Logo"/></p:nvSpPr><p:spPr><a:xfrm><a:off x="{x}" y="200000"/><a:ext cx="2000000" cy="600000"/></a:xfrm><a:gradFill><a:gsLst><a:gs pos="0"><a:srgbClr val="000000"/></a:gs><a:gs pos="100000"><a:srgbClr val="FFFFFF"/></a:gs></a:gsLst></a:gradFill></p:spPr><p:txBody><a:p><a:r><a:rPr sz="1200"/><a:t>One </a:t></a:r><a:r><a:rPr b="1" sz="1200"/><a:t>two</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld>"#
    )
}
fn click(kind: &str, action: &str) -> String {
    format!(
        r#"<p:cTn nodeType="clickEffect" presetClass="{kind}" presetID="10"><p:childTnLst><p:{action}><p:cBhvr><p:cTn dur="500"/><p:tgtEl><p:spTgt spid="2"/></p:tgtEl></p:cBhvr></p:{}></p:childTnLst></p:cTn>"#,
        action.split_whitespace().next().unwrap()
    )
}
fn timing(body: &str) -> String {
    format!(
        r#"<p:timing><p:cTn nodeType="mainSeq"><p:childTnLst>{body}</p:childTnLst></p:cTn></p:timing>"#
    )
}

#[test]
fn transparent_first_stop_keeps_a_gradient_separate_from_its_text() {
    let page = content(0).replace(
        r#"<a:srgbClr val="000000"/>"#,
        r#"<a:srgbClr val="000000"><a:alpha val="0"/></a:srgbClr>"#,
    );
    let deck = read(&sample(&[page], false)).unwrap();
    let slide = &deck.slides[0];
    assert!(matches!(slide.slide.elements[0], Element::Shape { .. }));
    assert!(matches!(slide.slide.elements[1], Element::Text(_)));
    assert_eq!(slide.gradients[&0].sample(0., 0.)[3], 0);
    assert_eq!(slide.gradients[&0].sample(1., 0.)[3], 255);
    assert!(!slide.gradients.contains_key(&1));
}

#[test]
fn mixed_text_draft_matches_the_reopened_paragraph_and_formatting() {
    let source = sample(&[content(0)], false);
    for replacement in ["One tiga", "Één two", "One two!", "One 二"] {
        let mut deck = read(&source).unwrap();
        let page = &mut deck.slides[0];
        let Element::Text(text) = &mut page.slide.elements[1] else {
            panic!()
        };
        text.text = replacement.into();
        text.italic = true;
        text.size *= 1.5;
        page.paragraphs[0] = replacement.into();
        page.sync_text_runs();
        let saved = read(&rewrite(&source, &deck).unwrap()).unwrap();
        let draft = &deck.slides[0].rich[&1][0];
        assert_eq!(draft, &saved.slides[0].rich[&1][0]);
        assert_eq!(
            draft
                .iter()
                .map(|run| run.text.as_str())
                .collect::<String>(),
            replacement
        );
        assert!(!draft[0].bold && draft[1].bold && draft.iter().all(|run| run.italic));
    }
}

#[test]
fn save_reopen_preserves_notes_runs_and_reversible_clicks() {
    let source = sample(
        &[content(0) + &timing(&click("entr", r#"animEffect filter="fade""#))],
        false,
    );
    let mut d = read(&source).unwrap();
    let slide = &mut d.slides[0];
    assert_eq!(slide.rich[&1][0].len(), 2);
    assert_eq!(slide.gradients[&0].sample(0.5, 0.), [128, 128, 128, 255]);
    slide.edit_effects(Some(true), "push", "wipe").unwrap();
    slide
        .add_rectangle([10., 100., 200., 40.], 0x336699)
        .unwrap();
    let Element::Text(t) = &mut slide.slide.elements[1] else {
        panic!()
    };
    t.color = [1., 0., 0., 1.];
    t.italic = true;
    t.size *= 1.5;
    let saved = rewrite(&source, &d).unwrap();
    let mut second = read(&saved).unwrap();
    let page = &mut second.slides[0];
    assert!(page.slide.pptx_alpha);
    assert_eq!(page.slide.transition.as_ref().unwrap().name, "push");
    assert_eq!(
        page.builds[0].timing_mut(0).unwrap().transition.name,
        "wipe"
    );
    assert_eq!(page.slide.elements.len(), 3);
    assert_eq!(page.paragraphs, ["One two"]);
    assert!(
        page.rich[&1][0]
            .iter()
            .all(|t| t.italic && t.color == [1., 0., 0., 1.])
    );
    assert_eq!(page.notes, d.slides[0].notes);
    assert_ne!(page.visible(1, None, 0), page.visible(1, None, 1));
    page.edit_effects(Some(false), "fade", "fade").unwrap();
    let restored = read(&rewrite(&saved, &second).unwrap()).unwrap();
    assert!(!restored.slides[0].slide.pptx_alpha);
}

#[test]
fn embedded_media_are_separate_clicks_and_external_relations_stay_closed() {
    let mut s = String::from("<p:cSld><p:spTree>");
    for (id, kind, rel) in [
        (1, "audio", "sound"),
        (2, "video", "film"),
        (3, "video", "remote"),
    ] {
        s.push_str(&format!(r#"<p:pic><p:nvPicPr><p:cNvPr id="{id}"/><p:nvPr><a:{kind}File r:link="{rel}"/></p:nvPr></p:nvPicPr><p:spPr><a:xfrm><a:off x="10" y="20"/><a:ext cx="100000" cy="200000"/></a:xfrm></p:spPr></p:pic>"#));
    }
    s += "</p:spTree></p:cSld>";
    let d = read(&sample(&[s], true)).unwrap();
    let p = &d.slides[0];
    assert_eq!(p.clips.len(), 2);
    assert!(p.clips[0].audio && !p.clips[1].audio && p.missing_media);
    assert_eq!((p.clips[0].start, p.clips[1].start), (Some(1), Some(2)));
    assert_eq!(p.builds.len(), 2);
}

#[test]
fn cached_charts_tables_and_smartart_keep_their_text_and_mark_simplification() {
    let mut page = String::from("<p:cSld><p:spTree>");
    for body in [
        r#"<a:tbl><a:tblGrid><a:gridCol w="1"/></a:tblGrid><a:tr><a:tc><a:p><a:r><a:t>Budget</a:t></a:r></a:p></a:tc></a:tr></a:tbl>"#,
        r#"<chart r:id="values"/>"#,
        r#"<relIds r:dm="nodes"/>"#,
    ] {
        page.push_str(&format!(r#"<p:graphicFrame><p:xfrm><a:off x="0" y="0"/><a:ext cx="3000000" cy="1000000"/></p:xfrm><a:graphic><a:graphicData>{body}</a:graphicData></a:graphic></p:graphicFrame>"#));
    }
    page += "</p:spTree></p:cSld>";
    let deck = read(&sample(&[page], true)).unwrap();
    let slide = &deck.slides[0];
    let labels = slide
        .slide
        .elements
        .iter()
        .filter_map(|e| match e {
            Element::Text(t) => Some(t.text.as_str()),
            _ => None,
        })
        .collect::<Vec<_>>();
    assert_eq!(labels, ["Budget", "Sunday", "-15", "Welcome", "Offering"]);
    assert!(slide.approximate);
    assert_eq!(slide.skipped, 0);
}

#[test]
fn morph_then_motion_and_emphasis_keep_authored_geometry() {
    let s = content(1000000) + r#"<p:transition><p:morph/></p:transition>"#;
    let path = click("path", r#"animMotion path="M 0 0 L 0.2 0.1 E""#);
    let emphasis = click("emph", "animScale")
        .replace("<p:cBhvr>", r#"<p:by x="150000" y="150000"/><p:cBhvr>"#);
    let d = read(&sample(
        &[
            content(0),
            s.as_str().to_owned() + &timing(&(path + &emphasis)),
        ],
        false,
    ))
    .unwrap();
    let page = &d.slides[1];
    assert_eq!(page.tracks.len(), 3);
    let tr = page.tracks.iter().find(|t| t.step == 0).unwrap();
    assert!(tr.frames[0][0] < tr.frames[1][0]);
    let (from, to) = page.position(1, 1).unwrap();
    assert!((to[0] - from[0] - 0.2).abs() < 0.0001);
    assert!((page.position(1, 2).unwrap().1[2] / to[2] - 1.5).abs() < 0.001);
}
