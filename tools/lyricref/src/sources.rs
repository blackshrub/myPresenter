//! Where references come from, with a download cache outside the repository.

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

pub const USER_AGENT: &str =
    "myPresenter-lyricref/0.1 (church lyrics check; https://mypresenter.gkbj.org)";

pub struct Reference {
    pub label: String,
    pub url: String,
    pub text: String,
}

pub struct Net {
    agent: ureq::Agent,
    cache: PathBuf,
    refresh: bool,
    last: HashMap<String, Instant>,
    requests: Arc<Mutex<HashMap<String, Instant>>>,
    robots: HashMap<String, Vec<String>>,
    deadline: Option<Instant>,
    /// A remote server responded during this review, even if the service failed.
    pub connected: bool,
    /// A catalog or search engine returned a usable answer, even if empty.
    /// Interactive checks require a fresh answer on every invocation.
    /// A transport success, robots.txt or a CAPTCHA is not search evidence.
    pub answered: bool,
    /// Usage and time of the last Claude web search (None when it came from the cache).
    pub last_search: Option<serde_json::Value>,
}

fn host(url: &str) -> String {
    url.split("://")
        .nth(1)
        .unwrap_or(url)
        .split('/')
        .next()
        .unwrap_or("")
        .to_lowercase()
}

/// FNV-1a: a stable file name for a URL across Rust versions.
fn fnv(s: &str) -> u64 {
    s.bytes().fold(0xcbf29ce484222325, |h, b| {
        (h ^ b as u64).wrapping_mul(0x100000001b3)
    })
}

pub fn default_cache() -> PathBuf {
    if let Ok(p) = std::env::var("LYRICREF_CACHE") {
        return p.into();
    }
    if let Ok(p) = std::env::var("LOCALAPPDATA") {
        return PathBuf::from(p)
            .join("myPresenter")
            .join("cache")
            .join("lyricref");
    }
    let base = std::env::var("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|_| {
            PathBuf::from(std::env::var("HOME").unwrap_or_else(|_| ".".into())).join(".cache")
        });
    base.join("mypresenter").join("lyricref")
}

/// ring as rustls's provider for the whole process (ureq is built without one).
#[allow(deprecated)] // ring has no post-quantum key exchange: fine for lyric pages and the API
pub fn tls() {
    let _ = rustls::crypto::ring::default_provider().install_default();
}

impl Net {
    pub fn new(cache: PathBuf, refresh: bool) -> Self {
        tls();
        let agent = ureq::Agent::config_builder()
            .timeout_global(Some(Duration::from_secs(25)))
            .http_status_as_error(false)
            .build()
            .into();
        Net {
            agent,
            cache,
            refresh,
            last: HashMap::new(),
            requests: Arc::default(),
            robots: HashMap::new(),
            deadline: None,
            connected: false,
            answered: false,
            last_search: None,
        }
    }

    pub fn begin_review(&mut self, budget: Duration) {
        self.deadline = Some(Instant::now() + budget);
        self.connected = false;
        self.answered = false;
    }

    /// Interactive catalog lookups share the connection pool, the same
    /// per-host throttle and one deadline. The parent alone runs web search.
    pub(crate) fn catalog_worker(&self) -> Option<Self> {
        let end = self.deadline?;
        Some(Self {
            agent: self.agent.clone(),
            cache: self.cache.clone(),
            refresh: self.refresh,
            last: HashMap::new(),
            requests: self.requests.clone(),
            robots: HashMap::new(),
            deadline: Some(end),
            connected: false,
            answered: false,
            last_search: None,
        })
    }

    fn remaining(&self) -> Duration {
        self.deadline.map_or(Duration::from_secs(25), |end| {
            end.saturating_duration_since(Instant::now()).min(Duration::from_millis(1400))
        })
    }

