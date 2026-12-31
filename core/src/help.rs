//! In-app Help: an assistant on Claude Sonnet 5.6 that answers from the user guide (docs/guide) and a
//! small live context, and the emergency checks (help/diagnose.rs).
//!
//! The assistant never runs anything. It may propose changes through a fixed list of tools; the core
//! checks every argument against the library and the live show, and sends the result as a
//! HelpProposal of ready-made API requests. The operator approves them with a click in the UI, which
//! then sends those requests on the normal path (Undo, the spelling net, the status line). A tool
//! that is not on the list is refused. Answers pass the writing-rules checker (help/ste.rs); one that
//! breaks a rule is written again once.
//!
//! The system prompt (rules, vocabulary, the whole guide) is the same for every question and is
//! cached; the live context goes with the question.

pub mod claude;
pub mod diagnose;
pub mod ste;

use api::pb::{self, HelpActionKind as K, HelpProblem as P};
use diagnose::Facts;
use serde_json::{Value, json};
use std::collections::VecDeque;
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};

pub const MODEL: &str = "claude-sonnet-5-6";
pub const API_URL: &str = "https://api.anthropic.com/v1/messages";
/// Questions per minute from this computer (the core's), so a stuck key or a loop costs little.
pub const PER_MINUTE: usize = 20;
/// Model calls per question: read-only tool rounds included, the rewrite not.
const ROUNDS: usize = 4;

macro_rules! pages {
    ($($p:literal),* $(,)?) => { &[$(($p, include_str!(concat!("../../docs/guide/", $p)))),*] };
}

/// The user guide, built in: path under docs/guide and its markdown. The UI has the same pages
/// (ui/lib/help/guide.g.dart); a test checks this list against the folder.
pub const GUIDE: &[(&str, &str)] = pages!(
    "en/00-how-it-works.md",
    "en/01-start.md",
    "en/02-going-live.md",
    "en/03-clearing.md",
    "en/04-looks-and-stage.md",
    "en/05-messages.md",
    "en/06-timers.md",
    "en/07-audio.md",
    "en/08-bible.md",
    "en/09-plan.md",
    "en/10-check.md",
    "en/11-edit.md",
    "en/12-spelling.md",
    "en/13-paste-lyrics.md",
    "en/14-previews.md",
    "en/15-problems.md",
    "en/16-help.md",
    "en/17-keys.md",
    "en/18-from-propresenter.md",
    "en/19-auto-look.md",
    "en/20-loops.md",
    "en/21-install.md",
    "en/22-obs.md",
    "en/23-bring-songs.md",
    "en/24-camera.md",
    "en/25-midi-osc.md",
    "id/00-how-it-works.md",
    "id/01-start.md",
    "id/02-going-live.md",
    "id/03-clearing.md",
    "id/04-looks-and-stage.md",
    "id/05-messages.md",
    "id/06-timers.md",
    "id/07-audio.md",
    "id/08-bible.md",
    "id/09-plan.md",
    "id/10-check.md",
    "id/11-edit.md",
    "id/12-spelling.md",
    "id/13-paste-lyrics.md",
    "id/14-previews.md",
    "id/15-problems.md",
    "id/16-help.md",
    "id/17-keys.md",
    "id/18-from-propresenter.md",
    "id/19-auto-look.md",
    "id/20-loops.md",
    "id/21-install.md",
    "id/22-obs.md",
    "id/23-bring-songs.md",
    "id/24-camera.md",
    "id/25-midi-osc.md",
);

/// The whole system prompt: instructions, the app's vocabulary, the guide. Built once.
pub fn system_prompt() -> &'static str {
    static S: OnceLock<String> = OnceLock::new();
    S.get_or_init(|| {
        let v = ste::Vocabulary::app();
        let mut s = String::from(include_str!("help/prompt.md"));
        s.push_str("\n# Vocabulary: UI names as the app shows them\n\nEnglish: ");
        s.push_str(&v.labels(ste::Lang::En).join(" | "));
        s.push_str("\n\nIndonesian: ");
        s.push_str(&v.labels(ste::Lang::Id).join(" | "));
        s.push_str("\n\n# User guide\n");
        for (path, text) in GUIDE {
            s.push_str(&format!(
                "\n<page path=\"{path}\">\n{}\n</page>\n",
                text.trim()
            ));
        }
        s
    })
}

/// What the assistant may know and propose for one question, copied on the core thread.
#[derive(Clone)]
pub struct World {
    pub api: Option<api::Api>,
    pub docs: api::Library,
    pub facts: Facts,
    pub timers: Vec<(String, f64, bool)>,
    pub stage_message: Option<String>,
    pub props: Vec<String>,
    pub playlist: Option<String>,
    pub live_item: Option<usize>,
    /// The live presentation's slides in playing order: id, the first text box (index, text).
    pub slides: Vec<(String, Option<(u32, String)>)>,
    /// Held spelling suggestions in the live presentation.
    pub suggestions: Vec<pb::Correction>,
    /// The stored settings, for a settings change.
    pub settings: pb::Settings,
}

/// The assistant on the core thread: the rate limit, then a thread per question.
pub struct Assistant {
    url: String,
    key: Arc<dyn Fn() -> Option<String> + Send + Sync>,
    asked: VecDeque<Instant>,
}

