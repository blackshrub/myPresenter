//! Offline song direction, shared by the preview and the booth. Work in playback
//! order so the same slide can get a different treatment on its return.
use crate::model::{Entrance, RevealDirection, TextMotion};
use crate::song_subjects::SUBJECTS;
use std::collections::{HashMap, HashSet};

pub struct Page<'a> {
    pub section: &'a str,
    pub text: &'a str,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Cue {
    pub section: &'static str,
    /// One consistent backdrop across the arrangement, even with related lyric images.
    pub artwork: Option<&'static str>,
    pub theme: &'static str,
    pub profile: u32,
    pub energy: f32,
    pub motion: TextMotion,
    pub broadcast: TextMotion,
    pub phrase: String,
    pub accent: u32,
    pub continuity: u32,
    pub scene: &'static str,
}

impl Cue {
    /// The ready background this song gets by itself, as a background path.
    pub fn background(&self) -> String {
        self.artwork.and_then(background::current).or_else(|| background::current(self.scene)).unwrap_or_default()
    }

    /// How much of a chorus and of a bridge a background made of layers shows here (0..1).
    pub fn parts(&self) -> [f32; 2] {
        match self.section {
            "chorus" => [1., 0.],
            "lift" => [0.4, 0.],
            "bridge" => [0., 1.],
            _ => [0.; 2],
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
enum Part {
    Intro,
    Verse,
    Lift,
    Chorus,
    Bridge,
    Outro,
    Other,
}

impl Part {
    fn slug(self) -> &'static str {
        match self {
            Self::Intro => "intro",
            Self::Verse | Self::Other => "verse",
            Self::Lift => "lift",
            Self::Chorus => "chorus",
            Self::Bridge => "bridge",
            Self::Outro => "outro",
        }
    }
}

fn part(section: &str) -> Part {
    let label: String = section.chars().filter(char::is_ascii_alphabetic).collect();
    match label.to_ascii_lowercase().as_str() {
        "intro" | "opening" | "pembuka" => Part::Intro,
        "v" | "verse" | "bait" => Part::Verse,
        "pre" | "pc" | "prechorus" | "prereff" | "prareff" | "prarefrain" => Part::Lift,
        "c" | "r" | "chorus" | "ref" | "reff" | "refrain" | "refrein" | "koor" | "finalchorus" => {
            Part::Chorus
        }
        "b" | "bridge" | "jembatan" => Part::Bridge,
        "tag" | "end" | "ending" | "outro" | "coda" | "penutup" => Part::Outro,
        _ => Part::Other,
    }
}

// Infer the first occurrence as well as the return. One line held across
// adjacent slides can just be an overlap, not a refrain.
fn arrangement(pages: &[Page<'_>]) -> Vec<Part> {
    let mut parts: Vec<_> = pages.iter().map(|p| part(p.section)).collect();
    let mut first = HashMap::new();
    for (i, page) in pages.iter().enumerate() {
        if parts[i] != Part::Other {
            continue;
        }
        let repeat = i > 0
            && page
                .text
                .trim()
                .eq_ignore_ascii_case(pages[i - 1].text.trim());
        for line in page.text.lines() {
            let line = line.trim_matches(|c: char| !c.is_alphanumeric());
            if line.len() < 5 {
                continue;
            }
            let at = *first.entry(line.to_ascii_lowercase()).or_insert(i);
            if i > at + 1 || (repeat && i > at) {
                parts[i] = Part::Chorus;
                parts[at] = Part::Chorus;
            }
        }
    }
    // Older song imports may be a single unnamed group with no repeats.
    // Look for a change from narrative to a sung response, keeping the
    // brighter scene through the response instead of flashing on a word.
    if pages.len() >= 4 && parts.iter().all(|p| *p == Part::Other) {
        let pivot = (pages.len().div_ceil(3)..pages.len() - 1).find(|&i| {
            pages[i].text.lines().any(|line| {
                let line = line.trim().to_ascii_lowercase();
                let word = line
                    .split(|c: char| !c.is_alphabetic())
                    .next()
                    .unwrap_or("");
                matches!(
                    word,
                    "bentuklah"
                        | "pakailah"
                        | "penuhilah"
                        | "curahkanlah"
                        | "bersoraklah"
                        | "nyanyikanlah"
                        | "haleluya"
                        | "hallelujah"
                        | "rejoice"
                ) || [
                    "we worship ",
                    "we praise ",
                    "fill my ",
                    "kami sembah ",
                    "kami puji ",
                ]
                .iter()
                .any(|s| line.starts_with(s))
            })
        });
        if let Some(i) = pivot {
            parts[..i].fill(Part::Verse);
            parts[i..].fill(Part::Chorus);
        }
    }
    parts
}

// Whole words only. In particular, English "air" is not necessarily Indonesian
// water, and "tanah" need not mean potter's clay.
fn motifs(text: &str) -> impl Iterator<Item = &'static str> + '_ {
    let mut previous = String::new();
    text.split(|c: char| !c.is_alphabetic())
        .filter(|w| !w.is_empty())
        .filter_map(move |word| {
            let word = word.to_ascii_lowercase();
            let motif = match word.as_str() {
                "bejana" | "bejanamu" | "bejanaku" | "penjunan" | "potter" | "clay" | "vessel" => {
                    "clay-vessel"
                }
                "liat" if previous == "tanah" => "clay-vessel",
                "pemulihan" | "pulihkan" | "pulihkanku" | "dipulihkan" | "memulihkan" | "pulih"
                | "sembuh" | "sembuhkan" | "disembuhkan" | "kesembuhan" | "healing" | "healed"
                | "restore" | "restored" | "restoration" | "brokenness" => "restoration",
                "bersatu" | "kesatuan" | "sehati" | "seia" | "unity" | "united" => "unity",
                "bebas" | "dibebaskan" | "membebaskan" | "pembebasan" | "merdeka"
                | "kemerdekaan" | "freedom" | "liberated" | "free" => "freedom",
                "berserah" | "kuserahkan" | "surrender" | "surrendered" => "surrender",
                "anugerah" | "anugerahmu" | "anugrah" | "anugrahmu" | "kasihkarunia" | "rahmat"
                | "rahmatmu" | "grace" | "mercy" => "grace",
                "karunia" if previous == "kasih" => "grace",
                "setia" | "setiamu" | "kesetiaan" | "kesetiaanmu" | "faithful" | "faithfulness" => {
                    "faithfulness"
                }
                "damai" | "damaimu" | "kedamaian" | "sejahtera" | "peace" | "peaceful" => "peace",
                "syukur" | "bersyukur" | "syukurku" | "gratitude" | "thanksgiving" | "thanks"
                | "thankful" => "gratitude",
                "kasih" if matches!(previous.as_str(), "terima" | "rima") => "gratitude",
                "kasih" | "kasihmu" | "cinta" | "cintamu" | "mengasihi" | "love" | "loved" => {
                    "love"
                }
                "laut" | "lautan" | "samudera" | "samudra" | "gelombang" | "ombak" | "badai"
                | "sea" | "ocean" | "oceans" | "waves" | "storm" => "sea",
                "perlindungan" | "perlindunganku" | "berlindung" | "naungan" | "benteng"
                | "bentengku" | "refuge" | "shelter" | "fortress" => "refuge",
                "fajar" | "mentari" | "pagi" | "dawn" | "sunrise" | "morning" => "dawn",
                "hidup" | "kehidupan" if previous == "air" => "living-water",
                "air" if previous == "mata" => "living-water",
                "sungai" | "sumur" | "water" | "waters" | "river" | "fountain" => "living-water",
                "kemuliaan" | "kemuliaanmu" | "mulia" | "takhta" | "glory" | "glorious"
                | "throne" => "glory",
                "salib" | "salibmu" | "salibnya" | "disalib" | "disalibkan" | "golgota"
                | "cross" | "calvary" => "cross",
                "langit" | "sorga" | "surga" | "bintang" | "heaven" | "heavens" | "stars"
                | "sky" => "heavens",
                "gurun" | "belantara" | "desert" | "wilderness" => "wilderness",
                "api" | "nyala" | "berkobar" | "fire" | "flame" => "fire",
                "taman" | "bunga" | "eden" | "garden" | "flowers" => "garden",
                "malam" | "gelap" | "kegelapan" | "night" | "darkness" => "night",
                "gunung" | "bukit" | "mountain" | "mountains" | "hills" => "mountain",
                "sukacita" | "bersukacita" | "gembira" | "gembiralah" | "bersorak"
                | "bersoraklah" | "menari" | "joy" | "joyful" | "rejoice" | "celebrate"
                | "dance" => "celebration",
                "terang" | "terangmu" | "cahaya" | "sinar" | "light" | "shine" => "light",
                _ => "",
            };
            previous = word;
            (!motif.is_empty()).then_some(motif)
        })
}

type Scores = HashMap<&'static str, usize>;

fn dominant(scores: &Scores) -> Option<&'static str> {
    // Break ties consistently across live and preview processes.
    scores
        .iter()
        // Prefer a specific image over the generic word "love" in a tie.
        .map(|(&name, &count)| (count, name != "love", name))
        .max()
        .map(|(_, _, name)| name)
}

// Read a complete phrase before its individual words. A tear ("air mata")
// and a spring ("mata air") involve water but tell very different stories.
fn subjects(text: &str, mut found: impl FnMut(&'static str, &'static str, usize)) {
    type Entry = (&'static str, (&'static str, &'static str));
    static INDEX: std::sync::LazyLock<HashMap<&str, Vec<Entry>>> = std::sync::LazyLock::new(|| {
        let mut index = HashMap::<_, Vec<_>>::new();
        for &(name, parent, phrases) in SUBJECTS {
            for phrase in phrases.split(',') {
                let first = phrase.split(' ').next().unwrap();
                index
                    .entry(first)
                    .or_default()
                    .push((phrase, (name, parent)));
            }
        }
        index
            .into_iter()
            .map(|(first, mut entries)| {
                entries.sort_by_key(|e| std::cmp::Reverse(e.0.len()));
                (first, entries)
            })
            .collect()
    });
    for line in text.lines() {
        let lower = line.to_ascii_lowercase();
        let normalized = lower
            .split(|c: char| !c.is_alphabetic())
            .filter(|word| !word.is_empty())
            .collect::<Vec<_>>()
            .join(" ");
        let mut rest = normalized.as_str();
        while !rest.is_empty() {
            let (word, next) = rest.split_once(' ').unwrap_or((rest, ""));
            let hit = INDEX.get(word).and_then(|entries| {
                entries.iter().find(|(phrase, _)| {
                    rest.strip_prefix(phrase)
                        .is_some_and(|s| s.is_empty() || s.starts_with(' '))
                })
            });
            if let Some(&(phrase, (name, parent))) = hit {
                let weight = if matches!(
                    phrase,
                    "raja"
                        | "king"
                        | "kings"
                        | "nama mu"
                        | "nama yesus"
                        | "your name"
                        | "name of jesus"
                        | "hati ku"
                        | "bapa ku"
                ) {
                    1
                } else if phrase.contains(' ') {
                    4
                } else if matches!(
                    name,
                    "heart" | "name" | "infinite" | "summit" | "father" | "holy" | "hope"
                ) {
                    1
                } else {
                    2
                };
                found(name, parent, weight);
                rest = rest[phrase.len()..].trim_start();
            } else {
                rest = next;
            }
        }
    }
}

fn themes(
    title: &str,
    pages: &[Page<'_>],
    parts: &[Part],
    profile: u32,
) -> (Option<&'static str>, Vec<&'static str>) {
    // An explicit image in the title (e.g. Bagaikan Bejana) anchors the whole arrangement.
    // A song about sacrificial love needs both ideas. Never infer the cross
    // from an isolated reference to death, blood or love.
    let title_theme = motifs(title).min_by_key(|&m| match m {
        "cross" => 0,
        "love" => 2,
        _ => 1,
    });
    // A named image outranks a passing metaphor in the verse. Do not
    // replace a concrete title (such as clay) with a generic word like heart.
    let mut title_art = None;
    subjects(title, |name, parent, strength| {
        if (title_theme.is_none_or(|t| t == parent || t == "love") || strength >= 4)
            && title_art.is_none_or(|(_, _, n)| strength > n)
        {
            title_art = Some((name, parent, strength));
        }
    });
    if let Some((name, parent, strength)) = title_art
        && (strength > 1 || title_theme == Some(parent) || matches!(name, "crown" | "name"))
    {
        return (Some(name), vec![parent; pages.len()]);
    }
    if title_theme.is_none() || title_theme == Some("love") {
        let mut blood = false;
        let mut sacrifice = false;
        for word in pages
            .iter()
            .flat_map(|p| p.text.split(|c: char| !c.is_alphabetic()))
        {
            match word.to_ascii_lowercase().as_str() {
                "darah" | "darahmu" | "blood" => blood = true,
                "mati" | "menggantikan" | "korban" | "pengorbanan" | "died" | "sacrifice"
                | "crucified" => sacrifice = true,
                _ => {}
            }
        }
        if blood && sacrifice {
            return (Some("cross"), vec!["cross"; pages.len()]);
        }
    }
    let mut song = Scores::new();
    let mut details = Scores::new();
    let mut praise = Scores::new();
    let mut sections: HashMap<Part, Scores> = HashMap::new();
    let mut seen = HashSet::new();
    for (page, &part) in pages.iter().zip(parts) {
        for line in page.text.lines() {
            let line = line.trim();
            if line.is_empty() || !seen.insert((part, line.to_ascii_lowercase())) {
                continue;
            }
            for motif in motifs(line) {
                *song.entry(motif).or_default() += 2;
                *sections.entry(part).or_default().entry(motif).or_default() += 1;
            }
            subjects(line, |name, parent, strength| {
                let weight = strength * if part == Part::Chorus { 2 } else { 1 };
                // A passing "your name" or "King" in a refrain must not
                // eclipse the concrete image that the song is about.
                if strength == 1 && title_theme != Some(parent) {
                    if matches!(name, "name" | "crown") {
                        *praise.entry(name).or_default() += weight;
                    }
                    return;
                }
                *song.entry(parent).or_default() += weight;
                *details.entry(name).or_default() += weight;
            });
        }
    }
    // A broad title such as “Hope” is useful only if the lyric supplies
    // no clearer subject. A concrete image in the refrain wins instead.
    if title_theme.is_none() && song.is_empty() {
        if let Some((name, parent, _)) = title_art {
            return (Some(name), vec![parent; pages.len()]);
        }
        if let Some(name) = dominant(&praise) {
            return (Some(name), vec!["glory"; pages.len()]);
        }
    }
    let subject = title_theme.or_else(|| dominant(&song));
    let artwork = subject.map(|parent| {
        // Only refine within the chosen theme. Prefer the lyric that
        // explains the image over an unrelated, equally frequent detail.
        SUBJECTS
            .iter()
            .filter(|(_, family, _)| *family == parent)
            .filter_map(|(name, _, _)| details.get(name).map(|score| (score, *name)))
            .max()
            .map_or(parent, |(_, name)| name)
    });
    if let Some(theme) = title_theme {
        return (artwork, vec![theme; pages.len()]);
    }
    let main = subject.unwrap_or(match profile {
        2 => "refuge",
        3 => "glory",
        4 => "heavens",
        5 | 6 => "celebration",
        7 => "mountain",
        8 => "garden",
        9 => "living-water",
        10 => "dawn",
        _ => "light",
    });
    // Keep related images together, avoiding a new setting for every lyric.
    let family: &[&str] = match main {
        "sea" | "living-water" => &["sea", "living-water"],
        "night" | "dawn" | "light" => &["night", "dawn", "light"],
        "glory" | "heavens" => &["glory", "heavens", "light"],
        "wilderness" | "mountain" => &["wilderness", "mountain"],
        _ => &[],
    };
    let images = parts
        .iter()
        .map(|p| {
            sections
                .get(p)
                .and_then(dominant)
                .filter(|t| family.contains(t))
                .unwrap_or(main)
        })
        .collect();
    (artwork, images)
}

// Score whole words. A title is stronger evidence than one line and a copied
// chorus shouldn't drown out the rest of the song.
fn score(text: &str, weight: usize, scores: &mut [usize; 11]) {
    for word in text.split(|c: char| !c.is_alphabetic()) {
        let style = match word.to_ascii_lowercase().as_str() {
            "intimate" | "dekat" | "peluk" | "rindu" | "merindukan" | "longing" | "embrace"
            | "near" => 1,
            "prayer" | "pray" | "surrender" | "kneel" | "doa" | "berdoa" | "berserah"
            | "serahkan" | "kuserahkan" | "ampuni" | "sujud" => 2,
            "majesty" | "majestic" | "glory" | "glorious" | "throne" | "megah" | "mulia"
            | "kemuliaan" | "takhta" | "agung" => 3,
            "hymn" | "hymnal" | "himne" | "gita" | "kidung" | "kj" | "pkj" | "nkb" => 4,
            "joy" | "joyful" | "rejoice" | "celebrate" | "dance" | "sukacita" | "bersukacita"
            | "sorak" | "bersorak" | "bersoraklah" | "menari" | "girang" | "gembira"
            | "gembiralah" => 5,
            "gospel" | "clap" | "shout" | "stomp" | "tepuk" | "bertepuk" | "berlompat"
            | "lompat" => 6,
            "victory" | "triumph" | "victorious" | "overcome" | "menang" | "kemenangan"
            | "pemenang" | "bangkit" | "dahsyat" => 7,
            "acoustic" | "akustik" | "unplugged" => 8,
            "soaking" | "stillness" | "still" | "rest" | "teduh" | "hening" | "tenang" | "diam" => {
                9
            }
            "crescendo" | "climax" | "klimaks" => 10,
            _ => continue,
        };
        scores[style] += weight;
    }
}

fn infer(title: &str, pages: &[Page<'_>], parts: &[Part]) -> u32 {
    let mut scores = [0; 11];
    score(title, 4, &mut scores);
    // An arrangement noted in the title takes priority over lyric vocabulary.
    if scores[8] > 0 {
        return 8;
    }
    if scores[4] > 0 {
        return 4;
    }
    let mut seen = HashSet::new();
    for page in pages {
        if seen.insert(page.text.trim()) {
            score(page.text, 1, &mut scores);
        }
    }
    let mut style = 1;
    for i in 2..scores.len() {
        if scores[i] > scores[style] {
            style = i;
        }
    }
    if scores[style] == 0 && parts.contains(&Part::Bridge) && parts.contains(&Part::Chorus) {
        return 10;
    }
    style as u32
}

// Base energy, one continuous scene, and a small family of entrances for
// quiet passages, verse, lift, refrain and peak, respectively.
fn palette(profile: u32) -> (f32, &'static str, [Entrance; 5]) {
    use Entrance::*;
    match profile {
        2 => (
            0.21,
            "sacred-dust",
            [Fade, Words, FocusWords, UnveilLines, Rise],
        ),
        3 => (
            0.42,
            "heavenly-light",
            [ZoomLines, Rise, CurtainLines, GatherLines, LightSweep],
        ),
        4 => (
            0.25,
            "stained-glass",
            [Fade, ZoomLines, Rise, UnveilLines, CurtainLines],
        ),
        5 => (
            0.62,
            "golden-dawn",
            [Rise, PopWords, Characters, WaveCharacters, ScatterLetters],
        ),
        6 => (
            0.68,
            "aurora",
            [Lines, SwingWords, SlideLines, BounceWords, WaveCharacters],
        ),
        7 => (
            0.65,
            "ember",
            [Lines, FoldWords, SlideLines, ElasticLines, LightSweep],
        ),
        8 => (0.31, "silk", [Fade, Lines, Rise, FocusWords, Words]),
        9 => (
            0.15,
            "deep-waters",
            [
                Fade,
                FocusCharacters,
                FocusWords,
                CascadeLetters,
                GatherLines,
            ],
        ),
        10 => (
            0.36,
            "infinite-horizon",
            [Fade, FocusWords, UnveilLines, Rise, LightSweep],
        ),
        _ => (
            0.28,
            "celestial",
            [Fade, FocusWords, Rise, FocusCharacters, UnveilLines],
        ),
    }
}

// Automatically chosen reveals keep each word intact, in reading order.
// Manually selected profiles retain their full expressive palette.
fn readable(effect: Entrance, profile: u32) -> Entrance {
    use Entrance::*;
    match effect {
        FocusCharacters => Words,
        Characters => SlideLines,
        WaveCharacters if profile == 6 => ElasticLines,
        WaveCharacters => BounceWords,
        ScatterLetters => ElasticLines,
        CascadeLetters | UnveilLines => ZoomLines,
        LightSweep if profile == 7 => BounceWords,
        LightSweep if profile == 3 => ZoomLines,
        LightSweep => GatherLines,
        CurtainLines => FocusWords,
        FoldWords => PopWords,
        other => other,
    }
}

fn entrance(effect: Entrance, fast: bool) -> TextMotion {
    use Entrance::*;
    let duration_ms = match effect {
        Fade => 650,
        Rise => 950,
        Lines => 340,
        Words => 1440,
        Characters => 540,
        FocusCharacters => 1800,
        FocusWords => 1280,
        PopWords => 480,
        WaveCharacters => 620,
        SlideLines => 440,
        ZoomLines => 1100,
        LightSweep => 1640,
        UnveilLines => 1220,
        CurtainLines => 1050,
        GatherLines => 1480,
        CascadeLetters => 1350,
        SwingWords => 660,
        BounceWords => 580,
        FoldWords => 530,
        ScatterLetters => 760,
        ElasticLines => 520,
        None | Off | Carousel => 0,
    };
    let direction = match effect {
        Characters | WaveCharacters | FoldWords | ScatterLetters => RevealDirection::Center,
        _ => RevealDirection::Start,
    };
    TextMotion {
        entrance: effect,
        duration_ms: if fast {
            duration_ms.min(660)
        } else {
            duration_ms
        },
        direction,
        ..Default::default()
    }
}

// Prefer the song title as sung, then a short exclamation. Always borrow an
// actual span of one line so case, punctuation and Unicode offsets survive.
fn emphasis<'a>(title: &str, text: &'a str) -> &'a str {
    let mut anchor = "";
    for line in text.lines() {
        // ASCII folding keeps UTF-8 byte offsets unchanged, including when a
        // non-ASCII apostrophe or other punctuation precedes the title.
        if !title.is_empty() {
            for (at, _) in line.to_ascii_lowercase().match_indices(title) {
                let end = at + title.len();
                if !line[..at].ends_with(char::is_alphanumeric)
                    && !line[end..].starts_with(char::is_alphanumeric)
                {
                    return &line[at..end];
                }
            }
        }
        if anchor.is_empty() {
            for word in line.split(|c: char| !c.is_alphabetic()) {
                if matches!(
                    word.to_ascii_lowercase().as_str(),
                    "hallelujah"
                        | "haleluya"
                        | "amen"
                        | "amin"
                        | "hosanna"
                        | "hosana"
                        | "holy"
                        | "kudus"
                        | "yesus"
                        | "jesus"
                        | "victory"
                        | "menang"
                        | "berserah"
                ) {
                    anchor = word;
                    break;
                }
            }
        }
    }
    anchor
}

fn transition(previous: &str, text: &str, same_part: bool, level: usize, linger: bool) -> u32 {
    if previous.is_empty() || text.is_empty() {
        return 0;
    }
    let lines: HashSet<_> = previous
        .lines()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect();
    if text.lines().any(|line| lines.contains(line.trim())) {
        return 2;
    }
    if previous
        .split_whitespace()
        .zip(text.split_whitespace())
        .take_while(|(a, b)| a == b)
        .take(2)
        .count()
        == 2
    {
        return 1;
    }
    if linger && level == 0 {
        5
    } else if same_part {
        6
    } else if level >= 3 {
        4
    } else {
        3
    }
}

/// Profile 0 follows the song. Explicit profiles change the overall mood but
/// still adapt to section order, returns and reading load.
pub fn plan(title: &str, pages: &[Page<'_>], profile: u32) -> Vec<Cue> {
    let title = title.trim();
    let hook_title = if (3..=48).contains(&title.len()) {
        title.to_ascii_lowercase()
    } else {
        String::new()
    };
    let parts = arrangement(pages);
    let automatic = !(1..=10).contains(&profile);
    let profile = if automatic {
        infer(title, pages, &parts)
    } else {
        profile
    };
    let (artwork, themes) = themes(title, pages, &parts, profile);
    let (base, scene, effects) = palette(profile);
    // Anchor the palette for the entire song even when a related image
    // appears in another section. Only the intensity changes on a take.
    let scene = match (automatic, themes.first().copied().unwrap_or("")) {
        (true, "living-water" | "sea") => "deep-waters",
        (true, "fire") => "ember",
        (true, "mountain" | "wilderness") if profile != 7 => "infinite-horizon",
        (true, "dawn" | "night") => "golden-dawn",
        (true, "clay-vessel" | "surrender") => "sacred-dust",
        (true, "restoration") => "stained-glass",
        (true, "love" | "unity") => "silk",
        (true, "peace" | "grace") => "deep-waters",
        (true, "faithfulness") => "celestial",
        (true, "freedom") => "infinite-horizon",
        (true, "glory" | "heavens") if profile != 4 => "heavenly-light",
        _ => scene,
    };
    let fast = matches!(profile, 5..=7);
    let mut visits = HashMap::new();
    let mut cues: Vec<Cue> = Vec::with_capacity(pages.len());
    let mut previous = "";
    let mut last_part = Part::Other;
    let mut refrain = 0;
    for (i, page) in pages.iter().enumerate() {
        let part = parts[i];
        let text = page.text.trim();
        let visit = visits.entry((part, text)).or_insert(0_u32);
        *visit += 1;
        let repeated = *visit > 1;
        if part == Part::Chorus && part != last_part {
            refrain += 1;
        }
        // Keep complex scripts and crowded slides intact. They should be
        // legible immediately without animating individual glyphs.
        let length = text.chars().count();
        let whole = length > 70
            || text.lines().count() > 3
            || text.chars().any(|c| {
                c > '\u{024f}' && (c.is_alphabetic() || ('\u{0300}'..='\u{036f}').contains(&c))
            });
        let anchor = if whole {
            ""
        } else {
            emphasis(&hook_title, text)
        };
        let hook = !anchor.is_empty() && anchor.eq_ignore_ascii_case(title);
        let level = match part {
            Part::Intro | Part::Outro => 0,
            Part::Lift => 2,
            Part::Chorus if repeated || refrain > 1 => 4,
            Part::Chorus => 3,
            Part::Bridge if repeated => 4,
            Part::Bridge => 2,
            Part::Other if repeated && (hook || *visit >= 3) => 4,
            Part::Other if repeated || hook => 3,
            Part::Other if profile == 10 && i > 0 => 1 + i * 4 / pages.len(),
            _ => 1,
        };
        let build = if profile == 10 {
            i as f32 / pages.len() as f32 * 0.25
        } else {
            0.
        };
        let boost = [-0.14, 0., 0.09, 0.17, 0.25][level];
        let energy = if text.is_empty() {
            0.
        } else {
            let lift = if level == 0 {
                0.
            } else {
                build + 0.04 * (*visit - 1).min(3) as f32
            };
            (base + boost + lift).min(1.)
        };
        let effect = if text.is_empty() {
            Entrance::Off
        } else if whole && fast {
            Entrance::Lines
        } else if whole {
            Entrance::Fade
        } else if automatic {
            readable(effects[level], profile)
        } else {
            effects[level]
        };
        let mut motion = entrance(effect, fast);
        if length > 42 {
            motion.duration_ms = motion.duration_ms.min(960);
        }
        let mut broadcast = entrance(
            if text.is_empty() {
                Entrance::Off
            } else if energy >= 0.75 {
                Entrance::Rise
            } else {
                Entrance::Fade
            },
            fast,
        );
        broadcast.duration_ms =
            (motion.duration_ms * 4 / 5).min(if fast || whole { 280 } else { 440 });
        let continuity = transition(
            previous,
            text,
            last_part == part,
            level,
            cues.last().is_some_and(|c| c.accent != 0),
        );
        let phrase = if (level >= 3 || pages.len() == 1 || part == Part::Outro) && continuity != 2 {
            anchor
        } else {
            ""
        };
        let accent = if phrase.is_empty() {
            0
        } else if part == Part::Outro {
            5
        } else {
            match profile {
                2 | 9 => 6,
                3 | 7 => 4,
                5 | 6 => 3,
                4 | 8 => 2,
                _ => 1,
            }
        };
        cues.push(Cue {
            section: part.slug(),
            artwork,
            theme: themes[i],
            profile,
            energy,
            motion,
            broadcast,
            phrase: phrase.to_string(),
            accent,
            continuity,
            scene,
        });
        previous = text;
        last_part = part;
    }
    cues
}

#[cfg(test)]
mod tests {
    use super::*;

    fn page<'a>(section: &'a str, text: &'a str) -> Page<'a> {
        Page { section, text }
    }

    #[test]
    fn learns_from_title_or_lyrics_in_both_languages_without_partial_word_matches() {
        for (title, line, style) in [
            ("", "Mahkota kehidupan", 1),
            ("", "Ku berserah dalam doa", 2),
            ("", "Glory to the King on the throne", 3),
            ("KJ 12", "Sukacita melimpah", 4),
            ("", "Bersorak, menari!", 5),
            ("", "Clap and shout!", 6),
            ("", "Kemenangan di tangan-Mu", 7),
            ("Victory (Acoustic)", "We overcome", 8),
            ("", "Tenang dan teduh", 9),
        ] {
            let result = plan(title, &[page("", line)], 0);
            assert_eq!(result[0].profile, style, "{line}");
        }
        let repeated: Vec<_> = (0..20).map(|_| page("C", "Clap!")).collect();
        // A single passing image in a verse must not dominate the whole song.
        for title in ["Hai Dunia Gembiralah", "Joy to the World"] {
            let cues = plan(title, &[page("Bait", "Laut dan gunung")], 0);
            assert_eq!(
                (cues[0].theme, cues[0].scene),
                ("celebration", "golden-dawn")
            );
        }
        assert_eq!(plan("I Surrender", &repeated, 0)[0].profile, 2);
        assert_eq!(plan("I Surrender", &repeated, 6)[0].profile, 6);
    }

    #[test]
    fn follows_the_arrangement_and_builds_repeated_refrains_then_releases() {
        let pages = [
            page("Bait 1", "Kau di sini"),
            page("[Pre-Chorus]", "Bernyanyi bersama"),
            page("Reff", "YESUS,"),
            page("Reff", "Kau hidup"),
            page("Bridge", "Selamanya"),
            page("Reff", "YESUS,"),
            page("Reff", "Kau hidup"),
            page("Coda", "Amin."),
        ];
        let cues = plan("Yesus", &pages, 0);
        assert_eq!(cues.len(), pages.len());
        assert_eq!(cues, plan("Yesus", &pages, 0));
        assert!(
            cues.iter()
                .all(|cue| cue.profile == 10 && cue.scene == cues[0].scene)
        );
        assert!(cues[0].energy < cues[1].energy && cues[1].energy < cues[2].energy);
        assert!(cues[2].energy < cues[5].energy && cues[3].energy < cues[6].energy);
        assert_ne!(cues[2].motion, cues[5].motion);
        assert!(cues[7].energy < cues[0].energy);
        assert_eq!(cues[2].phrase, "YESUS");
        assert_ne!(cues[2].accent, 0);
        assert_eq!(cues[7].accent, 5);
    }

    #[test]
    fn unlabelled_hooks_and_shared_lines_keep_the_exact_text() {
        assert_eq!(emphasis("rise", "Sunrise, then “RISE”"), "RISE");
        assert_eq!(emphasis("rise", "Sunrise"), "");
        let pages = [
            page("", "Our song begins"),
            page("", "We sing together!\nA new song"),
            page("", "We sing forever"),
            page("", "We sing forever\nAmen"),
            page("", "We sing together!\nA new song"),
        ];
        let cues = plan("WE SING TOGETHER", &pages, 0);
        assert_eq!(cues[0].continuity, 0);
        assert_eq!(cues[1].phrase, "We sing together");
        assert_eq!(cues[2].continuity, 1);
        assert_eq!(cues[3].continuity, 2);
        assert!(cues[4].energy > cues[1].energy);
        for (page, cue) in pages.iter().zip(cues) {
            assert!(page.text.contains(&cue.phrase));
            assert_eq!(cue.phrase.is_empty(), cue.accent == 0);
        }
    }

    #[test]
    fn dense_lyrics_and_complex_scripts_stay_together_blanks_reset_continuity() {
        assert!(plan("", &[], 0).is_empty());
        let pages = [
            page("Chorus", "Alleluia\nKudus\nHoly\nAmin"),
            page("", " \n "),
            page("Chorus", "祢是我的盼望"),
        ];
        for profile in [2, 5] {
            let cues = plan("", &pages, profile);
            assert_eq!(cues[1].motion.entrance, Entrance::Off);
            assert_eq!(cues[1].broadcast.entrance, Entrance::Off);
            assert_eq!(cues[1].energy, 0.);
            assert_eq!(cues[2].continuity, 0);
            for cue in [&cues[0], &cues[2]] {
                assert!(matches!(
                    cue.motion.entrance,
                    Entrance::Fade | Entrance::Lines
                ));
                assert_eq!(cue.accent, 0);
                assert!(cue.broadcast.duration_ms <= 280);
            }
        }
    }

    #[test]
    fn title_anchors_a_single_visual_story_while_the_refrain_gains_energy() {
        let pages = [
            page("Intro", ""),
            page("Bait 1", "Angkat mata ke langit"),
            page("Pra Reff", "Menjelang pagi"),
            page("Refrein", "Kemuliaan-Mu"),
            page("Bridge", "Bersinar di gunung"),
            page("Coda", "Dalam terang"),
        ];
        let cues = plan("Bagaikan Bejana", &pages, 0);
        assert_eq!(
            cues.iter().map(|cue| cue.section).collect::<Vec<_>>(),
            ["intro", "verse", "lift", "chorus", "bridge", "outro"]
        );
        assert!(
            cues.iter()
                .all(|cue| cue.theme == "clay-vessel" && cue.scene == cues[0].scene)
        );
        assert!(cues[3].energy > cues[1].energy);
        for (title, theme) in [
            ("Potter's Clay", "clay-vessel"),
            ("Tanah Liat", "clay-vessel"),
            ("Air Kehidupan", "living-water"),
            ("My Refuge", "refuge"),
            ("Di Salib-Mu", "cross"),
            ("Oceans", "sea"),
        ] {
            assert_eq!(plan(title, &pages, 0)[0].theme, theme);
        }
    }

    #[test]
    fn every_subject_has_a_distinct_key_and_a_reachable_image() {
        use crate::song_subjects::THEMES;
        let art: Vec<_> = THEMES.iter().copied().chain(SUBJECTS.iter().map(|s| s.0)).collect();
        assert_eq!(art.iter().collect::<HashSet<_>>().len(), art.len());
        for key in art {
            let id = background::current(key).unwrap_or_else(|| panic!("{key} has no background"));
            assert!(background::ready(&id[background::PATH.len()..]).is_some(), "{id}");
        }
        for &(key, parent, phrases) in SUBJECTS {
            assert!(THEMES.contains(&parent));
            assert!(
                phrases.split(',').any(|phrase| {
                    plan(phrase, &[page("Verse", "Amin")], 0)[0].artwork == Some(key)
                }),
                "{key}"
            );
        }
    }

    #[test]
    fn images_come_from_the_words_and_not_the_playback_order() {
        let five = [
            ("Tuhan", "Kau putuskan belenggu", "chains"),
            ("Tuhan", "Menanti dalam doa", "incense"),
            ("Tuhan", "Kau tuntun di padang rumput", "shepherd"),
            ("Tuhan", "Bersatu, satu suara", "choir"),
            ("Tuhan", "Batu karang yang teguh", "rock"),
        ];
        for (title, line, image) in five.into_iter().chain([
            ("Atas Bukit Jauh + SalibNya", "Berdirilah", "cross"),
            ("Anugrah Terbesar", "Kutinggikan nama-Mu", "grace"),
            ("Tuhan", "Mata air, kupuji nama-Mu", "spring"),
            ("Tuhan", "Kami angkat nama-Mu", "name"),
            ("Dalam Air Mata", "Kau memulihkan", "tears"),
            ("Mata Air", "Terus memancar", "spring"),
            ("Tears", "Through the night", "tears"),
            ("Mahkota duri", "Raja di atas segala raja", "thorns"),
            ("The empty tomb", "Victory", "empty-tomb"),
            ("Pengharapan", "Dalam badai", "storm"),
            ("Dalam naungan sayap-Mu", "Terbang tinggi", "shelter-wings"),
            ("Tuhan", "In the valley of shadow", "valley"),
        ]) {
            let pages = [
                page("Verse", "Kau di sini"),
                page("Chorus", line),
                page("Chorus", line),
            ];
            for profile in [0, 2, 6] {
                let cues = plan(title, &pages, profile);
                assert!(
                    cues.iter().all(|c| c.artwork == Some(image)),
                    "{title} / {line}: {:?}",
                    cues[0].artwork
                );
            }
        }
        assert_eq!(
            plan("", &[page("Bait", "Tak pernah sendiri")], 0)[0].artwork,
            None
        );
        assert_eq!(
            plan("", &[page("Verse", "Unbroken melody")], 0)[0].artwork,
            None
        );
    }

    #[test]
    fn artwork_follows_meaning_and_keeps_one_setting_for_the_song() {
        for (text, key) in [
            ("Pulihkan hatiku", "restoration"),
            ("United", "unity"),
            ("Bebas", "freedom"),
            ("I surrender", "surrender"),
            ("Kasih karunia", "grace"),
            ("Faithful", "faithfulness"),
            ("Love", "love"),
            ("Damai", "peace"),
            ("Terima kasih", "gratitude"),
        ] {
            assert_eq!(plan("", &[page("Verse", text)], 0)[0].artwork, Some(key));
            assert!(background::current(key).is_some());
        }
        let pages = [
            page("Verse", "Darah mengalir"),
            page("Chorus", "Pengorbanan"),
            page("Bridge", "Glory"),
        ];
        assert!(
            plan("Bukti Kasih-Mu", &pages, 0)
                .iter()
                .all(|c| c.artwork == Some("cross"))
        );
        assert_eq!(
            plan("Bukti Kasih-Mu", &pages[..1], 0)[0].artwork,
            Some("love")
        );
        assert_eq!(plan("", &[page("Verse", "Amin")], 0)[0].artwork, None);
    }

    #[test]
    fn repeated_unlabelled_lines_mark_both_refrains_and_related_images_can_change() {
        let pages = [
            page("", "Through the night"),
            page("Group 2", "Fajar menyingsing!\nKau ada"),
            page("", "Out of darkness"),
            page("", "FAJAR MENYINGSING\nKau nyata"),
            page("Bait", "Fajar menyingsing"),
        ];
        let cues = plan("Hope", &pages, 0);
        assert_eq!(
            cues.iter().map(|cue| cue.section).collect::<Vec<_>>(),
            ["verse", "chorus", "verse", "chorus", "verse"]
        );
        assert_eq!(cues[0].theme, "night");
        assert_eq!(cues[1].theme, "dawn");
        assert!(cues.iter().all(|c| c.artwork == Some("dawn")));
        assert!(cues[3].energy > cues[1].energy);
        assert_eq!(cues, plan("Hope", &pages, 0));
        let overlap = [page("", "One\nShared line"), page("", "Shared line\nTwo")];
        assert!(plan("", &overlap, 0).iter().all(|c| c.section == "verse"));
    }

    #[test]
    fn an_ungrouped_response_lifts_once_and_labelled_verses_stay_quiet() {
        let mut pages = ["Tanah liat", "Dalam sunyi", "Pakailah aku", "Hingga akhir"]
            .map(|text| page("Group", text));
        let cues = plan("Tanah liat", &pages, 0);
        assert_eq!(
            cues.iter().map(|c| c.section).collect::<Vec<_>>(),
            ["verse", "verse", "chorus", "chorus"]
        );
        assert!(cues[2].energy > cues[0].energy);
        for p in &mut pages {
            p.section = "Verse 1";
        }
        assert!(
            plan("Tanah liat", &pages, 0)
                .iter()
                .all(|c| c.section == "verse")
        );
        assert_eq!(plan("Oceans", &pages, 0)[0].scene, "deep-waters");
    }

    #[test]
    fn automatic_profiles_reveal_complete_words_in_reading_order() {
        use Entrance::*;
        let pages = [
            page("Intro", "Open"),
            page("Verse", "Sing"),
            page("Pre", "Lift"),
            page("Chorus", "Together"),
            page("Chorus", "Together"),
        ];
        for title in [
            "Near",
            "Prayer",
            "Majesty",
            "Hymn",
            "Joy",
            "Gospel",
            "Victory",
            "Acoustic",
            "Soaking",
            "Crescendo",
        ] {
            let cues = plan(title, &pages, 0);
            assert_ne!(cues[3].motion, cues[4].motion, "{title}");
            for cue in cues {
                assert_eq!(cue.motion.direction, RevealDirection::Start);
                assert!(matches!(
                    cue.motion.entrance,
                    Fade | Rise
                        | Lines
                        | Words
                        | FocusWords
                        | PopWords
                        | SlideLines
                        | ZoomLines
                        | GatherLines
                        | SwingWords
                        | BounceWords
                        | ElasticLines
                ));
            }
        }
    }

    #[test]
    fn profiles_use_all_entrances_with_a_quieter_broadcast() {
        let pages = [
            page("Intro", "Open"),
            page("Verse", "Sing"),
            page("Pre", "Lift"),
            page("Chorus", "Together"),
            page("Chorus", "Together"),
        ];
        let mut effects = vec![];
        for profile in 1..=10 {
            for cue in plan("", &pages, profile) {
                assert_eq!(cue.profile, profile);
                assert!((0.0..=1.0).contains(&cue.energy));
                assert!(matches!(
                    cue.broadcast.entrance,
                    Entrance::Fade | Entrance::Rise
                ));
                assert!(cue.broadcast.duration_ms < cue.motion.duration_ms);
                if !effects.contains(&cue.motion.entrance) {
                    effects.push(cue.motion.entrance);
                }
            }
        }
        assert_eq!(effects.len(), 21);
    }
}