    fn request(&mut self, url: &str) -> Option<ureq::http::Response<ureq::Body>> {
        let h = host(url);
        let wait = {
            let mut requests = self.requests.lock().ok()?;
            let now = Instant::now();
            let next = requests.get(&h).map_or(now, |t| (*t + Duration::from_secs(1)).max(now));
            let wait = next.saturating_duration_since(now);
            if wait >= self.remaining() { return None; }
            requests.insert(h, next);
            wait
        };
        if !wait.is_zero() { std::thread::sleep(wait); }
        let time = self.remaining();
        if time.is_zero() { return None; }
        let response = self.agent.get(url).header("User-Agent", USER_AGENT)
            .config().timeout_global(Some(time)).build().call().ok()?;
        self.connected = true;
        Some(response)
    }

    // Search the catalogs again for each interactive review. The CLI can
    // still replay cached searches. Published pages may supplement either.
    fn query(&mut self, url: &str) -> Option<String> {
        if self.deadline.is_none() {
            return self.get(url);
        }
        self.fetch(url).and_then(|(code, body)| (code == 200).then_some(body))
    }

    /// Section and slide checks need a live connection but no lyric upload.
    pub fn check_connection(&mut self) -> bool {
        let url = "https://kidung.co/api.php?action=query&meta=siteinfo&format=json";
        self.query(url)
            .and_then(|body| serde_json::from_str::<serde_json::Value>(&body).ok())
            .is_some_and(|v| v["query"]["general"]["mainpage"].is_string())
            || self.query("https://alkitab.app/songs/search?q=")
                .is_some_and(|page| page.contains("action=\"/songs/search\""))
    }

    /// GET with the cache; None for a failed or non-200 answer (not cached, so it is retried).
    pub fn get(&mut self, url: &str) -> Option<String> {
        let path = self.cache.join(format!("{:016x}.txt", fnv(url)));
        if !self.refresh
            && let Ok(s) = std::fs::read_to_string(&path)
        {
            return Some(s);
        }
        let mut res = self.request(url)?;
        if res.status() != 200 {
            return None;
        }
        let body = res
            .body_mut()
            .with_config()
            .limit(8 << 20)
            .read_to_string()
            .ok()?;
        let _ = std::fs::create_dir_all(&self.cache);
        let _ = std::fs::write(&path, &body);
        Some(body)
    }

    /// A GET without the cache, one request per second per site: (status, body).
    pub fn fetch(&mut self, url: &str) -> Option<(u16, String)> {
        let mut res = self.request(url)?;
        let status = res.status().as_u16();
        let body = res
            .body_mut()
            .with_config()
            .limit(8 << 20)
            .read_to_string()
            .ok()?;
        Some((status, body))
    }

    /// A cached answer under `key` (not a URL: a search request), or `fetch` it and keep it.
    pub fn cached(&mut self, key: &str, fetch: impl FnOnce() -> Option<String>) -> Option<String> {
        let path = self.cache.join(format!("{:016x}.txt", fnv(key)));
        if !self.refresh
            && let Ok(s) = std::fs::read_to_string(&path)
        {
            return Some(s);
        }
        let body = fetch()?;
        let _ = std::fs::create_dir_all(&self.cache);
        let _ = std::fs::write(&path, &body);
        Some(body)
    }

    /// robots.txt rules for "*" (shortcut: Disallow prefixes only, no Allow or wildcards; enough
    /// for lyric blogs, upgrade if a site needs the full syntax).
    pub fn allowed(&mut self, url: &str) -> bool {
        let h = host(url);
        if !self.robots.contains_key(&h) {
            let scheme = url.split("://").next().unwrap_or("https");
            let txt = self
                .get(&format!("{scheme}://{h}/robots.txt"))
                .unwrap_or_default();
            let mut rules = Vec::new();
            let mut ours = false;
            for line in txt.lines() {
                let line = line.split('#').next().unwrap_or("").trim();
                let Some((k, v)) = line.split_once(':') else {
                    continue;
                };
                let (k, v) = (k.trim().to_lowercase(), v.trim());
                if k == "user-agent" {
                    ours = v == "*" || v.to_lowercase().starts_with("mypresenter");
                } else if ours && k == "disallow" && !v.is_empty() {
                    rules.push(v.trim_end_matches('*').to_owned());
                }
            }
            self.robots.insert(h.clone(), rules);
        }
        let path = url
            .split("://")
            .nth(1)
            .and_then(|r| r.find('/').map(|p| &r[p..]))
            .unwrap_or("/");
        !self.robots[&h].iter().any(|d| path.starts_with(d.as_str()))
    }
}