impl Default for Assistant {
    fn default() -> Self {
        // MYPRESENTER_HELP_URL points the core at a fake model server in tests
        let url = std::env::var("MYPRESENTER_HELP_URL").unwrap_or_else(|_| API_URL.to_owned());
        Assistant::new(&url, Arc::new(crate::secrets::anthropic_key))
    }
}

impl Assistant {
    pub fn new(url: &str, key: Arc<dyn Fn() -> Option<String> + Send + Sync>) -> Self {
        Assistant {
            url: url.to_owned(),
            key,
            asked: VecDeque::new(),
        }
    }

    /// Takes the question and answers on its own thread; returns at once. A question over the rate
    /// limit is answered at once with RATE_LIMITED.
    pub fn ask(
        &mut self,
        ask: pb::AskHelp,
        answers: api::HelpAnswers,
        world: World,
    ) -> Option<std::thread::JoinHandle<()>> {
        let now = Instant::now();
        while self
            .asked
            .front()
            .is_some_and(|t| now.duration_since(*t) > Duration::from_secs(60))
        {
            self.asked.pop_front();
        }
        if self.asked.len() >= PER_MINUTE {
            answers.send(pb::HelpAnswer {
                ask_id: ask.ask_id,
                done: true,
                problem: P::RateLimited as i32,
                ..Default::default()
            });
            return None;
        }
        self.asked.push_back(now);
        let (url, key) = (self.url.clone(), self.key.clone());
        Some(std::thread::spawn(move || {
            crate::system::awaited_thread();
            run(&url, key(), ask, answers, &world)
        }))
    }
}

fn run(url: &str, key: Option<String>, ask: pb::AskHelp, answers: api::HelpAnswers, w: &World) {
    let started = Instant::now();
    let id = ask.ask_id;
    let finish = |problem: P, proposal: Option<pb::HelpProposal>, usage: Option<pb::HelpUsage>| {
        answers.send(pb::HelpAnswer {
            ask_id: id,
            done: true,
            problem: problem as i32,
            proposal,
            usage,
            ..Default::default()
        });
    };
    let Some(key) = key else {
        return finish(P::NoKey, None, None);
    };
    let ui = if ask.language == "id" {
        ste::Lang::Id
    } else {
        ste::Lang::En
    };
    let lang = ste::detect(&ask.question, ui);
    let mut messages: Vec<Value> = Vec::new();
    for t in &ask.history {
        let role = if t.assistant { "assistant" } else { "user" };
        if messages.is_empty() && t.assistant {
            continue; // a conversation starts with the operator
        }
        match messages.last_mut() {
            Some(last) if last["role"] == role => {
                let joined = format!("{}\n\n{}", last["content"].as_str().unwrap_or(""), t.text);
                last["content"] = json!(joined);
            }
            _ => messages.push(json!({"role": role, "content": t.text})),
        }
    }
    let language = match lang {
        ste::Lang::En => "English",
        ste::Lang::Id => "Indonesian",
    };
    let symptom = if ask.symptom.is_empty() {
        String::new()
    } else {
        format!("\nEmergency symptom: {}\n", ask.symptom)
    };
    let question = format!(
        "<context>\n{}</context>\n{symptom}\nAnswer in {language}.\n\n{}",
        context(w, &ask),
        ask.question
    );
    match messages.last_mut() {
        Some(last) if last["role"] == "user" => {
            let joined = format!("{}\n\n{question}", last["content"].as_str().unwrap_or(""));
            last["content"] = json!(joined);
        }
        _ => messages.push(json!({"role": "user", "content": question})),
    }

    let mut text = String::new();
    let mut usage = claude::Usage::default();
    let mut first: Option<Instant> = None;
    let mut actions: Vec<pb::HelpAction> = Vec::new();
    let mut rounds = 0;
    let fail = |e: claude::Failure| match e {
        claude::Failure::Offline(_) => P::Offline,
        claude::Failure::Status(401 | 403, _) => P::KeyRejected,
        claude::Failure::Status(429 | 529, _) => P::Busy,
        claude::Failure::Status(_, m) | claude::Failure::Stream(m) => {
            eprintln!("help: {m}");
            P::Failed
        }
    };
    for _ in 0..ROUNDS {
        rounds += 1;
        let body = request(&messages, true);
        let reply = match claude::stream(url, &key, &body, &mut |t| {
            text.push_str(t);
            answers.send(pb::HelpAnswer {
                ask_id: id,
                text: t.to_owned(),
                ..Default::default()
            });
        }) {
            Ok(r) => r,
            Err(e) => return finish(fail(e), None, None),
        };
        usage.add(reply.usage);
        if first.is_none() {
            first = reply.first_text;
        }
        let calls: Vec<&Value> = reply
            .content
            .iter()
            .filter(|b| b["type"] == "tool_use")
            .collect();
        if reply.stop_reason != "tool_use" || calls.is_empty() {
            break;
        }
        let mut results = Vec::new();
        let mut more = false;
        for call in calls {
            let name = call["name"].as_str().unwrap_or("");
            let (content, error) = if name == "find_presentations" {
                more = true;
                (find(w, &call["input"]), false)
            } else if PROPOSALS.iter().any(|(n, _, _)| *n == name) {
                match propose(w, name, &call["input"]) {
                    Ok(a) => {
                        actions.push(a);
                        (
                            "Shown to the operator for approval. Nothing has changed yet."
                                .to_owned(),
                            false,
                        )
                    }
                    Err(e) => {
                        more = true;
                        (e, true)
                    }
                }
            } else {
                more = true;
                eprintln!("help: refused the tool call \"{name}\": not on the list");
                (
                    format!(
                        "There is no tool \"{name}\". Explain the steps to the operator instead."
                    ),
                    true,
                )
            };
            results.push(json!({"type": "tool_result", "tool_use_id": call["id"], "content": content, "is_error": error}));
        }
        if !more {
            break;
        }
        if !text.is_empty() && !text.ends_with('\n') {
            text.push_str("\n\n");
            answers.send(pb::HelpAnswer {
                ask_id: id,
                text: "\n\n".into(),
                ..Default::default()
            });
        }
        messages.push(json!({"role": "assistant", "content": reply.content}));
        messages.push(json!({"role": "user", "content": results}));
    }

    // The writing rules: an answer that breaks one is written again, once.
    let mut rewritten = false;
    if !text.trim().is_empty() {
        let lang = ste::detect(&text, lang);
        let issues = ste::check(&text, lang, ste::Vocabulary::app());
        if !issues.is_empty() {
            rewritten = true;
            answers.send(pb::HelpAnswer {
                ask_id: id,
                restart: true,
                ..Default::default()
            });
            let list: Vec<String> = issues.iter().map(|i| format!("- {i}")).collect();
            let ask_again = format!(
                "Rewrite this answer so that it follows the writing rules. Keep its facts, its steps and its language ({language}). Fix these issues:\n{}\n\nReply with the rewritten answer only.\n\n<answer>\n{}\n</answer>",
                list.join("\n"),
                text.trim()
            );
            let body = request(&[json!({"role": "user", "content": ask_again})], false);
            let mut again = String::new();
            rounds += 1;
            match claude::stream(url, &key, &body, &mut |t| {
                again.push_str(t);
                answers.send(pb::HelpAnswer {
                    ask_id: id,
                    text: t.to_owned(),
                    ..Default::default()
                });
            }) {
                Ok(r) => usage.add(r.usage),
                Err(e) => return finish(fail(e), None, None),
            }
        }
    }
    let ms = |t: Option<Instant>| t.map_or(0, |t| t.duration_since(started).as_millis() as u32);
    let report = pb::HelpUsage {
        first_text_ms: ms(first),
        total_ms: started.elapsed().as_millis() as u32,
        input_tokens: usage.input,
        cache_read_tokens: usage.cache_read,
        cache_write_tokens: usage.cache_write,
        output_tokens: usage.output,
        cost_usd: usage.cost(),
        rounds,
        rewritten,
    };
    let proposal = (!actions.is_empty()).then(|| pb::HelpProposal {
        id: api::new_id(),
        actions,
    });
    finish(P::None, proposal, Some(report));
}

