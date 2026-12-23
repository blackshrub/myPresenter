//! Word alignment of one group of our song (a verse, a chorus) against a whole reference text.
//! Semi-global edit distance: every word of ours is placed, the reference may start and end
//! anywhere, so order, repeats and extra verses on either side do not matter.

use crate::text::{Word, pronoun_swap};
use serde::Serialize;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Op {
    Eq(usize, usize),
    /// same word, other case of a pronoun (kasih-Mu vs kasihmu)
    Case(usize, usize),
    Sub(usize, usize),
    Del(usize),
    Ins(usize),
}

#[derive(Clone, Debug, Serialize, PartialEq)]
#[serde(rename_all = "lowercase")]
pub enum Kind {
    /// ku/Mu/Nya, Kau/Dia, or the case of God's pronoun: who is meant changes
    Pronoun,
    Word,
    /// only on our side ("missing in the reference")
    Extra,
    /// only in the reference ("missing in ours")
    Missing,
}

#[derive(Clone, Debug, Serialize)]
pub struct Hunk {
    pub kind: Kind,
    pub ours: String,
    pub reference: String,
    pub before: String,
    pub after: String,
    /// position in our words: first index, and how many
    pub at: usize,
    pub len: usize,
    /// what the reference says, comparable across references (keys, God's case marked)
    #[serde(skip)]
    pub sig: String,
    /// only the case of God's pronoun differs
    #[serde(skip)]
    pub case_only: bool,
}

pub struct Alignment {
    /// our words that agree, counting spacing and repeat differences as agreement
    pub agreed: usize,
    pub hunks: Vec<Hunk>,
    /// reference word range the group was placed on
    pub span: (usize, usize),
}

impl Alignment {
    pub fn ratio(&self, n: usize) -> f64 {
        if n == 0 {
            0.0
        } else {
            self.agreed as f64 / n as f64
        }
    }
}

const MATCH: u32 = 0;
const CASE: u32 = 1;
/// a word for a similar word (typo, other pronoun): cheaper than dropping ours
const SUB_NEAR: u32 = 6;
/// a word for an unrelated word: dearer than dropping ours, so at the edge of a verse the
/// reference's neighbouring words are not pulled in as "differences"
const SUB: u32 = 12;
/// our word missing from the reference
const DEL: u32 = 10;
/// reference word we lack: cheaper, so page noise inside a verse (ads, chord names) does not
/// push the verse off the page; a substitution still beats DEL + INS
const INS: u32 = 5;

/// The same word give or take a typo, or another pronoun.
pub fn near(a: &str, b: &str) -> bool {
    if pronoun_swap(a, b) {
        return true;
    }
    let (a, b): (Vec<char>, Vec<char>) = (a.chars().collect(), b.chars().collect());
    let mut prev: Vec<usize> = (0..=b.len()).collect();
    for i in 1..=a.len() {
        let mut cur = vec![i; b.len() + 1];
        for j in 1..=b.len() {
            cur[j] = (prev[j - 1] + (a[i - 1] != b[j - 1]) as usize)
                .min(prev[j] + 1)
                .min(cur[j - 1] + 1);
        }
        prev = cur;
    }
    prev[b.len()] * 3 <= a.len().max(b.len())
}

