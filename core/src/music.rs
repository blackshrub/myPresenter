//! YouTube songs in a segment's music. yt-dlp lists a playlist when the operator pastes it. Every song of
//! an upcoming rundown is then downloaded once into the booth's music folder, as YouTube sends it (no
//! re-encoding), and the booth plays only that file: a song never stops because the internet does, and
//! a list that repeats plays its next rounds from this computer (owner, 18 December 2026).

use api::pb;
use std::collections::{HashMap, HashSet, VecDeque};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::{Condvar, LazyLock, Mutex, MutexGuard};
use std::time::{Duration, Instant, SystemTime};

const MAX_TRACKS: usize = 256;
/// A song no upcoming rundown asked for in this long leaves the music folder.
const UNUSED: Duration = Duration::from_secs(30 * 86_400);
/// Seconds to wait after the first, second, third and every later failed download of a song.
const BACKOFF: [u64; 4] = [30, 120, 600, 1800];
/// yt-dlp updates its copy at most this often.
const UPDATE_EVERY: Duration = Duration::from_secs(6 * 3600);
const YT_DLP: &str = if cfg!(windows) { "yt-dlp.exe" } else { "yt-dlp" };
/// QuickJS, for when YouTube asks yt-dlp to run its JavaScript.
const QJS: &str = if cfg!(windows) { "qjs.exe" } else { "qjs" };

/// Where the song of a link is.
#[derive(Clone, Debug, PartialEq)]
pub enum Song {
    Ready(PathBuf),
    /// Waiting for its turn or downloading now.
    Coming,
    /// The last download failed for this reason. The booth tries again later.
    Failed(String),
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Priority {
    /// For a rundown: after the songs already waiting, and not again before a failure's wait is over.
    Later,
    /// The next song on air: first in the queue.
    Next,
    /// A song that should play now: first, even during a failure's wait.
    Now,
}

#[derive(Default)]
struct Queue {
    ready: HashMap<String, PathBuf>,
    todo: VecDeque<String>,
    busy: Option<String>,
    /// The reason, the failures in a row and when to try again.
    failed: HashMap<String, (String, usize, Instant)>,
    /// The songs of the upcoming rundowns, as `prepare` last saw them.
    planned: HashSet<String>,
    /// The songs that should play now (see [`wait`]).
    waiting: Vec<String>,
    worker: bool,
}

impl Queue {
    /// Queues a song unless it is here, downloading or (for a rundown) waiting after a failure.
    fn want(&mut self, id: &str, p: Priority, now: Instant) -> bool {
        if self.ready.contains_key(id) || self.busy.as_deref() == Some(id)
            || (p != Priority::Now && self.failed.get(id).is_some_and(|f| now < f.2))
        {
            return false;
        }
        match (self.todo.iter().position(|t| t == id), p) {
            (Some(_), Priority::Later) | (Some(0), _) => return false,
            (Some(i), _) => drop(self.todo.remove(i)),
            (None, _) => {}
        }
        if p == Priority::Later { self.todo.push_back(id.to_owned()) } else { self.todo.push_front(id.to_owned()) }
        true
    }

    fn song(&self, id: &str) -> Song {
        if let Some(path) = self.ready.get(id) {
            return Song::Ready(path.clone());
        }
        match self.failed.get(id) {
            Some((why, ..)) if self.busy.as_deref() != Some(id) && !self.todo.iter().any(|t| t == id) => Song::Failed(why.clone()),
            _ => Song::Coming,
        }
    }

    /// Queues the failed songs whose wait is over, so the booth keeps trying without being asked.
    /// Returns the time until the next one is due.
    fn retry(&mut self, now: Instant) -> Option<Duration> {
        let due: Vec<String> = self.failed.iter()
            .filter(|(id, f)| f.2 <= now && !self.todo.contains(id)).map(|(id, _)| id.clone()).collect();
        self.todo.extend(due);
        self.failed.values().filter(|f| f.2 > now).map(|f| f.2 - now).min()
    }

