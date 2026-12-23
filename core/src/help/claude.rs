//! One streamed Messages API request (raw HTTP and server-sent events: there is no official Anthropic
//! SDK for Rust, as in tools/lyricref). The key goes only into the request header; no error message
//! carries it.

use serde_json::{Value, json};
use std::io::{BufRead, BufReader};
use std::time::{Duration, Instant};

/// Claude Sonnet 5.6 prices per million tokens (USD): input, cache write (5 minutes), cache read, output.
pub const PRICE: (f64, f64, f64, f64) = (2.0, 2.5, 0.10, 10.0);

#[derive(Debug)]
pub enum Failure {
    /// The service could not be reached (no network, DNS, TLS, timeout before an answer).
    Offline(String),
    /// An HTTP status other than 200, or an error event in the stream; the message has no key in it.
    Status(u16, String),
    /// The stream broke off or did not parse.
    Stream(String),
}

#[derive(Default, Clone, Copy, Debug)]
pub struct Usage {
    pub input: u32,
    pub cache_write: u32,
    pub cache_read: u32,
    pub output: u32,
}

impl Usage {
    pub fn add(&mut self, o: Usage) {
        self.input += o.input;
        self.cache_write += o.cache_write;
        self.cache_read += o.cache_read;
        self.output += o.output;
    }

    pub fn cost(&self) -> f64 {
        let m = |n: u32| f64::from(n) / 1e6;
        m(self.input) * PRICE.0
            + m(self.cache_write) * PRICE.1
            + m(self.cache_read) * PRICE.2
            + m(self.output) * PRICE.3
    }
}

pub struct Reply {
    /// The content blocks as the API sent them (thinking with its signature, text, tool_use with its
    /// parsed input), to send back unchanged in the next round.
    pub content: Vec<Value>,
    pub stop_reason: String,
    pub usage: Usage,
    pub first_text: Option<Instant>,
}

pub fn tls() {
    static ONCE: std::sync::Once = std::sync::Once::new();
    // ring as rustls's provider for the process (ureq is built without one, as in tools/lyricref)
    #[allow(deprecated)]
    ONCE.call_once(|| {
        let _ = rustls::crypto::ring::default_provider().install_default();
    });
}

/// Sends `body` with `"stream": true` and calls `on_text` with every piece of answer text.
pub fn stream(
    url: &str,
    key: &str,
    body: &Value,
    on_text: &mut dyn FnMut(&str),
) -> Result<Reply, Failure> {
    tls();
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_connect(Some(Duration::from_secs(5)))
        .timeout_recv_response(Some(Duration::from_secs(45)))
        .timeout_recv_body(Some(Duration::from_secs(120)))
        .http_status_as_error(false)
        .build()
        .into();
    let mut body = body.clone();
    body["stream"] = json!(true);
    let mut res = agent
        .post(url)
        .header("x-api-key", key)
        .header("anthropic-version", "2026-10-21")
        .header("anthropic-beta", "server-side-fallback-2026-07-01")
        .header("content-type", "application/json")
        .send(body.to_string())
        .map_err(|e| Failure::Offline(e.to_string()))?;
    let status = res.status().as_u16();
    if status != 200 {
        let text = res.body_mut().read_to_string().unwrap_or_default();
        return Err(Failure::Status(status, text.chars().take(300).collect()));
    }
    read_events(BufReader::new(res.body_mut().as_reader()), on_text)
}

