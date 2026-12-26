//! The names of song sections in the languages churches paste lyrics in: "Reff", "Coro", "2. Strophe", "副歌", "1절".

/// The group name and the words for it, without accents and spaces ([`crate::fold`]).
const KINDS: [(&str, &str); 10] = [
    ("Verse", "verse vers bait verso versus estrofa estrofe couplet strophe strofa strofe zwrotka sloka sakeisto versszak \
        beti ubeti berso taludtod phienkhuc куплет строфа стих 主歌 正歌 節 节 段 番 절 벌스"),
    ("Chorus", "chorus reff ref refrein refrain koor coro estribillo refrao ritornello refren refrang omkvaed omkved kehrvers \
        kertosae kertosakeisto koro kiitikio kibwagizo pambio diepkhuc dk припев приспів 副歌 和唱 サビ おりかえし 折り返し 후렴 코러스"),
    ("PreChorus", "prechorus prereff praref prareff precoro preestribillo prerefrao prerefrain prerefrein prerefren \
        preritornello prerefrang tiendiepkhuc предприпев 導歌 导歌 預副歌 预副歌 前副歌 bメロ 프리코러스"),
    ("Bridge", "bridge jembatan puente ponte pont brucke bruecke brug most punte silta tulay daraja бридж мост \
        橋段 桥段 橋 桥 ブリッジ cメロ 브릿지 브리지"),
    ("Ending", "ending penutup akhir final fin finale schluss slot wakas mwisho avslutning zakonczenie zaver концовка окончание \
        結尾 结尾 尾聲 尾声 エンディング 엔딩"),
    ("Intro", "intro introduccion introducao introduction introduzione einleitung inleiding inledning wstep uvod daodau \
        вступление 前奏 イントロ 전주 인트로"),
    ("Interlude", "interlude musik instrumental interludio zwischenspiel tussenspel intermezzo mellanspel mezihra giantau \
        проигрыш 間奏 间奏 간주"),
    ("Outro", "outro 尾奏 アウトロ 후주 아웃트로"),
    ("Coda", "coda кода コーダ 코다"),
    ("Tag", "tag 태그"),
];
/// Everyday words that name a section only with a number: Vietnamese "Câu 1", "Lời 2", "Đoạn 3".
const NUMBERED: [&str; 3] = ["cau", "loi", "doan"];

/// The group name for a section word in any of the languages ("Reff" and "Refrão" play as the Chorus).
pub fn kind(word: &str, numbered: bool) -> Option<&'static str> {
    let word: String = word.chars().filter_map(crate::fold::letter).filter(|c| c.is_alphabetic() || *c == 'ー').flat_map(char::to_lowercase).collect();
    if numbered && NUMBERED.contains(&word.as_str()) {
        return Some("Verse");
    }
    KINDS.iter().find(|(_, words)| words.split_whitespace().any(|w| w == word)).map(|(kind, _)| *kind)
}

/// A heading with its number behind the word, in plain digits and brackets: "【第二節】" is "[節 2]", "1. Strophe" is
/// "Strophe 1". Other text comes back as it is.
pub fn plain(heading: &str) -> String {
    let text: String = heading.chars().map(|c| match c {
        '【' | '〔' | '［' | '（' | '〈' | '《' => '[',
        '】' | '〕' | '］' | '）' | '〉' | '》' => ']',
        '：' => ':',
        '．' | '。' | '、' => '.',
        '\u{3000}' => ' ',
        '０'..='９' => char::from(b'0' + (c as u32 - '０' as u32) as u8),
        _ => c,
    }).collect();
    let bare = text.trim_matches(|c: char| "[]():.-*#".contains(c) || c.is_whitespace());
    let bare = bare.strip_prefix('第').unwrap_or(bare).trim_start();
    let numeral = |c: char| c.is_ascii_digit() || "一二三四五六七八九十".contains(c);
    // the number before the word
    let end = bare.find(|c| !numeral(c)).unwrap_or(bare.len());
    let (before, word) = bare.split_at(end);
    if let Some(n) = value(before) {
        let word = word.strip_prefix("er ").or_else(|| word.strip_prefix("e ")).or_else(|| word.strip_prefix("de ")).unwrap_or(word);
        let word = word.trim_start_matches(['.', 'ª', 'º', '°', '-', ' ']);
        if kind(word, true).is_some() { return format!("[{word} {n}]"); }
    }
    // a numeral of Chinese and Japanese behind the word
    let start = bare.char_indices().rev().take_while(|(_, c)| "一二三四五六七八九十".contains(*c)).last().map_or(bare.len(), |(i, _)| i);
    let (word, after) = bare.split_at(start);
    match value(after) {
        Some(n) if kind(word, true).is_some() => format!("[{word} {n}]"),
        _ => text,
    }
}

/// "3", "三", "十二": the number, up to 99.
fn value(digits: &str) -> Option<u32> {
    if let Ok(n) = digits.parse::<u32>() { return (n < 100).then_some(n); }
    let digit = |s: &str| "一二三四五六七八九".chars().position(|d| s.chars().eq([d])).map(|i| i as u32 + 1);
    match digits.split_once('十') {
        None => digit(digits),
        Some((tens, ones)) => Some(10 * if tens.is_empty() { 1 } else { digit(tens)? } + if ones.is_empty() { 0 } else { digit(ones)? }),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_number_goes_behind_the_word() {
        for (typed, plain_text) in [
            ("【第二節】", "[節 2]"), ("第十二节", "[节 12]"), ("1절", "[절 1]"), ("2. Strophe", "[Strophe 2]"), ("1er couplet", "[couplet 1]"),
            ("2ª estrofa", "[estrofa 2]"), ("主歌一", "[主歌 1]"), ("副歌", "副歌"), ("Verse 1", "Verse 1"), ("2.", "2."), ("１番", "[番 1]"),
            ("三一真神", "三一真神"), ("1 Juan", "1 Juan"),
        ] {
            assert_eq!(plain(typed), plain_text, "{typed}");
        }
        assert_eq!((kind("Câu", true), kind("Câu", false), kind("Điệp khúc", false)), (Some("Verse"), None, Some("Chorus")));
    }
}