    /// The songs of the upcoming rundowns now. A song that left them, such as a playlist the operator
    /// replaced, is not downloaded any more: it would hold up the new ones. One that should play now
    /// still comes.
    fn plan(&mut self, mut songs: HashSet<String>) {
        songs.extend(self.waiting.iter().cloned());
        let gone: HashSet<_> = self.planned.difference(&songs).cloned().collect();
        self.todo.retain(|id| !gone.contains(id));
        self.failed.retain(|id, _| !gone.contains(id));
        self.planned = songs;
    }

    /// The song to download now: one that should play already goes before the one after it.
    fn next(&mut self) -> Option<String> {
        let due = self.todo.iter().position(|id| self.waiting.contains(id)).unwrap_or(0);
        self.todo.remove(due)
    }

    fn failed(&mut self, id: &str, why: String, now: Instant) {
        let n = self.failed.get(id).map_or(0, |f| f.1) + 1;
        let wait = Duration::from_secs(BACKOFF[(n - 1).min(BACKOFF.len() - 1)]);
        self.failed.insert(id.to_owned(), (why, n, now + wait));
    }
}

static QUEUE: LazyLock<(Mutex<Queue>, Condvar)> = LazyLock::new(Default::default);
/// The yt-dlp in use, chosen once (again after an update).
static PROGRAM: Mutex<Option<PathBuf>> = Mutex::new(None);
static UPDATED: Mutex<Option<Instant>> = Mutex::new(None);

fn queue() -> MutexGuard<'static, Queue> {
    QUEUE.0.lock().unwrap_or_else(|e| e.into_inner())
}

fn folder() -> PathBuf {
    crate::settings::data_dir().join("music")
}

/// The video of a song link (youtube.com/watch?v=, youtu.be/, shorts/, live/, embed/).
pub fn video_id(url: &str) -> Option<String> {
    let rest = url.strip_prefix("https://")?.split('#').next()?;
    let (host, path) = rest.split_once('/').unwrap_or((rest, ""));
    let (path, query) = path.split_once('?').unwrap_or((path, ""));
    let id = match query.split('&').find_map(|kv| kv.strip_prefix("v=")) {
        Some(v) => v,
        None if host == "youtu.be" => path,
        None => ["shorts/", "live/", "embed/"].iter().find_map(|p| path.strip_prefix(p))?,
    };
    let id = id.split('/').next()?;
    is_id(id).then(|| id.to_owned())
}