pub fn enc(s: &str) -> String {
    let mut o = String::new();
    for b in s.bytes() {
        if b.is_ascii_alphanumeric() || b"-_.~".contains(&b) {
            o.push(b as char);
        } else {
            o.push_str(&format!("%{b:02X}"));
        }
    }
    o
}

/// LRCLIB (lrclib.net): open, crowd-sourced, no key.
pub fn lrclib(net: &mut Net, title: &str) -> Vec<Reference> {
    let mut out: Vec<Reference> = Vec::new();
    // The catalog indexes "KasihMu" and "Kasih-Mu" as different songs.
    let hyphenated = title.split_whitespace().map(|word| {
        for suffix in ["Mu", "Nya", "Ku"] {
            if let Some(stem) = word.strip_suffix(suffix)
                && !stem.is_empty() && !stem.ends_with('-')
            {
                return format!("{stem}-{suffix}");
            }
        }
        word.to_owned()
    }).collect::<Vec<_>>().join(" ");
    for q in [format!("track_name={}", enc(&hyphenated)), format!("q={}", enc(title))] {
        let Some(body) = net.query(&format!("https://lrclib.net/api/search?{q}")) else {
            continue;
        };
        let Ok(serde_json::Value::Array(items)) = serde_json::from_str(&body) else {
            continue;
        };
        net.answered = true;
        for it in items {
            let Some(text) = it["plainLyrics"].as_str().filter(|t| !t.trim().is_empty()) else {
                continue;
            };
            if out.iter().any(|r| r.text == text) {
                continue;
            }
            out.push(Reference {
                label: format!(
                    "{} | {}",
                    it["trackName"].as_str().unwrap_or(""),
                    it["artistName"].as_str().unwrap_or("")
                ),
                url: format!("https://lrclib.net/api/get/{}", it["id"]),
                text: text.to_owned(),
            });
        }
    }
    out
}

/// kidung.co: SABDA's hymnal wiki (KJ, PKJ, NKB, KK, KPRI, NP, PPK), MediaWiki API.
pub fn kidung(net: &mut Net, title: &str) -> Vec<Reference> {
    let url = format!(
        "https://kidung.co/api.php?action=query&list=search&srsearch={}&format=json&srlimit=6",
        enc(title)
    );
    let Some(body) = net.query(&url) else {
        return vec![];
    };
    let Ok(v) = serde_json::from_str::<serde_json::Value>(&body) else {
        return vec![];
    };
    net.answered |= v["query"]["search"].is_array();
    let titles: Vec<String> = v["query"]["search"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|x| x["title"].as_str().map(str::to_owned))
                .collect()
        })
        .unwrap_or_default();
    let mut out = Vec::new();
    for t in titles {
        let raw_url = |t: &str| {
            format!(
                "https://kidung.co/index.php?title={}&action=raw",
                enc(&t.replace(' ', "_"))
            )
        };
        let Some(mut raw) = net.get(&raw_url(&t)) else {
            continue;
        };
        // "Kidung_Jemaat_2" pages only include "{{:Kidung Jemaat (KJ) 2 - ...}}"
        if let Some(inner) = raw
            .trim()
            .strip_prefix("{{:")
            .and_then(|r| r.strip_suffix("}}"))
        {
            raw = net.get(&raw_url(inner)).unwrap_or_default();
        }
        let text = hymn_text(&raw);
        if !text.trim().is_empty() {
            out.push(Reference {
                label: t.clone(),
                url: format!("https://kidung.co/{}", t.replace(' ', "_")),
                text,
            });
        }
    }
    out
}