/// The request body for `messages`: cached system prompt and tools, quick thinking.
fn request(messages: &[Value], tools: bool) -> Value {
    let mut body = json!({
        "model": MODEL,
        "max_tokens": 8000,
        "system": [{"type": "text", "text": system_prompt(), "cache_control": {"type": "ephemeral"}}],
        "tools": tool_definitions(),
        "messages": messages,
        "thinking": {"type": "adaptive"},
        "output_config": {"effort": "low"},
        "fallbacks": "default",
    });
    if !tools {
        // the same tools keep the cached prefix; the model is told not to use them
        body["tool_choice"] = json!({"type": "none"});
    }
    body
}

/// The proposal tools: name, description, input properties (every one required).
const PROPOSALS: &[(&str, &str, &[(&str, &str, &str)])] = &[
    (
        "set_display_preset",
        "Propose to change the display preset now: it sets Layar jemaat, Broadcast and Layar stage together.",
        &[(
            "preset",
            "string",
            "the display preset's name, from the context",
        )],
    ),
    (
        "set_stage_layout",
        "Propose to change what a stage screen shows now.",
        &[
            ("screen", "string", "the stage screen's name"),
            ("layout", "string", "the stage layout's name"),
        ],
    ),
    (
        "add_scripture",
        "Propose to put a Bible passage in the rundown after the live item, as next. It does not show it.",
        &[(
            "reference",
            "string",
            "the passage as operators type it, for example Yoh 3:16-18",
        )],
    ),
    (
        "add_to_rundown",
        "Propose to add a presentation to the selected rundown, as the rundown's own item.",
        &[
            ("presentation_id", "string", "from find_presentations"),
            (
                "position",
                "integer",
                "1-based position it takes in the rundown's numbering; 0 puts it after the live item",
            ),
        ],
    ),
    (
        "move_rundown_item",
        "Propose to move one of the rundown's own items. Items marked from template change only in the template.",
        &[
            ("from", "integer", "1-based position now"),
            ("to", "integer", "1-based position after the move"),
        ],
    ),
    (
        "remove_rundown_item",
        "Propose to remove one of the rundown's own items. An item on air stays on the screens until the operator moves on.",
        &[("position", "integer", "1-based position")],
    ),
    (
        "accept_spelling",
        "Propose to accept a held spelling suggestion of the presentation on air.",
        &[("suggestion", "integer", "its number in the context")],
    ),
    (
        "reject_spelling",
        "Propose to keep the text as typed for a held spelling suggestion.",
        &[("suggestion", "integer", "its number in the context")],
    ),
    (
        "set_slide_text",
        "Propose new text for a slide of the presentation on air (the spelling rules still apply).",
        &[
            ("slide", "integer", "the slide number in the context"),
            (
                "text",
                "string",
                "the whole new text of the slide; a line break per line",
            ),
        ],
    ),
    (
        "change_setting",
        "Propose to change a setting of this computer.",
        &[
            (
                "setting",
                "string",
                "one of audio_gain_db, audio_delay_ms, audio_output, audio_ndi",
            ),
            ("value", "string", "the new value"),
        ],
    ),
    (
        "start_timer",
        "Propose to start a timer.",
        &[("timer", "string", "the timer's name")],
    ),
    (
        "reset_timer",
        "Propose to reset a timer to its full length.",
        &[("timer", "string", "the timer's name")],
    ),
    (
        "stage_message",
        "Propose to show a message on the stage screen now.",
        &[("text", "string", "the message, about 40 characters")],
    ),
];