fn is_id(s: &str) -> bool {
    s.len() == 11 && s.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

/// The song of a link, asked for: it goes into the download queue unless it is on this computer,
/// downloading, or waiting after a failure. Cheap: call it from any thread.
pub fn ask(url: &str, p: Priority) -> Song {
    let Some(id) = video_id(url) else { return Song::Failed("The link is not a song.".into()) };
    let mut q = queue();
    if !q.worker {
        q.worker = true;
        std::thread::Builder::new().name("music download".into()).spawn(worker).expect("music download thread");
    }
    if p != Priority::Next && q.ready.get(&id).is_some_and(|f| !f.is_file()) {
        q.ready.remove(&id); // removed by hand: download it again
    }
    if q.want(&id, p, Instant::now()) {
        QUEUE.1.notify_all();
    }
    let song = q.song(&id);
    drop(q);
    if let (Priority::Later, Song::Ready(file)) = (p, &song) {
        keep(file);
    }
    song
}

/// Tests that ask for songs without downloading them.
#[cfg(test)]
pub(crate) fn without_downloads() {
    queue().worker = true;
}

/// Songs waiting for or in their download.
pub fn downloads() -> u32 {
    let q = queue();
    (q.todo.len() + usize::from(q.busy.is_some())) as u32
}

/// Whether the track can play at once: a file, or a song already downloaded.
pub fn playable(path: &str) -> bool {
    !engine::model::is_music_link(path) || matches!(ask(path, Priority::Later), Song::Ready(_))
}

/// Downloads the song after this one first, so it is here when its turn comes.
pub fn prefetch(url: &str) {
    if engine::model::is_music_link(url) {
        ask(url, Priority::Next);
    }
}

/// The file of a song that should play now. A song not on this computer yet is downloaded first, and
/// this waits for it. Err: the download failed.
pub fn wait(url: &str) -> Result<PathBuf, String> {
    let id = video_id(url).ok_or("The link is not a song.")?;
    queue().waiting.push(id.clone());
    ask(url, Priority::Now);
    let deadline = Instant::now() + Duration::from_secs(300);
    let mut q = queue();
    let song = loop {
        match q.song(&id) {
            Song::Ready(path) => break Ok(path),
            Song::Failed(why) => break Err(why),
            Song::Coming => {}
        }
        let left = deadline.saturating_duration_since(Instant::now());
        if left.is_zero() {
            break Err("The download takes too long.".into());
        }
        q = QUEUE.1.wait_timeout(q, left).unwrap_or_else(|e| e.into_inner()).0;
    };
    // another track can wait for the same song
    if let Some(i) = q.waiting.iter().position(|w| *w == id) {
        q.waiting.remove(i);
    }
    song
}

/// A downloaded song that did not open: delete it and download it again.
pub fn forget(url: &str) {
    let Some(id) = video_id(url) else { return };
    let mut q = queue();
    if let Some(file) = q.ready.remove(&id) {
        eprintln!("song file damaged, downloading it again: {}", file.display());
        let _ = std::fs::remove_file(file);
    }
    q.want(&id, Priority::Later, Instant::now());
    QUEUE.1.notify_all();
}

/// Asks for the songs of every rundown from today on, so they are here before the service.
pub fn prepare(docs: &api::Library) {
    let mut songs = HashSet::new();
    for entry in docs.upcoming_rundowns(&crate::backup::today()) {
        for media in docs.rundown_pb(entry).segments.into_iter().filter_map(|s| s.media) {
            for url in media.music_tracks.iter().filter(|u| engine::model::is_music_link(u)) {
                ask(url, Priority::Later);
                songs.extend(video_id(url));
            }
        }
    }
    queue().plan(songs);
}

/// Marks a song as still in use, so the clean-up keeps it.
fn keep(file: &Path) {
    let old = std::fs::metadata(file).and_then(|m| m.modified()).ok()
        .and_then(|t| t.elapsed().ok()).is_some_and(|age| age > Duration::from_secs(86_400));
    if old {
        let _ = std::fs::File::options().write(true).open(file).and_then(|f| f.set_modified(SystemTime::now()));
    }
}

/// The songs already in the music folder. Deletes songs unused for 30 days and downloads that
/// stopped over a day ago (a younger one continues where it stopped).
fn scan(dir: &Path) -> Vec<(String, PathBuf)> {
    let Ok(entries) = std::fs::read_dir(dir) else { return Vec::new() };
    entries.flatten().filter_map(|e| {
        let path = e.path();
        let age = e.metadata().ok()?.modified().ok()?.elapsed().unwrap_or_default();
        let (id, ext) = path.file_name()?.to_str()?.split_once('.')?;
        let unfinished = ext.contains('.') || ext == "part" || ext == "ytdl";
        if age > if unfinished { Duration::from_secs(86_400) } else { UNUSED } {
            let _ = std::fs::remove_file(&path);
            return None;
        }
        (!unfinished && is_id(id)).then(|| (id.to_owned(), path.clone()))
    }).collect()
}

/// One song at a time: parallel lookups make YouTube refuse some of them.
fn worker() {
    crate::system::awaited_thread();
    let dir = folder();
    let found = scan(&dir);
    {
        let mut q = queue();
        for (id, path) in found {
            q.todo.retain(|t| *t != id);
            q.ready.insert(id, path);
        }
    }
    QUEUE.1.notify_all();
    loop {
        let id = {
            let mut q = queue();
            loop {
                if let Some(id) = q.next() {
                    q.busy = Some(id.clone());
                    break id;
                }
                let next = q.retry(Instant::now());
                if !q.todo.is_empty() {
                    continue;
                }
                q = match next {
                    Some(wait) => QUEUE.1.wait_timeout(q, wait).unwrap_or_else(|e| e.into_inner()).0,
                    None => QUEUE.1.wait(q).unwrap_or_else(|e| e.into_inner()),
                };
            }
        };
        let t = Instant::now();
        let got = download(&dir, &id);
        let mut q = queue();
        q.busy = None;
        match got {
            Ok(path) => {
                println!("song downloaded in {:.1} s: {}", t.elapsed().as_secs_f64(), path.display());
                q.failed.remove(&id);
                q.ready.insert(id, path);
            }
            Err(why) => {
                eprintln!("song not downloaded: {id}: {why}");
                q.failed(&id, why, Instant::now());
            }
        }
        drop(q);
        QUEUE.1.notify_all();
    }
}

/// Downloads YouTube's best audio of a song and checks that it plays and lasts as long as YouTube says.
fn download(dir: &Path, id: &str) -> Result<PathBuf, String> {
    std::fs::create_dir_all(dir).map_err(|e| format!("music folder: {e}"))?;
    let template = dir.join(format!("{id}.%(ext)s"));
    let out = run(&["-f", "bestaudio/best", "--no-playlist", "--no-mtime", "--retries", "10", "--fragment-retries", "10",
        "-o", template.to_str().ok_or("music folder path")?, "--print", "after_move:duration"], &format!("https://www.youtube.com/watch?v={id}"))?;
    // the file by its name, not by yt-dlp's printout: a Windows console may garble the folder's name
    let file = std::fs::read_dir(dir).map_err(|e| e.to_string())?.flatten().map(|e| e.path())
        .find(|p| p.file_name().and_then(|n| n.to_str()).and_then(|n| n.split_once('.'))
            .is_some_and(|(stem, ext)| stem == id && !ext.contains('.') && ext != "part" && ext != "ytdl"))
        .ok_or("yt-dlp saved no file")?;
    let seconds = out.lines().rev().find_map(|l| l.trim().parse::<f64>().ok());
    check(&file, seconds).inspect_err(|_| { let _ = std::fs::remove_file(&file); })?;
    Ok(file)
}

/// A YouTube video for a slide, as a file with the picture and one with the sound, or one with both.
/// H.264 up to 1080 lines plays on every computer. Other formats only when there is no H.264.
pub(crate) fn video(dir: &Path, id: &str, sound: bool) -> Result<(PathBuf, Option<PathBuf>), String> {
    let url = format!("https://www.youtube.com/watch?v={id}");
    let get = |name: &str, format: &str| -> Result<PathBuf, String> {
        let file = dir.join(name);
        run_with(true, &["-f", format, "--no-playlist", "--no-mtime", "--no-part", "--max-filesize", "2G", "--concurrent-fragments", "4",
            "--retries", "10", "--fragment-retries", "10", "-o", file.to_str().ok_or("video folder path")?], &url)?;
        if file.is_file() { Ok(file) } else { Err("yt-dlp saved no file".into()) }
    };
    std::thread::scope(|scope| {
        let voice = sound.then(|| scope.spawn(|| crate::system::awaited_work(|| get("sound", "ba[ext=m4a]/ba/b"))));
        let picture = get("picture", "bv[vcodec^=avc1][height<=1080]/bv[height<=1080]/b[height<=1080]/b")?;
        // A video without a sound track still plays.
        Ok((picture, voice.and_then(|v| v.join().ok()?.ok())))
    })
}

fn check(file: &Path, seconds: Option<f64>) -> Result<(), String> {
    let source = crate::sound::probe(file).map_err(|e| format!("the downloaded song does not play: {e}"))?;
    match (source.duration, seconds) {
        (Some(got), Some(want)) if (got - want).abs() > 2. => Err(format!("the file lasts {got:.0} s, YouTube says {want:.0} s")),
        _ => Ok(()),
    }
}

fn beside(name: &str) -> Option<PathBuf> {
    std::env::current_exe().ok()?.parent().map(|dir| dir.join(name)).filter(|p| p.is_file())
}

#[cfg_attr(not(windows), allow(unused_mut))]
fn command(program: &Path) -> Command {
    let mut c = Command::new(program);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        c.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }
    c
}