/// The event stream of one message, blocks accumulated as they arrive.
pub fn read_events(reader: impl BufRead, on_text: &mut dyn FnMut(&str)) -> Result<Reply, Failure> {
    let mut reply = Reply {
        content: Vec::new(),
        stop_reason: String::new(),
        usage: Usage::default(),
        first_text: None,
    };
    let mut partial_json: Vec<String> = Vec::new();
    let mut stopped = false;
    for line in reader.lines() {
        let line = line.map_err(|e| Failure::Stream(e.to_string()))?;
        let Some(data) = line.strip_prefix("data:") else {
            continue;
        };
        let ev: Value = serde_json::from_str(data.trim())
            .map_err(|e| Failure::Stream(format!("event did not parse: {e}")))?;
        let index = ev["index"].as_u64().unwrap_or(0) as usize;
        match ev["type"].as_str().unwrap_or("") {
            "message_start" => {
                let u = &ev["message"]["usage"];
                let n = |k: &str| u[k].as_u64().unwrap_or(0) as u32;
                reply.usage = Usage {
                    input: n("input_tokens"),
                    cache_write: n("cache_creation_input_tokens"),
                    cache_read: n("cache_read_input_tokens"),
                    output: n("output_tokens"),
                };
            }
            "content_block_start" => {
                while reply.content.len() <= index {
                    reply.content.push(Value::Null);
                    partial_json.push(String::new());
                }
                reply.content[index] = ev["content_block"].clone();
            }
            "content_block_delta" => {
                let d = &ev["delta"];
                let Some(block) = reply.content.get_mut(index) else {
                    continue;
                };
                let mut append = |field: &str, piece: &str| {
                    let old = block[field].as_str().unwrap_or("").to_owned();
                    block[field] = json!(old + piece);
                };
                match d["type"].as_str().unwrap_or("") {
                    "text_delta" => {
                        let t = d["text"].as_str().unwrap_or("");
                        append("text", t);
                        if !t.is_empty() {
                            reply.first_text.get_or_insert_with(Instant::now);
                            on_text(t);
                        }
                    }
                    "thinking_delta" => append("thinking", d["thinking"].as_str().unwrap_or("")),
                    "signature_delta" => append("signature", d["signature"].as_str().unwrap_or("")),
                    "input_json_delta" => {
                        partial_json[index].push_str(d["partial_json"].as_str().unwrap_or(""))
                    }
                    _ => {}
                }
            }
            "content_block_stop" => {
                if let Some(block) = reply.content.get_mut(index)
                    && block["type"] == "tool_use"
                {
                    let raw = &partial_json[index];
                    // an unparsable input (cut off) is kept as an empty object: validation refuses it
                    block["input"] = if raw.trim().is_empty() {
                        block["input"].clone()
                    } else {
                        serde_json::from_str(raw).unwrap_or_else(|_| json!({}))
                    };
                }
            }
            "message_delta" => {
                if let Some(r) = ev["delta"]["stop_reason"].as_str() {
                    reply.stop_reason = r.to_owned();
                }
                if let Some(o) = ev["usage"]["output_tokens"].as_u64() {
                    reply.usage.output = o as u32;
                }
            }
            "message_stop" => {
                stopped = true;
                break;
            }
            "error" => {
                let kind = ev["error"]["type"].as_str().unwrap_or("error");
                let status = if kind == "overloaded_error" {
                    529
                } else if kind == "rate_limit_error" {
                    429
                } else {
                    500
                };
                return Err(Failure::Status(
                    status,
                    ev["error"]["message"].as_str().unwrap_or(kind).to_owned(),
                ));
            }
            _ => {} // ping, and kinds added later
        }
    }
    if !stopped {
        return Err(Failure::Stream("the answer broke off".into()));
    }
    reply.content.retain(|b| !b.is_null());
    Ok(reply)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn events_build_text_and_tool_calls() {
        let sse = r#"event: message_start
data: {"type":"message_start","message":{"usage":{"input_tokens":12,"cache_creation_input_tokens":0,"cache_read_input_tokens":9000,"output_tokens":1}}}

event: content_block_start
data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"1. Tekan "}}

data: {"type":"ping"}

data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Ctrl+K."}}

data: {"type":"content_block_stop","index":0}

data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"t1","name":"set_look","input":{}}}

data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"look\": \"Ay"}}

data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"at\"}"}}

data: {"type":"content_block_stop","index":1}

data: {"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":40}}

data: {"type":"message_stop"}
"#;
        let mut seen = String::new();
        let r = read_events(sse.as_bytes(), &mut |t| seen.push_str(t)).unwrap();
        assert_eq!(seen, "1. Tekan Ctrl+K.");
        assert_eq!(r.content[0]["text"], "1. Tekan Ctrl+K.");
        assert_eq!(r.content[1]["input"]["look"], "Ayat");
        assert_eq!(r.stop_reason, "tool_use");
        assert_eq!((r.usage.cache_read, r.usage.output), (9000, 40));
        assert!(
            read_events(
                "data: {\"type\":\"message_start\",\"message\":{}}\n".as_bytes(),
                &mut |_| {}
            )
            .is_err()
        );
    }
}
