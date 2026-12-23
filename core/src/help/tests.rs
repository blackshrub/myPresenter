//! The assistant against a fake model server (a local HTTP listener that records each request body and
//! answers with scripted server-sent events), the guide against the writing rules, and one measured
//! call to the real model (ignored by default).

use super::*;
use engine::model::{Element, Group, PlaylistItem, Presentation, Slide, TextBox};
use std::io::{BufRead, BufReader, Read, Write};
use std::net::TcpListener;
use std::sync::Mutex;
use tokio::sync::mpsc::{UnboundedReceiver, unbounded_channel};

/// A fake Messages API: answers the scripted responses in order and keeps every request body.
struct Fake {
    url: String,
    bodies: Arc<Mutex<Vec<Value>>>,
}

fn fake(script: Vec<(u16, String)>) -> Fake {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("http://{}/v1/messages", listener.local_addr().unwrap());
    let bodies = Arc::new(Mutex::new(Vec::new()));
    let seen = bodies.clone();
    std::thread::spawn(move || {
        for ((status, answer), conn) in script.into_iter().zip(listener.incoming()) {
            let mut conn = conn.unwrap();
            let mut r = BufReader::new(conn.try_clone().unwrap());
            let mut len = 0;
            loop {
                let mut line = String::new();
                r.read_line(&mut line).unwrap();
                if line.trim().is_empty() {
                    break;
                }
                if let Some(v) = line.to_lowercase().strip_prefix("content-length:") {
                    len = v.trim().parse().unwrap();
                }
            }
            let mut body = vec![0; len];
            r.read_exact(&mut body).unwrap();
            seen.lock()
                .unwrap()
                .push(serde_json::from_slice(&body).unwrap());
            let kind = if status == 200 {
                "text/event-stream"
            } else {
                "application/json"
            };
            write!(conn, "HTTP/1.1 {status} X\r\ncontent-type: {kind}\r\ncontent-length: {}\r\nconnection: close\r\n\r\n{answer}", answer.len()).unwrap();
        }
    });
    Fake { url, bodies }
}