fn tool_definitions() -> Value {
    let schema = |props: &[(&str, &str, &str)]| {
        let p: serde_json::Map<String, Value> = props
            .iter()
            .map(|(n, t, d)| (n.to_string(), json!({"type": t, "description": d})))
            .collect();
        json!({"type": "object", "properties": p, "required": props.iter().map(|p| p.0).collect::<Vec<_>>(), "additionalProperties": false})
    };
    let mut tools: Vec<Value> = vec![json!({
        "name": "find_presentations",
        "description": "Search the library by title or lyric line. Read only: it changes nothing.",
        "input_schema": schema(&[("query", "string", "words from the title or a line")]),
    })];
    tools.extend(PROPOSALS.iter().map(|(n, d, props)| json!({"name": n, "description": format!("{d} Shown to the operator, who must approve it."), "input_schema": schema(props)})));
    json!(tools)
}

fn find(w: &World, input: &Value) -> String {
    let q = pb::SearchLibrary {
        query: input["query"].as_str().unwrap_or("").to_owned(),
        library: String::new(),
        limit: 10,
    };
    let hits = api::search::Index::default().search(&w.docs, &q);
    if hits.hits.is_empty() {
        return "No presentation matches.".into();
    }
    hits.hits
        .iter()
        .map(|h| format!("{} | {} | {} | {}", h.id, h.name, h.library, h.line))
        .collect::<Vec<_>>()
        .join("\n")
}

fn same(a: &str, b: &str) -> bool {
    a.trim().eq_ignore_ascii_case(b.trim())
}

fn live_cmd(cmd: pb::live_command::Cmd) -> Option<pb::LiveCommand> {
    Some(pb::LiveCommand { expected: None, cmd: Some(cmd) })
}

