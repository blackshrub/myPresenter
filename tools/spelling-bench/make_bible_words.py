"""Writes data/spelling/bible-words.txt: every word of TB, TB2 and BIMK in lower case with its count,
hyphenated forms and their parts. Run from the repo root: python3 -I tools/spelling-bench/make_bible_words.py"""
import json, re
import collections
words = collections.Counter()
for ab in ["TB", "TB2", "BIMK"]:
    for book in json.load(open(f"data/bibles/{ab}.json"))["books"]:
        for chapter in book["chapters"]:
            for verse in chapter:
                for w in re.findall(r"[A-Za-z]+(?:-[A-Za-z]+)*", verse):
                    w = w.lower()
                    words[w] += 1
                    if "-" in w:
                        words.update(p for p in w.split("-") if p)
# "word<TAB>count": a form written fewer than three times may be a typo in the Bible text itself.
open("data/spelling/bible-words.txt", "w").write("".join(f"{w}\t{n}\n" for w, n in sorted(words.items())))
print(len(words), "words")

# Words the Bibles write after a separate "di": places and nouns, never joined by the di- rule.
apart = set()
for ab in ["TB", "TB2", "BIMK"]:
    for book in json.load(open(f"data/bibles/{ab}.json"))["books"]:
        for chapter in book["chapters"]:
            for verse in chapter:
                for m in re.finditer(r"\b[Dd]i ([A-Za-z]+)", verse):
                    apart.add(m.group(1).lower())
open("data/spelling/bible-di-apart.txt", "w").write("\n".join(sorted(apart)) + "\n")
print(len(apart), "words after a separate di")
