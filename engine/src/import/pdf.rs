//! PDF import, the text half: a page's text layer (as pdfium gives it, one line per visual line)
//! becomes the slide's kept text. The picture half (drawing the page) needs a PDF engine and lives
//! with the caller; see tools/pptx-bench/pdf-bench and docs/import/pptx.md.

use crate::model::SourceText;

/// Paragraphs from a page's text layer. pdfium writes a hyphen that ends a line as U+0002 and joins
/// the two halves ("rancangan\u{2}rancangan"): it becomes a hyphen again. A line that starts in
/// lower case continues the line before unless that one ended a sentence.
// shortcut: paragraphs are guessed from line starts; a PDF engine's text blocks with their positions
// would separate two boxes side by side, if search or the stage ever need that
pub fn source_text(page_text: &str) -> SourceText {
    let mut paragraphs: Vec<String> = Vec::new();
    for line in page_text.replace('\u{2}', "-").lines() {
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        let continues = line.chars().next().is_some_and(char::is_lowercase)
            && paragraphs
                .last()
                .is_some_and(|p| !p.ends_with(['.', '!', '?', ':', ';', '\u{201D}', '"']));
        match paragraphs.last_mut() {
            Some(p) if continues => {
                p.push(' ');
                p.push_str(line);
            }
            _ => paragraphs.push(line.to_owned()),
        }
    }
    SourceText {
        paragraphs,
        clicks: Vec::new(),
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn line_end_hyphen_and_wrapped_lines() {
        let page = "Yeremia 29:11\r\n\u{201C}Sebab Aku ini mengetahui rancangan\u{2}rancangan apa yang ada\r\npada-Ku mengenai kamu.\u{201D}\r\nAmin\r\n";
        assert_eq!(
            super::source_text(page).paragraphs,
            [
                "Yeremia 29:11",
                "\u{201C}Sebab Aku ini mengetahui rancangan-rancangan apa yang ada pada-Ku mengenai kamu.\u{201D}",
                "Amin"
            ]
        );
    }

    #[test]
    fn a_new_sentence_or_capital_starts_a_paragraph() {
        let page = "Mengampuni seperti Kristus\nBersyukur dalam segala keadaan.\nmelayani sesama";
        assert_eq!(
            super::source_text(page).paragraphs,
            [
                "Mengampuni seperti Kristus",
                "Bersyukur dalam segala keadaan.",
                "melayani sesama"
            ]
        );
    }
}