/// Checks a proposal tool call against the library and the show and makes its action, or says what
/// is wrong (the model gets it as a tool error).
fn propose(w: &World, name: &str, input: &Value) -> Result<pb::HelpAction, String> {
    let s = |k: &str| {
        input[k]
            .as_str()
            .map(str::trim)
            .filter(|v| !v.is_empty())
            .ok_or_else(|| format!("{k} is missing"))
    };
    let n = |k: &str| {
        input[k]
            .as_i64()
            .or_else(|| input[k].as_str().and_then(|v| v.trim().parse().ok()))
            .ok_or_else(|| format!("{k} is missing"))
    };
    let mut a = pb::HelpAction::default();
    let f = &w.facts;
    let rundown = || -> Result<pb::Rundown, String> {
        let id = w.playlist.as_deref().ok_or("no rundown is selected")?;
        let e = w.docs.rundown(id).ok_or("no rundown is selected")?;
        Ok(w.docs.rundown_pb(e))
    };
    let edit_rundown = |r: pb::Rundown| pb::EditRundown {
        id: r.id.clone(),
        base_revision: r.revision,
        change: Some(pb::edit_rundown::Change::Replace(r)),
        ..Default::default()
    };
    match name {
        "set_display_preset" => {
            let preset = s("preset")?;
            let l = f
                .looks
                .iter()
                .find(|l| same(&l.name, preset))
                .ok_or_else(|| format!("there is no display preset \"{preset}\""))?;
            if f.look.as_deref() == Some(l.name.as_str()) {
                return Err(format!(
                    "\"{}\" is already the display preset on air: nothing would change",
                    l.name
                ));
            }
            a.kind = K::SetDisplayPreset as i32;
            a.name = l.name.clone();
            a.live = true;
            a.live_command = live_cmd(pb::live_command::Cmd::SetDisplayPreset(l.name.clone()));
        }
        "set_stage_layout" => {
            let (screen, layout) = (s("screen")?, s("layout")?);
            let stages: Vec<_> = f.screens.iter().filter(|x| x.stage).collect();
            let st = stages
                .iter()
                .find(|x| same(&x.name, screen) || x.id == screen)
                .or(if stages.len() == 1 {
                    stages.first()
                } else {
                    None
                })
                .ok_or_else(|| format!("there is no stage screen \"{screen}\""))?;
            let (l, _) = f
                .layouts
                .iter()
                .find(|(n, _)| same(n, layout))
                .ok_or_else(|| format!("there is no stage layout \"{layout}\""))?;
            a.kind = K::SetStageLayout as i32;
            a.name = l.clone();
            a.target = st.name.clone();
            a.live = true;
            a.live_command = live_cmd(pb::live_command::Cmd::SetStageLayout(pb::SetStageLayout {
                screen_id: st.id.clone(),
                name: l.clone(),
            }));
        }
        "add_scripture" => {
            let reference = s("reference")?;
            rundown()?;
            let label = match &w.api {
                Some(api) => {
                    api.lookup_scripture(&api.first_bible(), reference)
                        .map_err(|e| format!("{reference}: {}", e.message))?
                        .label
                }
                None => reference.to_owned(),
            };
            a.kind = K::AddScripture as i32;
            a.name = label;
            a.scripture = reference.to_owned();
        }
        "add_to_rundown" => {
            let pid = s("presentation_id")?;
            let p = w
                .docs
                .presentation(pid)
                .ok_or_else(|| format!("there is no presentation {pid}"))?;
            let mut r = rundown()?;
            let pos = n("position")?;
            let places = places(&r);
            let at = if pos <= 0 {
                w.live_item
                    .and_then(|i| places.get(i))
                    .map(|&(s, i)| (s, i + 1))
            } else {
                places.get(pos as usize - 1).copied()
            };
            let (s, i) = match at {
                Some(at) => at,
                None => {
                    let s = r
                        .segments
                        .len()
                        .checked_sub(1)
                        .ok_or("the rundown has no segment")?;
                    (s, r.segments[s].items.len())
                }
            };
            let items = &mut r.segments[s].items;
            if i > 0 && i < items.len() && locked(&items[i - 1]) && locked(&items[i]) {
                return Err("that place is inside the template's items: choose a place before or after them".into());
            }
            items.insert(
                i,
                pb::Item {
                    kind: Some(pb::item::Kind::Presentation(pb::PresentationItem {
                        name: p.doc.name.clone(),
                        presentation_id: Some(pid.to_owned()),
                        ..Default::default()
                    })),
                    ..Default::default()
                },
            );
            a.kind = K::AddItem as i32;
            a.name = p.doc.name.clone();
            a.target = r.name.clone();
            a.position = places
                .iter()
                .position(|&x| x == (s, i))
                .unwrap_or(places.len()) as u32
                + 1;
            a.edit_rundown = Some(edit_rundown(r));
        }
        "move_rundown_item" | "remove_rundown_item" => {
            let mut r = rundown()?;
            let places = places(&r);
            let pos = n(if name == "remove_rundown_item" {
                "position"
            } else {
                "from"
            })?;
            let &(s, i) = (pos >= 1)
                .then(|| places.get(pos as usize - 1))
                .flatten()
                .ok_or_else(|| format!("the rundown has {} items", places.len()))?;
            if locked(&r.segments[s].items[i]) {
                return Err(
                    "this item comes from the template: it changes only in the template".into(),
                );
            }
            let item = r.segments[s].items.remove(i);
            a.name = item_name_pb(&item);
            a.target = r.name.clone();
            if name == "remove_rundown_item" {
                a.kind = K::RemoveItem as i32;
                a.position = pos as u32;
                a.destructive = true;
            } else {
                let to = n("to")?;
                let rest = self::places(&r);
                if to < 1 || to as usize > places.len() || to == pos {
                    return Err(format!(
                        "positions must be different and between 1 and {}",
                        places.len()
                    ));
                }
                let (s, i) = rest.get(to as usize - 1).copied().unwrap_or_else(|| {
                    let s = r.segments.len() - 1;
                    (s, r.segments[s].items.len())
                });
                let items = &mut r.segments[s].items;
                if i > 0 && i < items.len() && locked(&items[i - 1]) && locked(&items[i]) {
                    return Err("that place is inside the template's items: choose a place before or after them".into());
                }
                items.insert(i, item);
                a.kind = K::MoveItem as i32;
                a.position = to as u32;
            }
            a.edit_rundown = Some(edit_rundown(r));
        }
        "accept_spelling" | "reject_spelling" => {
            let i = n("suggestion")?;
            let c = (i >= 1)
                .then(|| w.suggestions.get(i as usize - 1))
                .flatten()
                .ok_or("there is no such suggestion")?;
            let on = f.on_air.as_ref().ok_or("nothing is on air")?;
            let entry = w
                .docs
                .presentation(&on.presentation_id)
                .ok_or("the presentation is not in the library")?;
            let accept = name == "accept_spelling";
            a.kind = if accept {
                K::AcceptSpelling
            } else {
                K::RejectSpelling
            } as i32;
            a.name = on.name.clone();
            a.target = c.before.clone();
            a.text = c.after.clone();
            a.live = accept
                && !on.cleared
                && w.slides
                    .get(on.index)
                    .is_some_and(|(sid, _)| *sid == c.slide_id);
            let op = if accept {
                pb::presentation_op::Op::ApplySuggestion(c.clone())
            } else {
                pb::presentation_op::Op::RejectSuggestion(c.clone())
            };
            a.edit_presentation = Some(pb::EditPresentation {
                id: on.presentation_id.clone(),
                base_revision: entry.revision,
                ops: vec![pb::PresentationOp { op: Some(op) }],
                ..Default::default()
            });
        }
        "set_slide_text" => {
            let i = n("slide")?;
            let text = input["text"]
                .as_str()
                .ok_or("text is missing")?
                .trim_end()
                .to_owned();
            let on = f.on_air.as_ref().ok_or("nothing is on air")?;
            let (sid, box_) = (i >= 1)
                .then(|| w.slides.get(i as usize - 1))
                .flatten()
                .ok_or("there is no such slide in the presentation on air")?;
            let (element, before) = box_.clone().ok_or("this slide has no text box")?;
            let entry = w
                .docs
                .presentation(&on.presentation_id)
                .ok_or("the presentation is not in the library")?;
            a.kind = K::SetText as i32;
            a.name = on.name.clone();
            a.position = i as u32;
            a.target = before;
            a.live = !on.cleared && on.index + 1 == i as usize;
            a.text = text.clone();
            let op = pb::presentation_op::Op::SetSlideText(pb::SlideText {
                slide_id: sid.clone(),
                element,
                text,
            });
            a.edit_presentation = Some(pb::EditPresentation {
                id: on.presentation_id.clone(),
                base_revision: entry.revision,
                ops: vec![pb::PresentationOp { op: Some(op) }],
                ..Default::default()
            });
        }
        "change_setting" => {
            a = setting_action(&w.settings, s("setting")?, s("value")?)?;
        }
        "start_timer" | "reset_timer" => {
            let t = s("timer")?;
            let (timer, _, _) = w
                .timers
                .iter()
                .find(|(n, _, _)| same(n, t))
                .ok_or_else(|| format!("there is no timer \"{t}\""))?;
            let start = name == "start_timer";
            a.kind = if start { K::StartTimer } else { K::ResetTimer } as i32;
            a.name = timer.clone();
            a.live = true;
            let op = if start {
                pb::TimerOp::Start
            } else {
                pb::TimerOp::Reset
            };
            a.live_command = live_cmd(pb::live_command::Cmd::Timer(pb::TimerCommand {
                name: timer.clone(),
                op: op as i32,
                seconds: 0.0,
            }));
        }
        "stage_message" => {
            let text = s("text")?;
            if text.chars().count() > 100 {
                return Err("a stage message has about 40 characters; this one is over 100".into());
            }
            a.kind = K::StageMessage as i32;
            a.text = text.to_owned();
            a.live = true;
            a.live_command = live_cmd(pb::live_command::Cmd::StageMessage(pb::StageMessage {
                text: Some(text.to_owned()),
            }));
        }
        _ => return Err(format!("there is no tool \"{name}\"")),
    }
    Ok(a)
}