fn version(program: &Path) -> Option<String> {
    let out = command(program).arg("--version").output().ok().filter(|o| o.status.success())?;
    Some(String::from_utf8_lossy(&out.stdout).trim().to_owned()).filter(|v| !v.is_empty())
}

fn updated_copy() -> PathBuf {
    crate::settings::data_dir().join("tools").join(YT_DLP)
}

/// The copy yt-dlp updated in the data folder when it is newer than the app's, then the app's, then
/// one on PATH.
fn program() -> PathBuf {
    let mut chosen = PROGRAM.lock().unwrap_or_else(|e| e.into_inner());
    chosen.get_or_insert_with(|| {
        let copy = Some(updated_copy()).filter(|p| p.is_file());
        match (beside(YT_DLP), copy) {
            (Some(app), Some(copy)) => if version(&copy) >= version(&app) { copy } else { app },
            (app, copy) => copy.or(app).unwrap_or_else(|| YT_DLP.into()),
        }
    }).clone()
}

/// YouTube changes often and an old yt-dlp then fails. yt-dlp updates a copy of the app's yt-dlp in
/// the data folder, never the app's own: a signed Mac app must stay unchanged. At most every six hours.
fn update() -> bool {
    {
        let mut last = UPDATED.lock().unwrap_or_else(|e| e.into_inner());
        if last.is_some_and(|t| t.elapsed() < UPDATE_EVERY) {
            return false;
        }
        *last = Some(Instant::now());
    }
    // a yt-dlp on PATH belongs to the computer's owner
    let Some(app) = beside(YT_DLP) else { return false };
    let copy = updated_copy();
    if !copy.is_file() && copy.parent().is_none_or(|d| std::fs::create_dir_all(d).is_err() || std::fs::copy(&app, &copy).is_err()) {
        eprintln!("yt-dlp update not possible: no copy in {}", copy.display());
        return false;
    }
    let before = version(&copy);
    let ok = command(&copy).args(["--ignore-config", "-U"]).output().is_ok_and(|o| o.status.success());
    let after = version(&copy);
    eprintln!("yt-dlp update {}: {before:?} -> {after:?}", if ok { "done" } else { "failed" });
    *PROGRAM.lock().unwrap_or_else(|e| e.into_inner()) = None;
    ok && after.is_some()
}