pub fn align(ours: &[Word], refw: &[Word]) -> Alignment {
    let (n, m) = (ours.len(), refw.len());
    let w = m + 1;
    let mut d = vec![0u32; (n + 1) * w];
    // 0 diag, 1 up (Del), 2 left (Ins), 3 two of ours are one of theirs, 4 one of ours is two of theirs
    let mut tb = vec![0u8; (n + 1) * w];
    let cat = |x: &Word, y: &Word| format!("{}{}", x.key, y.key);
    for i in 1..=n {
        d[i * w] = i as u32 * DEL;
        tb[i * w] = 1;
        for j in 1..=m {
            let (a, b) = (&ours[i - 1], &refw[j - 1]);
            let c = if a.key == b.key {
                if matches!((a.divine, b.divine), (Some(x), Some(y)) if x != y) {
                    CASE
                } else {
                    MATCH
                }
            } else if near(&a.key, &b.key) {
                SUB_NEAR
            } else {
                SUB
            };
            let mut best = (d[(i - 1) * w + j - 1] + c, 0);
            for cand in [(d[(i - 1) * w + j] + DEL, 1), (d[i * w + j - 1] + INS, 2)] {
                if cand.0 < best.0 {
                    best = cand;
                }
            }
            // "ku datang" = "kudatang", "bagiku" = "bagi ku": spacing is no difference
            if i >= 2
                && b.key.starts_with(&ours[i - 2].key)
                && cat(&ours[i - 2], a) == b.key
                && d[(i - 2) * w + j - 1] < best.0
            {
                best = (d[(i - 2) * w + j - 1], 3);
            }
            if j >= 2
                && a.key.starts_with(&refw[j - 2].key)
                && cat(&refw[j - 2], b) == a.key
                && d[(i - 1) * w + j - 2] < best.0
            {
                best = (d[(i - 1) * w + j - 2], 4);
            }
            d[i * w + j] = best.0;
            tb[i * w + j] = best.1;
        }
    }
    // on a tie take the later end: a last word that differs is a substitution, not a deletion
    let end = (0..=m)
        .min_by_key(|&j| (d[n * w + j], std::cmp::Reverse(j)))
        .unwrap_or(0);
    let (mut i, mut j) = (n, end);
    let mut ops = Vec::new();
    while i > 0 {
        match tb[i * w + j] {
            0 => {
                let (a, b) = (&ours[i - 1], &refw[j - 1]);
                ops.push(if a.key != b.key {
                    Op::Sub(i - 1, j - 1)
                } else if matches!((a.divine, b.divine), (Some(x), Some(y)) if x != y) {
                    Op::Case(i - 1, j - 1)
                } else {
                    Op::Eq(i - 1, j - 1)
                });
                i -= 1;
                j -= 1;
            }
            1 => {
                ops.push(Op::Del(i - 1));
                i -= 1;
            }
            3 => {
                ops.push(Op::Eq(i - 1, j - 1));
                ops.push(Op::Eq(i - 2, j - 1));
                i -= 2;
                j -= 1;
            }
            4 => {
                ops.push(Op::Eq(i - 1, j - 1));
                i -= 1;
                j -= 2;
            }
            _ => {
                ops.push(Op::Ins(j - 1));
                j -= 1;
            }
        }
    }
    ops.reverse();
    let span = (j, end);
    let (hunks, agreed) = hunks(&ops, ours, refw);
    Alignment {
        agreed,
        hunks,
        span,
    }
}

fn join(ws: &[&Word]) -> String {
    ws.iter()
        .map(|w| w.text.as_str())
        .collect::<Vec<_>>()
        .join(" ")
}

fn keys(ws: &[&Word]) -> String {
    ws.iter().map(|w| w.key.as_str()).collect()
}

/// Runs of the same key sequence next to each other: a written-out repeat.
fn repeats(seq: &[Word], from: usize, len: usize) -> bool {
    let k = |a: usize, b: usize| seq[a..b].iter().map(|w| w.key.as_str()).collect::<Vec<_>>();
    len > 0
        && ((from >= len && k(from - len, from) == k(from, from + len))
            || (from + 2 * len <= seq.len()
                && k(from + len, from + 2 * len) == k(from, from + len)))
}