/// One setting changed in the stored settings, checked as SetSettings checks it.
pub fn setting_action(
    stored: &pb::Settings,
    setting: &str,
    value: &str,
) -> Result<pb::HelpAction, String> {
    let mut next = stored.clone();
    let audio = next.audio.get_or_insert_with(Default::default);
    let mut a = pb::HelpAction {
        kind: K::SetSetting as i32,
        name: setting.to_owned(),
        text: value.to_owned(),
        live: true,
        ..Default::default()
    };
    let number = |lo: f64, hi: f64, unit: &str| {
        value
            .strip_suffix(unit)
            .unwrap_or(value)
            .trim()
            .replace(',', ".")
            .parse::<f64>()
            .ok()
            .filter(|v| (lo..=hi).contains(v))
            .ok_or_else(|| format!("{setting} takes a number from {lo} to {hi}"))
    };
    match setting {
        "audio_gain_db" => {
            a.target = format!("{}", audio.gain_db);
            audio.gain_db = number(-60.0, 12.0, "dB")? as f32;
        }
        "audio_delay_ms" => {
            a.target = format!("{}", audio.delay_ms);
            audio.delay_ms = number(0.0, 2000.0, "ms")?;
        }
        "audio_output" => {
            a.target = audio.output.clone();
            audio.output = value.to_owned();
        }
        "audio_ndi" => {
            a.target = audio.ndi.to_string();
            audio.ndi = match value.to_ascii_lowercase().as_str() {
                "true" | "on" | "yes" | "1" => true,
                "false" | "off" | "no" | "0" => false,
                _ => return Err("audio_ndi takes on or off".into()),
            };
            a.text = audio.ndi.to_string(); // live like the others: NDI sound starts or stops at once
        }
        _ => {
            return Err(format!(
                "\"{setting}\" is not a setting the assistant may change"
            ));
        }
    }
    a.settings = Some(next);
    Ok(a)
}

/// A rundown's items in playing order, as (segment, index in it).
fn places(r: &pb::Rundown) -> Vec<(usize, usize)> {
    r.segments
        .iter()
        .enumerate()
        .flat_map(|(s, seg)| (0..seg.items.len()).map(move |i| (s, i)))
        .collect()
}

/// From the template: locked in the rundown.
fn locked(i: &pb::Item) -> bool {
    i.level == pb::ItemLevel::Template as i32
}

fn item_name_pb(i: &pb::Item) -> String {
    use pb::item::Kind as I;
    match &i.kind {
        Some(I::Presentation(p)) => p.name.clone(),
        Some(I::Media(m)) => m.name.clone(),
        Some(I::Placeholder(n) | I::Cue(n) | I::StageNote(n) | I::Laptop(n)) => n.clone(),
        None => String::new(),
    }
}