/// The verse (B1, B2 ...) and refrain (R) fields of a kidung.co hymn template.
pub fn hymn_text(raw: &str) -> String {
    let mut fields: Vec<(String, String)> = Vec::new();
    for line in raw.lines() {
        if let Some(rest) = line.strip_prefix('|')
            && let Some((k, v)) = rest.split_once('=')
        {
            fields.push((k.trim().to_owned(), v.trim().to_owned()));
            continue;
        }
        if !line.starts_with("}}")
            && let Some(last) = fields.last_mut()
        {
            last.1.push('\n');
            last.1.push_str(line);
        }
    }
    // R, R2 (refrain), B1, B2a (verses); not vref_*, id, title
    let is_lyric = |k: &str| match k.split_at(k.len().min(1)) {
        ("R", t) => t.chars().all(|c| c.is_ascii_digit()),
        ("B", t) => {
            t.starts_with(|c: char| c.is_ascii_digit())
                && t.chars().all(|c| c.is_ascii_alphanumeric())
        }
        _ => false,
    };
    let mut out = String::new();
    for (k, v) in fields {
        if !is_lyric(&k) {
            continue;
        }
        let v = v
            .replace("<br />", "\n")
            .replace("<br/>", "\n")
            .replace("<br>", "\n");
        for l in v.lines() {
            let l = l.trim();
            if !(l.starts_with("''") && l.ends_with("''")) && !l.is_empty() {
                out.push_str(l);
                out.push('\n');
            }
        }
        out.push('\n');
    }
    out
}

/// Sites whose terms forbid automated reading, or that hold no lyric text.
const SKIP: &[&str] = &[
    "youtube.",
    "youtu.be",
    "spotify.",
    "smule.",
    "musixmatch.",
    "genius.",
    "lyricfind.",
    "apple.com",
    "facebook.",
    "instagram.",
    "tiktok.",
    "scribd.",
    "google.",
    "shazam.",
    "deezer.",
    "joox.",
    "last.fm",
    "starmaker",
    "x.com",
    "twitter.",
    "pinterest.",
    "soundcloud.",
    "amazon.",
    "resso.",
    "wikipedia.",
];

/// Web search through a SearXNG instance, then the lyric pages it lists.
/// Lyric pages a search engine never shows as text, or whose terms forbid reading them by program.
pub const BLOCKED: &[&str] = &[
    "youtube.com",
    "youtu.be",
    "spotify.com",
    "smule.com",
    "musixmatch.com",
    "genius.com",
    "lyricfind.com",
    "apple.com",
    "facebook.com",
    "instagram.com",
    "tiktok.com",
    "scribd.com",
    "shazam.com",
    "deezer.com",
    "joox.com",
    "last.fm",
    "starmakerstudios.com",
    "x.com",
    "twitter.com",
    "pinterest.com",
    "soundcloud.com",
    "amazon.com",
    "resso.com",
    "wikipedia.org",
];

