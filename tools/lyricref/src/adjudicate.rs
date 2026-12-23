//! The adjudicator: Claude decides the items the references and the house rules leave open, at
//! prep time. It sees only a packet: the presentation's text (all of it, owner 2026-12-11), the reference
//! excerpts with their source, and per item the rule that raised it, our words and the proposal.
//! It answers accept (apply the proposal) or reject (keep ours) with a confidence and a reason.
//!
//! Raw HTTP: there is no official Anthropic SDK for Rust. The key comes from the host (the core reads
//! Windows Credential Manager, `use_key`) or ANTHROPIC_API_KEY, and only ever goes into the request
//! header; nothing here logs it.

use engine::model::{Element, Presentation};
use engine::spelling::net::{Adjudicator, Decision, Held, Verdict};
use serde_json::{Value, json};
use std::time::{Duration, Instant};

pub const SYSTEM: &str = "You check the lyrics of an Indonesian church's worship songs before they are shown on screen. \
Each item is a place where our text may be wrong: a published reference reads it differently, or a house spelling \
rule proposes a change. Decide per item: accept (use the proposal) or reject (keep our words).

How to decide, in this order:
1. A published reference (a hymnal such as KJ, PKJ, NKB, KPPK, or the publisher's lyrics) decides wording, \
spelling and pronouns. Exception: when the church's text is clearly its own version of the song (its own \
translation, a kids' version, an artist's arrangement, different verses), keep the church's words for its own parts.
2. Community lyric sites (LRCLIB, lyric blogs) are evidence, not authority. They contain typos, and many write \
every pronoun in lowercase. Weigh how many independent references agree and whether the reading makes sense.
3. Without a usable reference, follow the house rules and standard Indonesian (KBBI, EYD).

House rules:
- God's pronouns are capitalised and joined with a hyphen: kasih-Mu, kuasa-Nya, nama-Mu. Lowercase -mu/-nya/-ku \
means a person. Read the whole stanza to see who is addressed: Kau/Engkau/-Mu = God addressed, Dia/-Nya = God \
spoken of, aku/-ku = the singer.
- -nya on segala, s'lama, tara, semua, ketiga is normally no pronoun (segalanya), unless a published reference \
capitalises it.
- Prefix di- is joined to a verb (disiksa, dipuji, disalibkan); the preposition di stands apart before a place or \
time (di salib, di sini). A word that is both a noun and a verb root (siksa, salib) takes the reading the sentence needs.
- Elisions are the church's style and count as the same word: s'mua = semua, t'lah = telah, 'ku = aku.
- Spacing variants are no errors: ku datang = kudatang. Repeats, sung syllables (oh, wo-oh), extra or missing \
lines are arrangement choices: keep ours.
- KBBI spelling outside scripture (surga, napas, takhta, mukjizat) unless the song's published reference spells \
it otherwise (sorga in a hymnal stays sorga).

Answer every item id once, in this order of fields: reason (one short line in English), decision (accept or \
reject), confidence (0 to 1, how sure you are), meaning (true when accepting changes who is meant or what is said: \
ku/Mu/Nya, Kau/Dia, another word; false for spelling or style).";

fn schema() -> Value {
    json!({
        "type": "object",
        "properties": {"verdicts": {"type": "array", "items": {
            "type": "object",
            // the reason first: the decision follows from it (and models write it in this order)
            "properties": {
                "id": {"type": "string"},
                "reason": {"type": "string"},
                "decision": {"type": "string", "enum": ["accept", "reject"]},
                "confidence": {"type": "number"},
                "meaning": {"type": "boolean"}
            },
            "required": ["id", "reason", "decision", "confidence", "meaning"],
            "additionalProperties": false
        }}},
        "required": ["verdicts"],
        "additionalProperties": false
    })
}

static KEY: std::sync::OnceLock<String> = std::sync::OnceLock::new();

/// The key the host program found (the core reads it with core::secrets::anthropic_key: Windows
/// Credential Manager on the church PC). Set once; later calls change nothing.
pub fn use_key(key: String) {
    let _ = KEY.set(key);
}

/// The Claude API key: the one the host set, else ANTHROPIC_API_KEY in this process's environment.
/// Never logged.
pub fn api_key() -> Option<String> {
    if let Some(k) = KEY.get() {
        return Some(k.clone());
    }
    std::env::var("ANTHROPIC_API_KEY")
        .ok()
        .map(|k| k.trim().to_owned())
        .filter(|k| !k.is_empty())
}

/// One Messages API request. The key goes only into the request header; errors never contain it.
pub fn post(body: &Value) -> Result<(Value, u128), String> {
    post_within(body, Duration::from_secs(300))
}

fn post_within(body: &Value, timeout: Duration) -> Result<(Value, u128), String> {
    let key = api_key()
        .ok_or("no API key (ANTHROPIC_API_KEY or the credential myPresenter/anthropic)")?;
    crate::sources::tls();
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_global(Some(timeout))
        .http_status_as_error(false)
        .build()
        .into();
    let t = Instant::now();
    let mut res = agent
        .post("https://api.anthropic.com/v1/messages")
        .header("x-api-key", &key)
        .header("anthropic-version", "2026-10-21")
        .header("content-type", "application/json")
        .send(body.to_string())
        .map_err(|e| format!("request failed: {e}"))?;
    let status = res.status();
    let text = res.body_mut().read_to_string().map_err(|e| e.to_string())?;
    let ms = t.elapsed().as_millis();
    if status != 200 {
        return Err(format!(
            "HTTP {status}: {}",
            text.chars().take(300).collect::<String>()
        ));
    }
    let v: Value = serde_json::from_str(&text).map_err(|e| e.to_string())?;
    Ok((v, ms))
}

/// Web search through the Claude API's server-side tool: runs `queries` and returns the result URLs
/// in order, with the usage (for the cost) and the time taken.
pub fn search(
    queries: &[String],
    model: &str,
    skip: &[&str],
) -> Result<(Vec<String>, Value, u128), String> {
    let blocked: Vec<String> = skip
        .iter()
        .map(|s| s.trim_end_matches('.').to_owned())
        .filter(|s| s.contains('.'))
        .collect();
    let body = json!({
        "model": model,
        "max_tokens": 2000,
        "system": "You run web searches for a church's lyric checker. Run each numbered query exactly as written with the web_search tool, one search per query, then reply with the single word: done.",
        "messages": [{"role": "user", "content": queries.iter().enumerate().map(|(i, q)| format!("{}. {q}", i + 1)).collect::<Vec<_>>().join("\n")}],
        "tools": [{
            "type": "web_search_20260318", "name": "web_search", "max_uses": queries.len(),
            // direct calls: the result URLs come back in the response, nothing is filtered by code
            "allowed_callers": ["direct"],
            "blocked_domains": blocked,
            "user_location": {"type": "approximate", "country": "ID", "timezone": "Asia/Jakarta"}
        }],
        "output_config": {"effort": "low"},
    });
    let (v, ms) = post(&body)?;
    let mut urls = Vec::new();
    for b in v["content"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|b| b["type"] == "web_search_tool_result")
    {
        for r in b["content"].as_array().into_iter().flatten() {
            if let Some(u) = r["url"].as_str() {
                urls.push(u.to_owned());
            }
        }
    }
    Ok((urls, v["usage"].clone(), ms))
}

/// One request: `packet` is {song, text, references, items}. Returns the verdicts with usage and
/// latency, or an error that never contains the key.
pub fn ask(packet: &Value, model: &str, effort: &str) -> Result<Value, String> {
    ask_within(packet, model, effort, Duration::from_secs(300), 16000)
}

pub fn ask_within(packet: &Value, model: &str, effort: &str, timeout: Duration, max_tokens: u32) -> Result<Value, String> {
    // Structured output (json_schema) on Sonnet. Opus 5.5 under the schema answered with one item and
    // a reason that swallowed the other fields (2026-12-11), so it gets the schema as text and the
    // answer is checked here instead.
    let constrained = match std::env::var("LYRICREF_SCHEMA").as_deref() {
        Ok("0") => false,
        Ok("1") => true,
        _ => !model.contains("opus"),
    };
    let system = if constrained {
        SYSTEM.to_owned()
    } else {
        format!(
            "{SYSTEM}\n\nReply with JSON only, no other text, matching this schema:\n{}",
            schema()
        )
    };
    let mut output = json!({"effort": effort});
    if constrained {
        output["format"] = json!({"type": "json_schema", "schema": schema()});
    }
    let body = json!({
        "model": model,
        "max_tokens": max_tokens,
        // the instructions are the same for every song: cached after the first call
        "system": [{"type": "text", "text": system, "cache_control": {"type": "ephemeral"}}],
        "messages": [{"role": "user", "content": packet.to_string()}],
        "output_config": output,
    });
    let (v, ms) = post_within(&body, timeout)?;
    if v["stop_reason"] == "refusal" || v["stop_reason"] == "max_tokens" {
        return Err(format!("stopped: {}", v["stop_reason"]));
    }
    let answer = v["content"]
        .as_array()
        .and_then(|c| c.iter().find(|b| b["type"] == "text"))
        .and_then(|b| b["text"].as_str())
        .ok_or("no text in the answer")?;
    let json_part = answer
        .find('{')
        .and_then(|a| answer.rfind('}').map(|b| &answer[a..=b]))
        .unwrap_or(answer);
    let verdicts: Value =
        serde_json::from_str(json_part).map_err(|e| format!("answer is no JSON: {e}"))?;
    let ok = |v: &Value| {
        v["id"].is_string()
            && v["decision"].is_string()
            && v["confidence"].is_number()
            && v["meaning"].is_boolean()
    };
    if !verdicts["verdicts"]
        .as_array()
        .is_some_and(|a| a.iter().all(ok))
    {
        return Err("answer does not match the schema".into());
    }
    Ok(
        json!({"model": v["model"], "verdicts": verdicts["verdicts"], "usage": v["usage"], "latency_ms": ms, "stop_reason": v["stop_reason"]}),
    )
}

/// The reference stage's open questions as adjudicator items (proposal: the reading most
/// references give), from the evidence of `compare::evidence`.
pub fn reference_packet(evidence: &Value) -> Value {
    let items: Vec<Value> = evidence["questions"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|q| {
            let readings = q["readings"].as_array().cloned().unwrap_or_default();
            let top = readings.iter().max_by_key(|r| r["references"].as_array().map_or(0, Vec::len)).cloned().unwrap_or(json!({}));
            json!({
                "id": q["id"], "rule": format!("reference: {}", q["trigger"].as_str().unwrap_or("")),
                "group": q["group"], "ours": q["ours"], "proposed": top["text"],
                "context": format!("{} [{}] {}", q["before"].as_str().unwrap_or(""), q["ours"].as_str().unwrap_or(""), q["after"].as_str().unwrap_or("")),
                "readings": readings, "keep_ours": q["keep_ours"],
            })
        })
        .collect();
    let refs: Vec<Value> = evidence["references"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|r| json!({"id": r["id"], "source": r["source"], "label": r["label"], "text": r["text"]}))
        .collect();
    json!({"song": evidence["song"], "text": evidence["ours"], "references": refs, "items": items})
}

/// The text of a presentation as {group, text}, every text box (owner, 2026-12-11: the church's texts
/// hold nothing private, so announcements go to the model as well as lyrics).
pub fn lyric_text(p: &Presentation) -> Vec<Value> {
    let mut out = Vec::new();
    for g in &p.groups {
        let mut t = Vec::new();
        for s in &g.slides {
            for e in &s.elements {
                let Element::Text(b) = e else { continue };
                t.extend(
                    b.text
                        .lines()
                        .map(str::trim)
                        .filter(|l| !l.is_empty())
                        .map(str::to_owned),
                );
            }
        }
        if !t.is_empty() {
            out.push(json!({"group": g.name, "text": t.join("\n")}));
        }
    }
    out
}

/// The adjudicator for engine::spelling::net::adjudicate: held house-rule items of one presentation,
/// with the references the lyric-reference stage found for it as evidence.
pub struct Claude {
    pub model: String,
    pub effort: String,
    /// Reference excerpts from the stage ({id, source, label, text}); empty without a reference.
    pub references: Vec<Value>,
    /// What each house rule means (house.json "rules" notes).
    pub notes: std::collections::HashMap<String, String>,
    /// The last answer's usage and latency, for the log and the measurement.
    pub last: std::cell::RefCell<Value>,
}

impl Claude {
    /// The request for held items: the song's lyric text, the references, and per item the rule,
    /// our words, the proposal and the slide with its neighbours.
    pub fn packet(&self, p: &Presentation, items: &[Held]) -> Value {
        let items: Vec<Value> = items
            .iter()
            .enumerate()
            .map(|(i, h)| {
                let c = &h.item;
                json!({"id": i.to_string(), "rule": format!("{}: {}", c.rule, self.notes.get(&c.rule).map_or("", String::as_str)),
                       "ours": c.before, "proposed": c.after, "slide": h.slide, "previous_slide": h.previous, "next_slide": h.next})
            })
            .collect();
        json!({"song": p.name, "text": lyric_text(p), "references": self.references, "items": items})
    }
}

impl Adjudicator for Claude {
    fn decide(&self, p: &Presentation, items: &[Held]) -> Vec<Option<Verdict>> {
        // scripture follows TB word for word: its differences are not the model's to decide
        let asked: Vec<usize> = (0..items.len())
            .filter(|&i| !items[i].item.rule.starts_with("scripture"))
            .collect();
        let items_asked: Vec<Held> = asked.iter().map(|&i| items[i].clone()).collect();
        let mut out = vec![None; items.len()];
        let mut sub = self.decide_these(p, &items_asked);
        for (k, &i) in asked.iter().enumerate() {
            out[i] = sub[k].take();
        }
        out
    }
}

impl Claude {
    fn decide_these(&self, p: &Presentation, items: &[Held]) -> Vec<Option<Verdict>> {
        let mut out = vec![None; items.len()];
        if items.is_empty() {
            return out;
        }
        let Ok(answer) = ask(&self.packet(p, items), &self.model, &self.effort) else {
            return out;
        };
        for v in answer["verdicts"].as_array().into_iter().flatten() {
            let Some(i) = v["id"]
                .as_str()
                .and_then(|s| s.parse::<usize>().ok())
                .filter(|i| *i < items.len())
            else {
                continue;
            };
            out[i] = Some(Verdict {
                decision: if v["decision"] == "accept" {
                    Decision::Accept
                } else {
                    Decision::Reject
                },
                confidence: v["confidence"].as_f64().unwrap_or(0.0) as f32,
                reason: format!(
                    "{} {:.2}: {}",
                    self.model,
                    v["confidence"].as_f64().unwrap_or(0.0),
                    v["reason"].as_str().unwrap_or("")
                ),
            });
        }
        *self.last.borrow_mut() = json!({"usage": answer["usage"], "latency_ms": answer["latency_ms"], "verdicts": answer["verdicts"]});
        out
    }
}