/// The live context for one question, as plain lines.
pub fn context(w: &World, ask: &pb::AskHelp) -> String {
    let f = &w.facts;
    let mut c = String::new();
    let mut line = |s: String| {
        c.push_str(&s);
        c.push('\n');
    };
    line(format!(
        "Workspace: {}.",
        if ask.workspace.is_empty() {
            "show"
        } else {
            &ask.workspace
        }
    ));
    if !ask.status_line.is_empty() {
        line(format!("Status line: \"{}\"", ask.status_line));
    }
    match &f.on_air {
        Some(a) => {
            line(format!(
                "On air: \"{}\" ({}), slide {} of {}{}.",
                a.name,
                a.library,
                a.index + 1,
                a.slides,
                if a.cleared {
                    ", cleared (F2): the screens show no slide"
                } else {
                    ""
                }
            ));
            for (i, (_, b)) in w.slides.iter().enumerate() {
                let text = b
                    .as_ref()
                    .map_or("(no text)".to_owned(), |(_, t)| t.replace('\n', " / "));
                let mark = if i == a.index { " <- current" } else { "" };
                line(format!("  slide {}: {text}{mark}", i + 1));
            }
        }
        None => line("On air: nothing.".into()),
    }
    line(format!(
        "Look: {}. Looks: {}.",
        f.look.as_deref().unwrap_or("none"),
        f.looks
            .iter()
            .map(|l| l.name.as_str())
            .collect::<Vec<_>>()
            .join(", ")
    ));
    for s in f.screens.iter().filter(|s| s.stage && s.out) {
        line(format!(
            "Stage screen \"{}\" shows layout: {}.",
            s.name,
            s.layout.as_deref().unwrap_or("none")
        ));
    }
    line(format!(
        "Stage layouts: {}.",
        f.layouts
            .iter()
            .map(|(n, _)| n.as_str())
            .collect::<Vec<_>>()
            .join(", ")
    ));
    line(format!(
        "Stage message: {}.",
        w.stage_message
            .as_deref()
            .map_or("none".to_owned(), |m| format!("\"{m}\""))
    ));
    let timers: Vec<String> = w
        .timers
        .iter()
        .map(|(n, left, run)| format!("{n} {}{}", mmss(*left), if *run { " running" } else { "" }))
        .collect();
    line(format!("Timers: {}.", timers.join(", ")));
    if !w.props.is_empty() {
        line(format!("Props on air: {}.", w.props.join(", ")));
    }
    let sound = match (&f.audio, f.video_sound) {
        (Some(t), _) => format!("track \"{}\"", t.rsplit(['/', '\\']).next().unwrap_or(t)),
        (None, true) => "video sound".into(),
        (None, false) => "nothing".into(),
    };
    let device = if f.device.is_empty() {
        "none set up".to_owned()
    } else {
        format!(
            "\"{}\" {}",
            f.device,
            if f.device_open {
                "connected"
            } else {
                "NOT connected"
            }
        )
    };
    line(format!(
        "Sound on air: {sound}. Audio device: {device}. Output level: {} dB.",
        f.gain_db
    ));
    for s in f.screens.iter().filter(|s| s.out) {
        let r = match s.receivers {
            Some(0) => ", NO receiver".to_owned(),
            Some(n) => format!(", {n} receiver(s)"),
            None => String::new(),
        };
        line(format!(
            "Screen \"{}\": {}{r}.",
            s.name,
            if s.ndi { "NDI" } else { "display" }
        ));
    }
    if let Some(e) = w.playlist.as_deref().and_then(|id| w.docs.rundown(id)) {
        let r = w.docs.rundown_pb(e);
        let run = r.progress.as_ref().map_or(1, |p| p.run);
        line(format!(
            "Rundown \"{}\" {}, service {run} today:",
            r.name, r.date
        ));
        let mut n = 0;
        for s in &r.segments {
            line(format!("  Segment \"{}\":", s.name));
            for it in &s.items {
                let mut marks = String::new();
                if matches!(it.kind, Some(pb::item::Kind::StageNote(_))) {
                    marks.push_str(" (stage note)");
                }
                if locked(it) {
                    marks.push_str(" (from template)");
                }
                if w.live_item == Some(n) {
                    marks.push_str(" <- LIVE");
                }
                n += 1;
                line(format!("    {n}. {}{marks}", item_name_pb(it)));
            }
        }
    } else {
        line("Rundown: none selected.".into());
    }
    if !w.suggestions.is_empty() {
        line("Held spelling suggestions in the presentation on air:".into());
        for (i, s) in w.suggestions.iter().enumerate() {
            let slide = w
                .slides
                .iter()
                .position(|(id, _)| *id == s.slide_id)
                .map_or(0, |p| p + 1);
            line(format!(
                "  {}. slide {slide}: \"{}\" to \"{}\"",
                i + 1,
                s.before,
                s.after
            ));
        }
    }
    c
}

fn mmss(s: f64) -> String {
    let t = s.abs().round() as i64;
    format!(
        "{}{:02}:{:02}",
        if s < 0.0 { "+" } else { "" },
        t / 60,
        t % 60
    )
}