/// Runs yt-dlp on a link. It tries three ways before it fails: as it is, with QuickJS for YouTube's
/// JavaScript (some formats need it; it is slower), and again after an update of yt-dlp. A refusal by
/// YouTube that comes and goes is retried on the way.
fn run(args: &[&str], url: &str) -> Result<String, String> {
    run_with(false, args, url)
}

/// YouTube sends a video about five times faster to a client that runs its script (measured on
/// 26 December 2026), so a large file starts with QuickJS.
fn run_with(script: bool, args: &[&str], url: &str) -> Result<String, String> {
    let attempt = |js: bool| {
        let mut c = command(&program());
        c.args(["--ignore-config", "--no-warnings", "--no-progress", "--socket-timeout", "15"]);
        if js && let Some(qjs) = beside(QJS) {
            c.arg("--js-runtimes").arg(format!("quickjs:{}", qjs.display()));
        }
        let out = c.args(args).arg("--").arg(url).output().map_err(|e| format!("yt-dlp could not start: {e}"))?;
        if !out.status.success() {
            let err = String::from_utf8_lossy(&out.stderr);
            return Err(err.lines().rfind(|l| !l.trim().is_empty()).unwrap_or("yt-dlp failed").to_owned());
        }
        String::from_utf8(out.stdout).map_err(|e| e.to_string())
    };
    attempt(script)
        .or_else(|err| {
            eprintln!("yt-dlp failed, trying again with QuickJS: {url}: {err}");
            attempt(true)
        })
        .or_else(|err| {
            eprintln!("yt-dlp failed again: {url}: {err}");
            if update() { attempt(true) } else { Err(err) }
        })
}