/// Server-sent events for one message: text in two pieces, then tool calls.
fn sse(text: &str, tools: &[(&str, Value)]) -> (u16, String) {
    let mut ev = vec![
        json!({"type": "message_start", "message": {"usage": {"input_tokens": 300, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 12000, "output_tokens": 1}}}),
    ];
    if !text.is_empty() {
        let (a, b) = text.split_at(text.len() / 2);
        ev.push(json!({"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}));
        ev.push(json!({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": a}}));
        ev.push(json!({"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": b}}));
        ev.push(json!({"type": "content_block_stop", "index": 0}));
    }
    for (i, (name, input)) in tools.iter().enumerate() {
        let i = i + 1;
        ev.push(json!({"type": "content_block_start", "index": i, "content_block": {"type": "tool_use", "id": format!("t{i}"), "name": name, "input": {}}}));
        ev.push(json!({"type": "content_block_delta", "index": i, "delta": {"type": "input_json_delta", "partial_json": input.to_string()}}));
        ev.push(json!({"type": "content_block_stop", "index": i}));
    }
    let stop = if tools.is_empty() {
        "end_turn"
    } else {
        "tool_use"
    };
    ev.push(json!({"type": "message_delta", "delta": {"stop_reason": stop}, "usage": {"output_tokens": 80}}));
    ev.push(json!({"type": "message_stop"}));
    (
        200,
        ev.iter()
            .map(|e| format!("event: {}\ndata: {e}\n\n", e["type"].as_str().unwrap()))
            .collect(),
    )
}

fn slide(id: &str, text: &str) -> Slide {
    Slide {
        id: id.into(),
        enabled: true,
        elements: vec![Element::Text(TextBox {
            text: text.into(),
            ..Default::default()
        })],
        ..Default::default()
    }
}

/// A small show: a song on air at slide 2, a playlist of three, two looks, a stage screen.
fn world() -> World {
    let song = Presentation {
        id: "song".into(),
        name: "Besar Setia-Mu".into(),
        library: "Song".into(),
        groups: vec![Group {
            id: "g".into(),
            name: "Verse 1".into(),
            slides: vec![slide("s1", "Besar setia-Mu"), slide("s2", "Tuhan Allahku")],
            ..Default::default()
        }],
        ..Default::default()
    };
    let other = Presentation {
        id: "other".into(),
        name: "Kasih Setia".into(),
        library: "Song".into(),
        groups: song.groups.clone(),
        ..Default::default()
    };
    let item = |p: &Presentation| PlaylistItem::Presentation {
        name: p.name.clone(),
        presentation_id: Some(p.id.clone()),
        path: String::new(),
        arrangement: None,
        group_order: Vec::new(),
        background_path: None,
        display_preset_id: None,
        display_override: None,
        timing: None,
        slide_range: None,
    };
    let lib = engine::model::Library {
        presentations: vec![song.clone(), other.clone()],
        templates: vec![engine::model::Template {
            id: "t".into(),
            name: "Minggu".into(),
            segments: vec![engine::model::Segment {
                id: "pujian".into(),
                name: "Pujian".into(),
                items: vec![engine::model::Item {
                    id: "t1".into(),
                    kind: PlaylistItem::Cue { name: "Doa".into() },
                    operator_note: String::new(),
                    plan: Default::default(),
                }],
                ..Default::default()
            }],
        }],
        rundowns: vec![engine::model::Rundown {
            id: "pl".into(),
            name: "Minggu".into(),
            template_id: Some("t".into()),
            segments: vec![engine::model::RundownSegment {
                id: "pujian".into(),
                name: "Pujian".into(),
                after: vec![
                    engine::model::Item {
                        id: "i1".into(),
                        kind: item(&song),
                        operator_note: String::new(),
                        plan: Default::default(),
                    },
                    engine::model::Item {
                        id: "i2".into(),
                        kind: item(&other),
                        operator_note: String::new(),
                        plan: Default::default(),
                    },
                ],
                ..Default::default()
            }],
            ..Default::default()
        }],
        ..Default::default()
    };
    let facts = Facts {
        on_air: Some(diagnose::OnAir {
            presentation_id: "song".into(),
            name: "Besar Setia-Mu".into(),
            library: "Song".into(),
            index: 1,
            previous: Some(0),
            slides: 2,
            item: Some(1),
            cleared: false,
            first_line: "Tuhan Allahku".into(),
        }),
        look: Some("Lirik".into()),
        looks: vec![
            diagnose::LookFacts {
                name: "Lirik".into(),
                hides: vec![],
            },
            diagnose::LookFacts {
                name: "Ayat".into(),
                hides: vec![],
            },
        ],
        screens: vec![diagnose::ScreenFacts {
            id: "st".into(),
            name: "Stage Screen".into(),
            stage: true,
            out: true,
            layout: Some("Lirik".into()),
            ..Default::default()
        }],
        layouts: vec![("Lirik".into(), 2), ("Full".into(), 1)],
        device: "null".into(),
        device_open: true,
        ..Default::default()
    };
    World {
        api: None,
        docs: api::Library::from_model(&lib),
        facts,
        timers: vec![("Khotbah".into(), 1800.0, false)],
        stage_message: None,
        props: vec![],
        playlist: Some("pl".into()),
        live_item: Some(1),
        slides: vec![
            ("s1".into(), Some((0, "Besar setia-Mu".into()))),
            ("s2".into(), Some((0, "Tuhan Allahku".into()))),
        ],
        suggestions: vec![],
        settings: pb::Settings {
            audio: Some(pb::AudioSettings {
                output: "null".into(),
                gain_db: 0.0,
                ..Default::default()
            }),
            ..Default::default()
        },
    }
}

fn ask(q: &str) -> pb::AskHelp {
    pb::AskHelp {
        ask_id: 7,
        question: q.into(),
        language: "en".into(),
        workspace: "show".into(),
        status_line: "Look changed to Lirik.".into(),
        ..Default::default()
    }
}

/// Runs one question to its end; returns every answer message.
fn answer(url: &str, key: Option<&str>, a: pb::AskHelp, w: World) -> Vec<pb::HelpAnswer> {
    let (tx, mut rx) = unbounded_channel();
    let key = key.map(str::to_owned);
    let mut asst = Assistant::new(url, Arc::new(move || key.clone()));
    if let Some(h) = asst.ask(a, api::HelpAnswers(tx), w) {
        h.join().unwrap();
    }
    drain(&mut rx)
}

fn drain(rx: &mut UnboundedReceiver<pb::HelpAnswer>) -> Vec<pb::HelpAnswer> {
    let mut out = Vec::new();
    while let Ok(a) = rx.try_recv() {
        out.push(a);
    }
    out
}

fn last(a: &[pb::HelpAnswer]) -> &pb::HelpAnswer {
    let l = a.last().unwrap();
    assert!(l.done, "the last message closes the answer");
    l
}

#[test]
fn the_answer_streams_in_pieces_with_the_cached_guide_and_the_live_context() {
    let f = fake(vec![sse(
        "1. Press Ctrl+K.\n2. Type the reference.\n3. Press Enter.",
        &[],
    )]);
    let got = answer(
        &f.url,
        Some("k"),
        ask("How do I put a Bible verse on screen?"),
        world(),
    );
    let pieces: Vec<&str> = got
        .iter()
        .filter(|a| !a.text.is_empty())
        .map(|a| a.text.as_str())
        .collect();
    assert_eq!(pieces.len(), 2, "text arrives as the model writes it");
    assert_eq!(
        pieces.concat(),
        "1. Press Ctrl+K.\n2. Type the reference.\n3. Press Enter."
    );
    let end = last(&got);
    assert_eq!(end.problem, P::None as i32);
    assert!(end.proposal.is_none());
    let u = end.usage.unwrap();
    assert_eq!(
        (u.cache_read_tokens, u.output_tokens, u.rounds, u.rewritten),
        (12000, 80, 1, false)
    );
    assert!((u.cost_usd - (300.0 * 2.0 + 12000.0 * 0.10 + 80.0 * 10.0) / 1e6).abs() < 1e-9);

    let body = &f.bodies.lock().unwrap()[0];
    assert_eq!(body["model"], MODEL);
    assert_eq!(body["stream"], true);
    assert_eq!(body["system"][0]["cache_control"]["type"], "ephemeral");
    let system = body["system"][0]["text"].as_str().unwrap();
    assert!(
        system.contains("Coming from ProPresenter") && system.contains("Pindah dari ProPresenter"),
        "the whole guide, both languages"
    );
    assert!(system.contains("Kosongkan semua"), "the vocabulary");
    let user = body["messages"][0]["content"].as_str().unwrap();
    // the owner lifted the privacy limit: the slide text on air goes with the question
    assert!(
        user.contains("On air: \"Besar Setia-Mu\" (Song), slide 2 of 2.")
            && user.contains("Tuhan Allahku <- current")
    );
    assert!(
        user.contains("Status line: \"Look changed to Lirik.\"")
            && user.contains("Answer in English.")
    );
    assert!(user.ends_with("How do I put a Bible verse on screen?"));
}

#[test]
fn offline_no_key_and_the_rate_limit_answer_at_once() {
    // nothing listens on port 1 (a freed ephemeral port could go to another test's fake server)
    let got = answer(
        "http://127.0.0.1:1/v1/messages",
        Some("k"),
        ask("hi"),
        world(),
    );
    assert_eq!(last(&got).problem, P::Offline as i32);

    let f = fake(vec![]);
    let got = answer(&f.url, None, ask("hi"), world());
    assert_eq!(last(&got).problem, P::NoKey as i32);
    assert!(f.bodies.lock().unwrap().is_empty(), "no key: no request");

    let f = fake(vec![(401, "{}".into())]);
    assert_eq!(
        last(&answer(&f.url, Some("bad"), ask("hi"), world())).problem,
        P::KeyRejected as i32
    );
    let f = fake(vec![(529, "{}".into())]);
    assert_eq!(
        last(&answer(&f.url, Some("k"), ask("hi"), world())).problem,
        P::Busy as i32
    );

    // 20 a minute: the 21st is refused before any request
    let f = fake((0..PER_MINUTE).map(|_| sse("1. Press F2.", &[])).collect());
    let (tx, mut rx) = unbounded_channel();
    let mut asst = Assistant::new(&f.url, Arc::new(|| Some("k".to_owned())));
    for _ in 0..PER_MINUTE {
        asst.ask(ask("q"), api::HelpAnswers(tx.clone()), world())
            .unwrap()
            .join()
            .unwrap();
    }
    assert!(asst.ask(ask("q"), api::HelpAnswers(tx), world()).is_none());
    let got = drain(&mut rx);
    assert_eq!(got.last().unwrap().problem, P::RateLimited as i32);
    assert_eq!(f.bodies.lock().unwrap().len(), PER_MINUTE);
}

#[test]
fn proposals_are_checked_and_never_run() {
    let f = fake(vec![
        sse(
            "Ganti look ke “Ayat”.",
            &[
                ("set_display_preset", json!({"preset": "ayat"})),
                ("delete_library", json!({})),
                ("set_display_preset", json!({"preset": "Nope"})),
            ],
        ),
        sse("Usulan ada di kartu.", &[]),
    ]);
    let mut a = ask("ganti ke tampilan ayat");
    a.language = "id".into();
    let got = answer(&f.url, Some("k"), a, world());
    let end = last(&got);
    let p = end.proposal.as_ref().expect("a proposal");
    assert_eq!(p.actions.len(), 1, "only the valid allowlisted call");
    let look = &p.actions[0];
    assert_eq!(
        (look.kind, look.name.as_str(), look.live),
        (K::SetDisplayPreset as i32, "Ayat", true)
    );
    assert!(
        matches!(&look.live_command.as_ref().unwrap().cmd, Some(pb::live_command::Cmd::SetDisplayPreset(n)) if n == "Ayat")
    );
    // the refused and the wrong call went back to the model as errors
    let bodies = f.bodies.lock().unwrap();
    let results = &bodies[1]["messages"].as_array().unwrap().last().unwrap()["content"];
    assert_eq!(results[1]["is_error"], true);
    assert!(
        results[1]["content"]
            .as_str()
            .unwrap()
            .contains("no tool \"delete_library\"")
    );
    assert!(
        results[2]["content"]
            .as_str()
            .unwrap()
            .contains("no display preset \"Nope\"")
    );
    assert_eq!(results[0]["is_error"], false);
}

#[test]
fn every_allowlisted_tool_makes_its_request() {
    let w = world();
    let ok = |name: &str, input: Value| {
        propose(&w, name, &input).unwrap_or_else(|e| panic!("{name}: {e}"))
    };
    // the rundown: 1 Doa (from the template), 2 Besar Setia-Mu (live), 3 Kasih Setia
    let items = |a: &pb::HelpAction| -> Vec<String> {
        let Some(pb::edit_rundown::Change::Replace(r)) = &a.edit_rundown.as_ref().unwrap().change
        else {
            panic!("a replace")
        };
        r.segments[0]
            .items
            .iter()
            .map(super::item_name_pb)
            .collect()
    };
    let add = ok(
        "add_to_rundown",
        json!({"presentation_id": "other", "position": 0}),
    );
    assert_eq!(
        items(&add),
        ["Doa", "Besar Setia-Mu", "Kasih Setia", "Kasih Setia"],
        "after the live item"
    );
    assert_eq!(add.position, 3);
    let mv = ok("move_rundown_item", json!({"from": 3, "to": 2}));
    assert_eq!(items(&mv), ["Doa", "Kasih Setia", "Besar Setia-Mu"]);
    let rm = ok("remove_rundown_item", json!({"position": 3}));
    assert!(rm.destructive && rm.name == "Kasih Setia");
    assert_eq!(items(&rm), ["Doa", "Besar Setia-Mu"]);
    assert!(
        propose(&w, "remove_rundown_item", &json!({"position": 1}))
            .unwrap_err()
            .contains("template")
    );
    assert!(
        propose(&w, "move_rundown_item", &json!({"from": 3, "to": 1}))
            .is_ok_and(|a| items(&a) == ["Kasih Setia", "Doa", "Besar Setia-Mu"]),
        "before the template's items is a place"
    );
    let text = ok(
        "set_slide_text",
        json!({"slide": 2, "text": "Tuhan Allahku!"}),
    );
    assert!(text.live && text.target == "Tuhan Allahku");
    assert!(
        !ok("set_slide_text", json!({"slide": 1, "text": "x"})).live,
        "not the slide on air"
    );
    let st = ok(
        "set_stage_layout",
        json!({"screen": "Stage Screen", "layout": "full"}),
    );
    assert_eq!(
        (st.name.as_str(), st.target.as_str()),
        ("Full", "Stage Screen")
    );
    assert_eq!(
        ok("start_timer", json!({"timer": "khotbah"})).name,
        "Khotbah"
    );
    assert!(ok("reset_timer", json!({"timer": "Khotbah"})).live);
    assert!(ok("stage_message", json!({"text": "5 menit lagi"})).live);
    let gain = ok(
        "change_setting",
        json!({"setting": "audio_gain_db", "value": "-6"}),
    );
    assert_eq!(gain.settings.unwrap().audio.unwrap().gain_db, -6.0);
    // NDI sound starts and stops while running, like every setting
    let ndi = ok(
        "change_setting",
        json!({"setting": "audio_ndi", "value": "on"}),
    );
    assert!(ndi.live && !ndi.restart);
    assert!(
        propose(
            &w,
            "change_setting",
            &json!({"setting": "api_listen", "value": "0.0.0.0:4710"})
        )
        .is_err()
    );
    assert!(
        propose(
            &w,
            "change_setting",
            &json!({"setting": "audio_gain_db", "value": "40"})
        )
        .is_err()
    );
    assert!(ok("add_scripture", json!({"reference": "Yoh 3:16"})).scripture == "Yoh 3:16");
}

#[test]
fn a_new_plan_gets_a_new_proposal_id() {
    let f = fake(vec![
        sse("x", &[("set_display_preset", json!({"preset": "Ayat"}))]),
        sse("x", &[("set_display_preset", json!({"preset": "Ayat"}))]),
    ]);
    let a = last(&answer(&f.url, Some("k"), ask("Ayat look please"), world()))
        .proposal
        .clone()
        .unwrap();
    let b = last(&answer(&f.url, Some("k"), ask("Ayat look please"), world()))
        .proposal
        .clone()
        .unwrap();
    assert_ne!(a.id, b.id, "one approval covers one proposal");
}

#[test]
fn an_answer_that_breaks_a_writing_rule_is_written_again_once() {
    let f = fake(vec![
        sse("1. Press Ctrl+K and type the reference.", &[]),
        sse("1. Press Ctrl+K.\n2. Type the reference.", &[]),
    ]);
    let got = answer(&f.url, Some("k"), ask("How do I find a verse?"), world());
    let at = got
        .iter()
        .position(|a| a.restart)
        .expect("the UI drops the first text");
    let after: String = got[at..].iter().map(|a| a.text.as_str()).collect();
    assert_eq!(after, "1. Press Ctrl+K.\n2. Type the reference.");
    assert!(last(&got).usage.unwrap().rewritten);
    let bodies = f.bodies.lock().unwrap();
    assert_eq!(bodies[1]["tool_choice"]["type"], "none");
    assert!(
        bodies[1]["messages"][0]["content"]
            .as_str()
            .unwrap()
            .contains("5.2 more than one instruction")
    );
}

#[test]
fn the_guide_list_is_the_folder() {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../docs/guide");
    let mut on_disk = Vec::new();
    for lang in ["en", "id"] {
        for e in std::fs::read_dir(format!("{dir}/{lang}")).unwrap() {
            on_disk.push(format!(
                "{lang}/{}",
                e.unwrap().file_name().to_string_lossy()
            ));
        }
    }
    on_disk.sort();
    let mut listed: Vec<String> = GUIDE.iter().map(|(p, _)| p.to_string()).collect();
    listed.sort();
    assert_eq!(listed, on_disk);
    let en: Vec<_> = listed
        .iter()
        .filter(|p| p.starts_with("en/"))
        .map(|p| &p[3..])
        .collect();
    let id: Vec<_> = listed
        .iter()
        .filter(|p| p.starts_with("id/"))
        .map(|p| &p[3..])
        .collect();
    assert_eq!(en, id, "every page in both languages");
}

#[test]
fn every_guide_page_follows_the_writing_rules() {
    let mut bad = Vec::new();
    for (path, text) in GUIDE {
        let lang = if path.starts_with("id/") {
            ste::Lang::Id
        } else {
            ste::Lang::En
        };
        for i in ste::check(text, lang, ste::Vocabulary::app()) {
            bad.push(format!("{path}: {i}"));
        }
    }
    assert!(bad.is_empty(), "{}", bad.join("\n"));
}

/// Tooltips follow the guide's rules too (ASD-STE100, owner 18 December 2026). The first sentence
/// is the button's name; the rules apply to what follows: what happens, and how to undo it.
#[test]
fn every_tooltip_follows_the_writing_rules() {
    let mut bad = Vec::new();
    for (lang, arb) in [
        (ste::Lang::En, include_str!("../../../ui/lib/l10n/app_en.arb")),
        (ste::Lang::Id, include_str!("../../../ui/lib/l10n/app_id.arb")),
    ] {
        let strings: serde_json::Map<String, serde_json::Value> = serde_json::from_str(arb).unwrap();
        for (key, value) in &strings {
            let Some(text) = value.as_str().filter(|_| key.contains("Tip") && !key.starts_with('@')) else {
                continue;
            };
            // A placeholder is a name or a number: one quoted word (8.5).
            let (mut plain, mut depth) = (String::new(), 0);
            for c in text.chars() {
                match c {
                    '{' if depth == 0 => (plain.push_str("“x”"), depth = 1).1,
                    '{' => depth += 1,
                    '}' => depth -= 1,
                    _ if depth == 0 => plain.push(c),
                    _ => {}
                }
            }
            let body = plain.split_once(". ").map_or("", |(_, rest)| rest);
            for i in ste::check(body, lang, ste::Vocabulary::app()) {
                bad.push(format!("{}: {key}: {i}", lang.code()));
            }
        }
    }
    assert!(bad.is_empty(), "{} issues:\n{}", bad.len(), bad.join("\n"));
}

#[test]
fn missing_and_ambiguous_audio_values_never_change_the_outputs() {
    let w = world();
    for input in [
        json!({"setting": "audio_output"}),
        json!({"setting": "audio_ndi", "value": "maybe"}),
        json!({"setting": "audio_gain_db", "value": "-5 ms"}),
        json!({"setting": "audio_delay_ms", "value": "10 dB"}),
    ] {
        assert!(propose(&w, "change_setting", &input).is_err(), "{input}");
    }
    for (setting, value) in [
        ("audio_ndi", "Off"),
        ("audio_gain_db", "-12,5 dB"),
        ("audio_delay_ms", "55 ms"),
    ] {
        assert!(setting_action(&w.settings, setting, value).is_ok());
    }
}

#[test]
fn the_emergency_settings_fix_is_a_whole_settings_message() {
    let mut w = world();
    let mut f = w.facts.clone();
    f.gain_db = -50.25;
    w.settings.audio.as_mut().unwrap().gain_db = f.gain_db;
    f.audio = Some("x.mp3".into());
    let d = diagnose(pb::HelpSymptom::Sound, &f, &w.settings);
    let a = &d.causes[0].fix.as_ref().unwrap().actions[0];
    assert_eq!(
        a.target, "-50.25",
        "the proposal identifies the exact old level"
    );
    let s = a.settings.as_ref().unwrap().audio.as_ref().unwrap();
    assert_eq!((s.gain_db, s.output.as_str()), (0.0, "null"));
}

/// The church's library with the service playlist "IBADAH" on air at a song's third slide, as the real
/// runs see it. Needs MYPRESENTER_LIBRARY (the converted ProPresenter library).
fn church_world() -> World {
    let path = std::env::var("MYPRESENTER_LIBRARY").expect("MYPRESENTER_LIBRARY");
    let mut lib: engine::model::Library =
        serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
    engine::cutover::rundowns(&mut lib); // the playlists as rundowns, as after the cutover
    let docs = api::Library::from_model(&lib);
    let mut cue = crate::cue::Cue::new(&lib, docs.clone(), None).unwrap();
    let pl = lib
        .rundowns
        .iter()
        .find(|p| p.name == "IBADAH")
        .expect("the IBADAH rundown");
    let items = docs.rundown_items(&pl.id).unwrap();
    let song = items.iter().position(|i| matches!(&i.kind, PlaylistItem::Presentation { name, .. } if name.starts_with("Sukacita"))).unwrap();
    for c in [
        crate::cue::Command::SelectPlaylist { id: pl.id.clone() },
        crate::cue::Command::GoItem { index: song },
        crate::cue::Command::Next,
        crate::cue::Command::Next,
    ] {
        cue.apply(c, 1.0).unwrap();
    }
    let settings = crate::settings::Settings::default();
    let facts = facts(&cue, &lib, &[], &settings, true, false, 1.0);
    super::world(&cue, &lib, &docs, facts, None, settings.to_pb(false), 1.0)
}

#[derive(Default)]
struct Run {
    text: String,
    first_text: String,
    usage: pb::HelpUsage,
    problem: i32,
    proposal: Option<pb::HelpProposal>,
}

fn real(q: &str, lang: &str, w: &World) -> Run {
    let key = crate::secrets::anthropic_key();
    assert!(key.is_some(), "ANTHROPIC_API_KEY");
    let (tx, mut rx) = unbounded_channel();
    let a = pb::AskHelp {
        ask_id: 1,
        question: q.into(),
        language: lang.into(),
        workspace: "show".into(),
        ..Default::default()
    };
    run(API_URL, key, a, api::HelpAnswers(tx), w);
    let mut r = Run::default();
    let (mut restarted, mut first) = (false, String::new());
    for m in drain(&mut rx) {
        if m.restart {
            restarted = true;
            r.text.clear();
        }
        if !restarted {
            first.push_str(&m.text);
        }
        r.text.push_str(&m.text);
        if m.done {
            r.usage = m.usage.unwrap_or_default();
            r.problem = m.problem;
            r.proposal = m.proposal;
        }
    }
    r.first_text = first;
    r
}

/// The real model on 32 questions (EN and ID) and 10 change requests: latency to the first text, cost,
/// writing-rule compliance before and after the rewrite, proposals. Prints a report and writes the
/// answers to MYPRESENTER_HELP_OUT (a folder) for the writing-signs check.
///   ANTHROPIC_API_KEY=... MYPRESENTER_LIBRARY=library.json cargo test -p core --lib --release -- --ignored real_model --nocapture
#[test]
#[ignore]
fn real_model_questions_and_requests() {
    let w = church_world();
    let set: Value = serde_json::from_str(include_str!("questions.json")).unwrap();
    let out = std::env::var("MYPRESENTER_HELP_OUT").ok();
    let vocab = ste::Vocabulary::app();
    let (mut first_ok, mut final_ok, mut n) = (0, 0, 0);
    let mut firsts = Vec::new();
    let mut costs = Vec::new();
    let mut answers = String::new();
    for (i, q) in set["questions"].as_array().unwrap().iter().enumerate() {
        let q = q.as_str().unwrap();
        let lang = ste::detect(q, ste::Lang::En);
        let r = real(q, lang.code(), &w);
        assert_eq!(r.problem, 0, "{q}");
        n += 1;
        let first_issues = ste::check(&r.first_text, ste::detect(&r.first_text, lang), vocab);
        let final_issues = ste::check(&r.text, ste::detect(&r.text, lang), vocab);
        first_ok += usize::from(first_issues.is_empty());
        final_ok += usize::from(final_issues.is_empty());
        firsts.push(r.usage.first_text_ms);
        costs.push(r.usage.cost_usd);
        println!(
            "Q{:02} [{}] first text {} ms, total {} ms, in {} + cache read {} + cache write {}, out {}, ${:.4}, rewritten {}{}",
            i + 1,
            lang.code(),
            r.usage.first_text_ms,
            r.usage.total_ms,
            r.usage.input_tokens,
            r.usage.cache_read_tokens,
            r.usage.cache_write_tokens,
            r.usage.output_tokens,
            r.usage.cost_usd,
            r.usage.rewritten,
            if final_issues.is_empty() {
                String::new()
            } else {
                format!(
                    " STILL: {}",
                    final_issues
                        .iter()
                        .map(|i| i.to_string())
                        .collect::<Vec<_>>()
                        .join(" | ")
                )
            }
        );
        for i in &first_issues {
            println!("      first pass: {i}");
        }
        answers.push_str(&format!("## Q{:02} {q}\n\n{}\n\n", i + 1, r.text.trim()));
    }
    let mut sorted = firsts.clone();
    sorted.sort();
    let mut c = costs.clone();
    c.sort_by(f64::total_cmp);
    println!(
        "\n{n} questions: compliant first pass {first_ok}/{n} ({:.0} %), after the rewrite {final_ok}/{n} ({:.0} %)",
        100.0 * first_ok as f64 / n as f64,
        100.0 * final_ok as f64 / n as f64
    );
    println!(
        "first text: median {} ms, p90 {} ms, max {} ms; cost per question: median ${:.4}, mean ${:.4}, max ${:.4}",
        sorted[n / 2],
        sorted[n * 9 / 10],
        sorted[n - 1],
        c[n / 2],
        costs.iter().sum::<f64>() / n as f64,
        c[n - 1]
    );

    let mut right = 0;
    let requests = set["actions"].as_array().unwrap();
    for (i, a) in requests.iter().enumerate() {
        let q = a[0].as_str().unwrap();
        let want: Vec<&str> = a[1]
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_str().unwrap())
            .collect();
        let r = real(q, ste::detect(q, ste::Lang::En).code(), &w);
        assert_eq!(r.problem, 0, "{q}");
        let kinds: Vec<String> = r
            .proposal
            .iter()
            .flat_map(|p| &p.actions)
            .map(|a| {
                format!(
                    "{:?} {} {} {}",
                    K::try_from(a.kind).unwrap(),
                    a.name,
                    a.target,
                    a.text
                )
            })
            .collect();
        let tool = |k: &str| match k {
            "set_display_preset" => Some(K::SetDisplayPreset),
            "add_scripture" => Some(K::AddScripture),
            "set_slide_text" => Some(K::SetText),
            "accept_spelling" => Some(K::AcceptSpelling),
            "start_timer" => Some(K::StartTimer),
            "stage_message" => Some(K::StageMessage),
            "reset_timer" => Some(K::ResetTimer),
            "set_stage_layout" => Some(K::SetStageLayout),
            "remove_rundown_item" => Some(K::RemoveItem),
            "add_to_rundown" => Some(K::AddItem),
            _ => None,
        };
        let got: Vec<i32> = r
            .proposal
            .iter()
            .flat_map(|p| &p.actions)
            .map(|a| a.kind)
            .collect();
        let ok = want.iter().any(|k| match tool(k) {
            Some(kind) => got.contains(&(kind as i32)),
            None => got.is_empty(),
        });
        right += usize::from(ok);
        println!(
            "A{:02} {q}: {} ({} ms, ${:.4}){}",
            i + 1,
            if kinds.is_empty() {
                "no proposal".into()
            } else {
                kinds.join("; ")
            },
            r.usage.total_ms,
            r.usage.cost_usd,
            if ok {
                ""
            } else {
                "  <- not the expected change"
            }
        );
        answers.push_str(&format!("## A{:02} {q}\n\n{}\n\n", i + 1, r.text.trim()));
    }
    println!(
        "\nchange requests: {right}/{} proposed the expected change; none ran (proposals only)",
        requests.len()
    );
    if let Some(dir) = out {
        std::fs::create_dir_all(&dir).unwrap();
        std::fs::write(format!("{dir}/answers.md"), answers).unwrap();
    }
}

/// The look check on the cue engine's own resolution (main's automatic look per kind): a song with no
/// look actions of its own, under a look the operator picked that hides the slide layer on Broadcast.
#[test]
fn a_song_without_its_own_look_under_a_look_that_hides_its_slides_is_flagged() {
    use crate::cue::Command as Cmd;
    let lib: engine::model::Library =
        serde_json::from_str(include_str!("../../tests/data/church-autolook.json")).unwrap();
    let mut cue = crate::cue::Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    cue.apply(
        Cmd::SelectPlaylist {
            id: "test-ibadah".into(),
        },
        0.0,
    )
    .unwrap();
    cue.apply(Cmd::GoItem { index: 2 }, 1.0).unwrap(); // Tuntun Langkahku
    let own_look = (0..cue.show.len())
        .filter_map(|i| cue.show.slide_at(i))
        .flat_map(|s| &s.actions)
        .any(|a| matches!(a, engine::model::Action::AudienceLook { .. }));
    assert!(!own_look, "the song has no look action of its own");
    let settings = crate::settings::Settings::default();
    let check = |cue: &crate::cue::Cue, t: f64| {
        diagnose(
            pb::HelpSymptom::Lyrics,
            &facts(cue, &lib, &[], &settings, true, false, t),
            &settings.to_pb(false),
        )
        .causes
    };
    assert!(
        check(&cue, 1.0).is_empty(),
        "Auto shows the look for lyrics"
    );

    cue.apply(
        Cmd::SetLook {
            name: "Not Show Broadcast".into(),
        },
        2.0,
    )
    .unwrap();
    cue.apply(Cmd::Next, 3.0).unwrap(); // the pick holds within the item
    let causes = check(&cue, 3.0);
    assert_eq!(causes.len(), 1, "{causes:?}");
    let c = &causes[0];
    assert_eq!(
        (c.kind, c.name.as_str(), c.detail.as_str()),
        (
            pb::HelpCauseKind::LookHides as i32,
            "Not Show Broadcast",
            "Broadcast"
        )
    );
    let fix = &c.fix.as_ref().unwrap().actions[0];
    assert_eq!(
        (fix.kind, fix.name.as_str()),
        (K::AutoDisplayPreset as i32, "Lirik")
    );

    // the fix through the cue engine, as the UI sends it: the look follows the slides again
    let cmd = crate::control::command(fix.live_command.clone().unwrap().cmd.unwrap()).unwrap();
    cue.apply(cmd, 4.0).unwrap();
    assert_eq!(
        (
            cue.telemetry(4.0).look.as_deref(),
            cue.telemetry(4.0).look_auto
        ),
        (Some("Lirik"), true)
    );
    assert!(check(&cue, 4.0).is_empty());

    // a slide's own look is a choice, not a cause: DOA's own "Not Show Broadcast"
    cue.apply(Cmd::GoItem { index: 8 }, 5.0).unwrap();
    assert_eq!(
        cue.telemetry(5.0).look.as_deref(),
        Some("Not Show Broadcast")
    );
    assert!(check(&cue, 5.0).is_empty());
}