/// The facts the checks and the assistant read, from the core's state.
pub fn facts(
    cue: &crate::cue::Cue,
    lib: &engine::model::Library,
    outputs: &[pb::OutputState],
    settings: &crate::settings::Settings,
    device_open: bool,
    video_sound: bool,
    now: f64,
) -> Facts {
    let t = cue.telemetry(now);
    let show = &cue.show;
    let loaded = !show.presentation.id.is_empty() && show.len() > 0;
    let first_line = |i: usize| {
        show.slide_at(i)
            .and_then(|s| {
                s.elements.iter().find_map(|e| match e {
                    engine::model::Element::Text(b) if !b.text.trim().is_empty() => {
                        Some(b.text.lines().next().unwrap_or("").to_owned())
                    }
                    _ => None,
                })
            })
            .unwrap_or_default()
    };
    // what Auto would show now: the slides' own looks and layouts, else the choice per kind
    let auto = show.without_picks(now);
    Facts {
        on_air: loaded.then(|| diagnose::OnAir {
            presentation_id: show.presentation.id.clone(),
            name: show.presentation.name.clone(),
            library: show.presentation.library.clone(),
            index: show.index,
            previous: cue.previous_page(),
            slides: show.len(),
            item: t.playlist_item.map(|i| i as u32),
            cleared: show.cleared,
            first_line: first_line(show.index),
        }),
        look: t.look.clone(),
        looks: lib
            .looks
            .iter()
            .map(|l| diagnose::LookFacts {
                name: l.name.clone(),
                hides: l
                    .screens
                    .iter()
                    .filter(|s| !s.foreground)
                    .map(|s| s.screen_id.clone())
                    .collect(),
            })
            .collect(),
        expected_look: auto.look_name(),
        look_picked: show.look_picked(),
        screens: lib
            .screens
            .iter()
            .map(|s| {
                let o = outputs.iter().find(|o| o.screen_id == s.id);
                diagnose::ScreenFacts {
                    id: s.id.clone(),
                    name: s.name.clone(),
                    stage: s.stage,
                    ndi: s.output.starts_with("ndi:"),
                    out: s.output != "none",
                    receivers: o.map(|o| o.receivers),
                    layout: t
                        .stage_layouts
                        .iter()
                        .find(|l| l.0 == s.id)
                        .map(|l| l.1.clone()),
                    start_layout: s.stage_layout.clone(),
                    auto_layout: auto.stage_layouts().get(&s.id).cloned(),
                    picked: show.stage_picked(&s.id),
                }
            })
            .collect(),
        layouts: lib
            .stage_layouts
            .iter()
            .map(|l| (l.name.clone(), l.elements.len()))
            .collect(),
        audio: t.audio.clone(),
        video_sound,
        device: settings.audio.output.clone(),
        device_open,
        gain_db: settings.audio.gain_db,
        undo_audio: cue.undo_top().and_then(|l| l.audio().map(str::to_owned)),
        undo_look: cue
            .undo_top()
            .and_then(|l| l.look_name().map(str::to_owned)),
    }
}

/// Everything else the assistant reads, on top of the facts.
pub fn world(
    cue: &crate::cue::Cue,
    lib: &engine::model::Library,
    docs: &api::Library,
    facts: Facts,
    api: Option<&api::Api>,
    settings: pb::Settings,
    now: f64,
) -> World {
    let t = cue.telemetry(now);
    // every timer of the library, with its state when it ran
    let timers = lib
        .timers
        .iter()
        .map(|x| {
            t.timers
                .iter()
                .find(|(n, _, _)| *n == x.name)
                .cloned()
                .unwrap_or((x.name.clone(), x.countdown_seconds.unwrap_or(0.0), false))
        })
        .collect();
    let show = &cue.show;
    let slides = (0..show.len())
        .filter_map(|i| show.slide_at(i))
        .map(|s| {
            let text = s.elements.iter().enumerate().find_map(|(i, e)| match e {
                engine::model::Element::Text(b) if !b.text.trim().is_empty() => {
                    Some((i as u32, b.text.clone()))
                }
                _ => None,
            });
            (s.id.clone(), text)
        })
        .collect();
    let suggestions = match (api, &facts.on_air) {
        (Some(api), Some(on)) => api.suggestions(docs, &on.presentation_id),
        _ => Vec::new(),
    };
    World {
        api: api.cloned(),
        docs: docs.clone(),
        facts,
        timers,
        stage_message: t.stage_message.clone(),
        props: t.props.clone(),
        playlist: t.playlist.clone(),
        live_item: t.playlist_item,
        slides,
        suggestions,
        settings,
    }
}

/// The emergency checks, with a settings fix made whole from the stored settings.
pub fn diagnose(symptom: pb::HelpSymptom, facts: &Facts, stored: &pb::Settings) -> pb::Diagnosis {
    let mut causes = diagnose::diagnose(symptom, facts);
    for a in causes
        .iter_mut()
        .filter_map(|c| c.fix.as_mut())
        .flat_map(|f| f.actions.iter_mut())
    {
        if a.kind == K::SetSetting as i32
            && a.settings.is_none()
            && let Ok(full) = setting_action(stored, &a.name, &a.text)
        {
            a.settings = full.settings;
        }
    }
    pb::Diagnosis { causes }
}

#[cfg(test)]
mod tests;