/// The Alkitab app's songbooks (alkitab.app: KPPK, KJ, PKJ, NKB, KK, PPK, NP, KPRI and more). Its
/// robots.txt allows search and reference use. The site's own search by title; the hymnals the
/// church sings from come first, up to six song pages.
pub fn alkitab(net: &mut Net, title: &str) -> Vec<Reference> {
    const BOOKS: &[&str] = &[
        "KPPK", "KJ", "PKJ", "NKB", "KK", "PPK", "NP", "KPRI", "KRI", "MNR1", "MNR2",
    ];
    let Some(page) = net.query(&format!(
        "https://alkitab.app/songs/search?q={}",
        enc(title)
    )) else {
        return vec![];
    };
    let mut links: Vec<(usize, String)> = Vec::new();
    for part in page.split("<a href='/").skip(1) {
        let path = part.split('\'').next().unwrap_or("");
        let mut it = path.split('/');
        let (Some(book), Some(no)) = (it.next(), it.next()) else {
            continue;
        };
        if !no.chars().next().is_some_and(|c| c.is_ascii_digit())
            || links.iter().any(|(_, p)| p == path)
        {
            continue;
        }
        let rank = BOOKS.iter().position(|b| *b == book).unwrap_or(BOOKS.len());
        links.push((rank, path.to_owned()));
    }
    net.answered |= !links.is_empty() || page.contains("action=\"/songs/search\"");
    links.sort_by_key(|(rank, _)| *rank); // stable: the site's order within a rank
    let mut out = Vec::new();
    for (_, path) in links.into_iter().take(6) {
        let url = format!("https://alkitab.app/{path}");
        let Some(html) = net.get(&url) else { continue };
        let mut text = String::new();
        for line in html.split("<div class=\"baris\">").skip(1) {
            let l = line.split("</div>").next().unwrap_or("");
            text.push_str(&crate::text::html_to_text(l));
            text.push('\n');
        }
        let name = html
            .split("<div class=\"p role-title judul\">")
            .nth(1)
            .and_then(|r| r.split('<').next())
            .unwrap_or("");
        if !text.trim().is_empty() {
            out.push(Reference {
                label: format!(
                    "{} {}",
                    path.replace('/', " "),
                    crate::text::html_to_text(name)
                ),
                url,
                text,
            });
        }
    }
    out
}

/// Free web search without a key: DuckDuckGo's HTML endpoint, its lite endpoint when the first does
/// not answer. Both allow programs in robots.txt; Bing, Yahoo, Mojeek, Qwant and Startpage disallow
/// their search paths, so they are not used. One search every 8 seconds, 10 minutes of quiet after a
/// CAPTCHA; answers are cached, a CAPTCHA is not. Returns the result URLs and what happened ("ok", "captcha", "http 403", "no answer").
pub fn free_search(net: &mut Net, query: &str) -> (Vec<String>, String) {
    let key = format!("ddg:{query}");
    let path = net.cache.join(format!("{:016x}.txt", fnv(&key)));
    if !net.refresh
        && let Ok(s) = std::fs::read_to_string(&path)
        && let Ok(urls) = serde_json::from_str::<Vec<String>>(&s)
    {
        return (urls, "cached".into());
    }
    let mut status = String::new();
    // after a CAPTCHA the engine gets 10 minutes of quiet: the stage tries again on its next round
    if let Some(t) = net.last.get("search-blocked")
        && t.elapsed() < Duration::from_secs(600)
    {
        return (Vec::new(), "paused after a captcha".into());
    }
    for endpoint in [
        "https://html.duckduckgo.com/html/",
        "https://lite.duckduckgo.com/lite/",
    ] {
        // the same engine on two hosts: one search every 8 s in total
        if let Some(t) = net.last.get("search") {
            let wait = Duration::from_secs(8).saturating_sub(t.elapsed());
            if wait >= net.remaining() {
                return (Vec::new(), "search budget exhausted".into());
            }
            std::thread::sleep(wait);
        }
        let got = net.fetch(&format!("{endpoint}?q={}&kl=id-id", enc(query)));
        net.last.insert("search".into(), Instant::now());
        let Some((code, body)) = got else {
            status = "no answer".into();
            continue;
        };
        let low = body.to_lowercase();
        if code == 202
            || low.contains("anomaly")
            || low.contains("captcha")
            || low.contains("are you a robot")
        {
            status = "captcha".into();
            net.last.insert("search-blocked".into(), Instant::now());
            break; // the lite host shares the block
        }
        if code != 200 {
            status = format!("http {code}");
            continue;
        }
        let urls = ddg_links(&body);
        if urls.is_empty() && !low.contains("no results") && !low.contains("no-results") {
            status = "unrecognized search response".into();
            continue;
        }
        net.answered = true;
        let _ = std::fs::create_dir_all(&net.cache);
        let _ = std::fs::write(&path, serde_json::to_string(&urls).unwrap_or_default());
        return (
            urls,
            if endpoint.contains("lite") {
                "ok (lite)".into()
            } else {
                "ok".into()
            },
        );
    }
    (Vec::new(), status)
}