fn hunks(ops: &[Op], ours: &[Word], refw: &[Word]) -> (Vec<Hunk>, usize) {
    let mut out = Vec::new();
    let mut agreed = 0;
    let mut k = 0;
    let ctx = |from: usize, to: usize| -> String {
        let (a, b) = (from.min(ours.len()), to.min(ours.len()));
        ours[a..b]
            .iter()
            .map(|w| w.text.as_str())
            .collect::<Vec<_>>()
            .join(" ")
    };
    while k < ops.len() {
        if let Op::Eq(..) = ops[k] {
            agreed += 1;
            k += 1;
            continue;
        }
        let start = k;
        while k < ops.len() && !matches!(ops[k], Op::Eq(..)) {
            k += 1;
        }
        let run = &ops[start..k];
        let mut o: Vec<&Word> = Vec::new();
        let mut r: Vec<&Word> = Vec::new();
        let (mut first_o, mut first_r) = (None, None);
        let (mut pron, mut case) = (false, false);
        let case_only = run.iter().all(|op| matches!(op, Op::Case(..)));
        for op in run {
            match *op {
                Op::Sub(a, b) | Op::Case(a, b) => {
                    case |= matches!(op, Op::Case(..));
                    pron |= case || pronoun_swap(&ours[a].key, &refw[b].key);
                    o.push(&ours[a]);
                    r.push(&refw[b]);
                    first_o.get_or_insert(a);
                    first_r.get_or_insert(b);
                }
                Op::Del(a) => {
                    o.push(&ours[a]);
                    first_o.get_or_insert(a);
                }
                Op::Ins(b) => {
                    r.push(&refw[b]);
                    first_r.get_or_insert(b);
                }
                Op::Eq(..) => {}
            }
        }
        // our position: the first of our words in the run, or the next one for a pure insertion
        let at = first_o.unwrap_or_else(|| {
            ops[k..]
                .iter()
                .find_map(|op| match *op {
                    Op::Eq(a, _) | Op::Sub(a, _) | Op::Case(a, _) | Op::Del(a) => Some(a),
                    Op::Ins(_) => None,
                })
                .unwrap_or(ours.len())
        });
        let same_letters = !o.is_empty() && !r.is_empty() && keys(&o) == keys(&r) && !case;
        let repeat = (r.is_empty() && repeats(ours, at, o.len()))
            || (o.is_empty() && first_r.is_some_and(|b| repeats(refw, b, r.len())));
        if same_letters || repeat {
            agreed += o.len();
            continue; // "ku datang" vs "kudatang", or a repeat written out on one side
        }
        let kind = if pron {
            Kind::Pronoun
        } else if r.is_empty() {
            Kind::Extra
        } else if o.is_empty() {
            Kind::Missing
        } else {
            Kind::Word
        };
        out.push(Hunk {
            kind,
            ours: join(&o),
            reference: join(&r),
            before: ctx(at.saturating_sub(3), at),
            after: ctx(at + o.len(), at + o.len() + 3),
            at,
            len: o.len(),
            case_only,
            sig: r
                .iter()
                .map(|w| {
                    format!(
                        "{}{} ",
                        w.key,
                        if w.divine == Some(true) { "^" } else { "" }
                    )
                })
                .collect(),
        });
    }
    (out, agreed)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::text::{lines, words};

    fn w(s: &str) -> Vec<Word> {
        words(&lines(s, false).0, 0)
    }

    #[test]
    fn finds_typo_and_pronoun() {
        let ours = w("Biarlah serial hati\nmenyambut kasihku");
        let r = w("Lain lagu\nBiarlah setiap hati menyambut kasih-Mu\nlain lagi");
        let a = align(&ours, &r);
        assert_eq!(a.hunks.len(), 2, "{:?}", a.hunks);
        assert_eq!(a.hunks[0].kind, Kind::Word, "{:?}", a.hunks);
        assert_eq!(a.hunks[0].ours, "serial");
        assert_eq!(a.hunks[1].kind, Kind::Pronoun);
        assert_eq!(a.hunks[1].reference, "kasih-Mu");
    }

    #[test]
    fn spacing_elision_repeat_are_equal() {
        let ours = w("Ku datang s'mua\nHaleluya haleluya");
        let r = w("kudatang semua\nHaleluya");
        let a = align(&ours, &r);
        assert!(a.hunks.is_empty(), "{:?}", a.hunks);
        assert_eq!(a.agreed, 5);
        let split = align(
            &w("Kutercipta dengan tujuan"),
            &w("Ku tercipta dengan tujuan"),
        );
        assert!(
            split.hunks.is_empty() && split.agreed == 3,
            "{:?}",
            split.hunks
        );
        let edge = align(
            &w("Gita sorga bergema dalam Anak yang kecil"),
            &w("Firman Allah yang kekal dalam Anak yang kecil"),
        );
        assert!(
            edge.hunks.iter().all(|h| h.kind == Kind::Extra),
            "{:?}",
            edge.hunks
        );
        let case = align(&w("kasihmu"), &w("kasih-Mu"));
        assert_eq!(case.hunks[0].kind, Kind::Pronoun);
    }
}