/// The songs behind a link: one for a song, up to 256 for a playlist. Takes seconds: call it off
/// the frame thread.
pub fn inspect(url: &str) -> Result<Vec<pb::MusicLinkTrack>, String> {
    let json = run(&["--flat-playlist", "-J", "--playlist-end", &MAX_TRACKS.to_string()], url)?;
    let tracks = tracks(&serde_json::from_str(&json).map_err(|e| e.to_string())?);
    if tracks.is_empty() { Err("The link has no songs that can play.".into()) } else { Ok(tracks) }
}

fn tracks(info: &serde_json::Value) -> Vec<pb::MusicLinkTrack> {
    let entries = match info.get("entries").and_then(|e| e.as_array()) {
        Some(list) => list.iter().collect(),
        None => vec![info],
    };
    entries.into_iter().filter_map(|e| {
        let id = e.get("id")?.as_str()?;
        let title = e.get("title").and_then(|t| t.as_str()).unwrap_or(id).trim();
        // a channel's tabs and nested playlists are not songs; private and removed videos cannot play
        let video = e.get("ie_key").is_none_or(|k| *k == "Youtube");
        let ok = video && is_id(id) && !matches!(title, "[Private video]" | "[Deleted video]");
        ok.then(|| pb::MusicLinkTrack {
            url: format!("https://www.youtube.com/watch?v={id}"),
            title: title.chars().filter(|c| !c.is_control()).take(300).collect(),
            seconds: e.get("duration").and_then(|d| d.as_f64()).map(|d| d.round() as u32),
        })
    }).take(MAX_TRACKS).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_playlist_keeps_its_songs_and_drops_what_cannot_play() {
        let info = serde_json::json!({"_type": "playlist", "entries": [
            {"ie_key": "Youtube", "id": "dQw4w9WgXcQ", "title": " Song\u{7} one ", "duration": 212.4},
            {"ie_key": "Youtube", "id": "aaaaaaaaaaa", "title": "[Private video]"},
            {"ie_key": "YoutubeTab", "id": "UCxxxxxxxxxxxxxxxxxxxxxx", "title": "Videos"},
            {"ie_key": "Youtube", "id": "bad id; rm", "title": "x"},
            {"ie_key": "Youtube", "id": "bbbbbbbbbbb", "title": "Live", "duration": null},
        ]});
        let got = tracks(&info);
        assert_eq!(got.iter().map(|t| (t.url.as_str(), t.title.as_str(), t.seconds)).collect::<Vec<_>>(), [
            ("https://www.youtube.com/watch?v=dQw4w9WgXcQ", "Song one", Some(212)),
            ("https://www.youtube.com/watch?v=bbbbbbbbbbb", "Live", None),
        ]);
        let song = serde_json::json!({"id": "dQw4w9WgXcQ", "title": "One", "duration": 60});
        assert_eq!(tracks(&song).len(), 1);
    }

    #[test]
    fn only_youtube_links_are_music_links() {
        use engine::model::is_music_link;
        for ok in ["https://www.youtube.com/watch?v=x&list=y", "https://music.youtube.com/playlist?list=y", "https://youtu.be/x"] {
            assert!(is_music_link(ok), "{ok}");
        }
        for bad in ["http://youtu.be/x", "https://youtube.com.evil.example/x", "https://youtube.com@evil.example/",
            "https://youtu.be/x y", "C:\\music\\song.mp3", "-o https://youtu.be/x"]
        {
            assert!(!is_music_link(bad), "{bad}");
        }
    }

    #[test]
    fn every_kind_of_song_link_names_its_video() {
        for url in ["https://www.youtube.com/watch?v=0bAIVYkDTWM", "https://music.youtube.com/watch?v=0bAIVYkDTWM&list=RDAMVM0bAIVYkDTWM",
            "https://youtu.be/0bAIVYkDTWM?si=abc", "https://m.youtube.com/watch?feature=share&v=0bAIVYkDTWM#t=10",
            "https://www.youtube.com/shorts/0bAIVYkDTWM", "https://www.youtube.com/live/0bAIVYkDTWM?x=1"]
        {
            assert_eq!(video_id(url).as_deref(), Some("0bAIVYkDTWM"), "{url}");
        }
        for url in ["https://www.youtube.com/playlist?list=PL1", "https://youtu.be/short", "https://www.youtube.com/watch?v=../../etc"] {
            assert_eq!(video_id(url), None, "{url}");
        }
    }

    #[test]
    fn the_song_on_air_goes_first_and_a_failed_one_waits() {
        let now = Instant::now();
        let mut q = Queue::default();
        for id in ["aaaaaaaaaaa", "bbbbbbbbbbb", "ccccccccccc"] {
            assert!(q.want(id, Priority::Later, now));
        }
        assert!(!q.want("bbbbbbbbbbb", Priority::Later, now), "asked twice");
        assert!(q.want("ccccccccccc", Priority::Next, now));
        assert_eq!(q.todo, ["ccccccccccc", "aaaaaaaaaaa", "bbbbbbbbbbb"]);
        assert_eq!(q.song("aaaaaaaaaaa"), Song::Coming);

        q.todo.clear();
        q.failed("aaaaaaaaaaa", "HTTP Error 403".into(), now);
        assert_eq!(q.song("aaaaaaaaaaa"), Song::Failed("HTTP Error 403".into()));
        assert!(!q.want("aaaaaaaaaaa", Priority::Later, now + Duration::from_secs(29)), "waits 30 s");
        assert!(!q.want("aaaaaaaaaaa", Priority::Next, now), "the next song waits too");
        assert!(q.want("aaaaaaaaaaa", Priority::Now, now), "the song on air tries at once");
        assert_eq!(q.song("aaaaaaaaaaa"), Song::Coming);
        q.todo.clear();
        q.failed("aaaaaaaaaaa", "again".into(), now);
        assert!(!q.want("aaaaaaaaaaa", Priority::Later, now + Duration::from_secs(119)));
        assert_eq!(q.retry(now), Some(Duration::from_secs(120)), "nobody asks: the booth still tries again");
        assert!(q.todo.is_empty());
        assert_eq!(q.retry(now + Duration::from_secs(120)), None);
        assert_eq!(q.todo, ["aaaaaaaaaaa"]);
        assert_eq!(q.song("aaaaaaaaaaa"), Song::Coming);
        q.todo.clear();
        assert!(q.want("aaaaaaaaaaa", Priority::Later, now + Duration::from_secs(120)));

        q.ready.insert("ddddddddddd".into(), "d.webm".into());
        assert!(!q.want("ddddddddddd", Priority::Now, now));
        assert_eq!(q.song("ddddddddddd"), Song::Ready("d.webm".into()));
    }

    #[test]
    fn a_replaced_playlist_leaves_the_queue_and_a_song_asked_for_elsewhere_stays() {
        let now = Instant::now();
        let mut q = Queue::default();
        let songs = |ids: &[&str]| ids.iter().map(|id| id.to_string()).collect::<HashSet<_>>();
        for id in ["old-song-01", "old-song-02", "old-rundown"] {
            q.want(id, Priority::Later, now);
        }
        q.failed("old-song-03", "HTTP Error 403".into(), now);
        q.plan(songs(&["old-song-01", "old-song-02", "old-song-03"]));
        assert_eq!(q.todo, ["old-song-01", "old-song-02", "old-rundown"]);
        // the operator pastes another playlist that has one of the songs
        q.want("new-song-01", Priority::Later, now);
        q.plan(songs(&["old-song-02", "new-song-01"]));
        assert_eq!(q.todo, ["old-song-02", "old-rundown", "new-song-01"]);
        assert_eq!(q.retry(now), None, "the failed song of the old playlist is not tried again");
    }

    #[test]
    fn a_song_that_should_play_now_comes_first_and_stays_when_its_playlist_is_replaced() {
        let now = Instant::now();
        let mut q = Queue::default();
        let songs = |ids: &[&str]| ids.iter().map(|id| id.to_string()).collect::<HashSet<_>>();
        q.want("old-song-01", Priority::Now, now);
        q.want("old-song-02", Priority::Next, now);
        q.waiting.push("old-song-01".into());
        q.plan(songs(&["old-song-01", "old-song-02"]));
        q.plan(songs(&["new-song-01"]));
        assert_eq!(q.todo, ["old-song-01"], "the booth waits for it");
        q.want("new-song-01", Priority::Next, now);
        assert_eq!(q.next().as_deref(), Some("old-song-01"));
        assert_eq!(q.next().as_deref(), Some("new-song-01"));
        assert_eq!(q.next(), None);
        q.failed("old-song-01", "HTTP Error 403".into(), now);
        q.plan(songs(&["new-song-01"]));
        assert!(matches!(q.song("old-song-01"), Song::Failed(_)), "the one who waits hears the reason");
        q.waiting.clear();
        q.plan(songs(&["new-song-01"]));
        assert!(q.failed.is_empty(), "nobody asks for it any more");
    }

    #[test]
    fn the_clean_up_keeps_songs_in_use_and_finished_files() {
        let dir = std::env::temp_dir().join(format!("mp-music-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let file = |name: &str, days: u64| {
            let path = dir.join(name);
            std::fs::write(&path, b"x").unwrap();
            let at = SystemTime::now() - Duration::from_secs(days * 86_400 + 60);
            std::fs::File::options().write(true).open(&path).unwrap().set_modified(at).unwrap();
            path
        };
        let fresh = file("aaaaaaaaaaa.webm", 0);
        file("bbbbbbbbbbb.webm", 31);
        let going = file("ccccccccccc.webm.part", 0);
        file("ddddddddddd.m4a.part", 2);
        file("notes.txt", 0);
        let found = scan(&dir);
        assert_eq!(found, [("aaaaaaaaaaa".to_owned(), fresh)]);
        assert!(going.exists() && !dir.join("bbbbbbbbbbb.webm").exists() && !dir.join("ddddddddddd.m4a.part").exists());
        std::fs::remove_dir_all(&dir).unwrap();
    }
}

#[cfg(test)]
mod online {
    /// Needs the internet and yt-dlp: cargo test --lib music::online -- --ignored
    #[test]
    #[ignore]
    fn a_youtube_song_is_downloaded_once_and_plays_from_this_computer() {
        let tracks = super::inspect("https://music.youtube.com/watch?v=jNQXAC9IVRw").unwrap();
        assert_eq!(tracks.len(), 1);
        let dir = std::env::temp_dir().join(format!("mp-music-online-{}", std::process::id()));
        let t = std::time::Instant::now();
        let file = super::download(&dir, "jNQXAC9IVRw").unwrap();
        println!("downloaded in {:.1} s: {}", t.elapsed().as_secs_f64(), file.display());
        let source = audio::Source::open(&file, 30.0, false).unwrap();
        assert!(source.duration.is_some_and(|d| (d - 19.0).abs() < 2.0), "{:?} {}", source.duration, source.info);
        assert_eq!(super::scan(&dir), [("jNQXAC9IVRw".to_owned(), file)]);
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