/// The result links of a DuckDuckGo HTML page: "//duckduckgo.com/l/?uddg=<url>&rut=...".
fn ddg_links(body: &str) -> Vec<String> {
    let mut out = Vec::new();
    for part in body.split("uddg=").skip(1) {
        let enc_url = part.split(['&', '"', '\'']).next().unwrap_or("");
        let url = dec(enc_url);
        if url.starts_with("http") && !url.contains("duckduckgo.com") && !out.contains(&url) {
            out.push(url);
        }
    }
    out
}

fn dec(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%' && i + 2 < b.len() {
            if let Ok(v) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                out.push(v);
                i += 3;
                continue;
            }
        }
        out.push(if b[i] == b'+' { b' ' } else { b[i] });
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// Web search, then the lyric pages it lists. `search`: "free" (DuckDuckGo, no key), "claude" or
/// "claude:<model>" (the Claude API's web search tool, the adjudicator's key, USD 10 per 1,000
/// searches plus tokens), or a SearXNG base URL.
pub fn web(net: &mut Net, search: &str, queries: &[String], pages: usize) -> Vec<Reference> {
    let mut urls: Vec<String> = Vec::new();
    net.last_search = None;
    if search == "free" {
        let mut statuses = Vec::new();
        for q in queries {
            let (found, status) = free_search(net, q);
            statuses.push(status);
            urls.extend(found);
        }
        net.last_search = Some(serde_json::json!({"engine": "duckduckgo", "status": statuses}));
    } else if let Some(model) = search.strip_prefix("claude") {
        let model = model.trim_start_matches(':');
        let model = if model.is_empty() {
            "claude-opus-5-6"
        } else {
            model
        };
        let mut usage = None;
        let body = net.cached(
            &format!("claude-search:{model}:{}", queries.join("\n")),
            || {
                let (found, u, ms) = crate::adjudicate::search(queries, model, BLOCKED)
                    .map_err(|e| eprintln!("lyricref: web search: {e}"))
                    .ok()?;
                usage = Some(serde_json::json!({"engine": "claude", "usage": u, "latency_ms": ms}));
                serde_json::to_string(&found).ok()
            },
        );
        let fresh = usage.is_some();
        net.last_search = usage;
        if let Some(found) = body.and_then(|b| serde_json::from_str(&b).ok()) {
            urls = found;
            net.answered |= fresh;
        }
    } else {
        for q in queries {
            let url = format!(
                "{}/search?q={}&format=json",
                search.trim_end_matches('/'),
                enc(q)
            );
            let Some(body) = net.query(&url) else { continue };
            let Ok(v) = serde_json::from_str::<serde_json::Value>(&body) else {
                continue;
            };
            net.answered |= v["results"].is_array();
            for r in v["results"].as_array().into_iter().flatten() {
                if let Some(u) = r["url"].as_str() {
                    urls.push(u.to_owned());
                }
            }
        }
    }
    let mut seen = Vec::new();
    let mut out = Vec::new();
    for u in urls {
        let h = host(&u);
        let site = h.trim_start_matches("www.").to_owned();
        if out.len() >= pages
            || seen.contains(&site)
            || SKIP.iter().any(|s| h.contains(s))
            || !u.starts_with("http")
        {
            continue;
        }
        seen.push(site);
        if !net.allowed(&u) {
            continue;
        }
        if let Some(html) = net.get(&u) {
            out.push(Reference {
                label: h,
                url: u,
                text: crate::text::html_to_text(&html),
            });
        }
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn an_unreadable_catalog_is_not_an_empty_result() {
        use std::time::Duration;
        let nonce = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos();
        let folder = std::env::temp_dir().join(format!("lyricref-status-{}-{nonce}", std::process::id()));
        std::fs::create_dir(&folder).unwrap();
        for (body, answered) in [("<html>Check your connection</html>", false), ("[]", true), ("{}", false)] {
            let mut net = super::Net::new(folder.clone(), false);
            for key in ["track_name", "q"] {
                let url = format!("https://lrclib.net/api/search?{key}=Daylight");
                std::fs::write(folder.join(format!("{:016x}.txt", super::fnv(&url))), body).unwrap();
            }
            assert!(super::lrclib(&mut net, "Daylight").is_empty());
            assert_eq!(net.answered, answered);
            net.begin_review(Duration::ZERO);
            assert!(super::lrclib(&mut net, "Daylight").is_empty());
            assert!(!net.answered && !net.connected);
        }
        std::fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    fn catalog_evidence_needs_more_than_one_short_phrase() {
        use crate::compare::{Song, run_sources};
        use std::time::Duration;

        let nonce = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos();
        let folder = std::env::temp_dir().join(format!("lyricref-evidence-{}-{nonce}", std::process::id()));
        std::fs::create_dir(&folder).unwrap();
        let verse = "Morning brings a gentle breeze across the field while sparrows gather on the wall";
        let song = Song::from_groups("Daylight", vec![
            ("Verse".into(), verse.into()),
            ("Bridge".into(), "We are here".into()),
        ]);
        for (text, expected) in [("We are here", false), (verse, true)] {
            let answer = serde_json::json!([{"id": 7, "trackName": "Daylight", "plainLyrics": text}]);
            for key in ["track_name", "q"] {
                let url = format!("https://lrclib.net/api/search?{key}=Daylight");
                let cache = folder.join(format!("{:016x}.txt", super::fnv(&url)));
                std::fs::write(cache, answer.to_string()).unwrap();
            }
            let mut net = super::Net::new(folder.clone(), false);
            let report = run_sources(&song, &mut net, &["lrclib"], "free", 6);
            assert!(net.answered);
            assert_eq!(report["sources"]["lrclib"]["best"].is_object(), expected);
            assert_eq!(report["evidence"]["references"].as_array().unwrap().len(), expected as usize);
            net.begin_review(Duration::ZERO);
            let offline = run_sources(&song, &mut net, &["lrclib"], "free", 6);
            assert!(!net.answered && !net.connected);
            assert!(offline["evidence"]["references"].as_array().unwrap().is_empty());
        }
        std::fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    fn interactive_search_cannot_use_cached_web_results_as_proof_of_connectivity() {
        let folder = std::env::temp_dir().join(format!("lyricref-web-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        let key = super::fnv("ddg:Daylight lirik");
        std::fs::write(folder.join(format!("{key:016x}.txt")), r#"["https://example.com/song"]"#).unwrap();
        let mut net = super::Net::new(folder.clone(), false);
        net.begin_review(std::time::Duration::ZERO);
        assert_eq!(super::free_search(&mut net, "Daylight lirik").0.len(), 1);
        assert!(!net.answered && !net.connected && !net.check_connection());
        std::fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    fn hymn_fields() {
        let raw = "{{{{{1|KJ}}}\n|id = 120\n|title = Hai\n|R = Hai, siarkan<br>di gunung\n|vref_R = Yes 42\n|B1 = ''Mulai dengan Reff.''<br>Di waktu kaum\n}}";
        assert_eq!(
            super::hymn_text(raw),
            "Hai, siarkan\ndi gunung\n\nDi waktu kaum\n\n"
        );
    }
}
