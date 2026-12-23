"""Slide identities for a presentation revision. A display number is never a cross-revision key."""
from collections import Counter, defaultdict
import hashlib


def deck_id(files):
    if not files:
        return ""
    if files[0]["mime"].startswith("image/"):
        key = "".join(f["id"] + f["blob"] for f in files)
        return "images-" + hashlib.sha256(key.encode()).hexdigest()
    if "deck" in files[0].keys() and files[0]["deck"]:
        return files[0]["deck"]
    return f'plan-deck-{files[0]["id"]}-{files[0]["blob"]}'


def match_pages(before, after):
    """Only a unique page in both documents is safe, including after arbitrary inserts."""
    old, new = Counter(before), Counter(after)
    where = {key: n for n, key in enumerate(after, 1)}
    matches = {n: where[key] for n, key in enumerate(before, 1)
               if key and old[key] == new[key] == 1}
    # Repeated slides need the same two distinct, unique neighbours. A
    # repeated refrain with the same context must still ask the operator.
    for pos in range(1, len(before)-1):
        left, right = matches.get(pos), matches.get(pos+2)
        if (left and right == left + 2 and before[pos] and after[left] == before[pos]
                and old[before[pos]] == new[before[pos]]):
            matches[pos+1] = left+1
    return matches


def revised(pieces, fresh, matches, choices):
    """Return the complete sequence or the clips that need one explicit decision."""
    inserts = defaultdict(list)
    unresolved = []
    pages = {piece["page"]: piece for piece in fresh}
    previous = 0
    old_order = []
    for piece in pieces:
        if "clip" not in piece:
            previous = piece["page"]
            old_order.append(previous)
            continue
        clip = piece["clip"]
        to = choices.get(clip["id"], matches.get(previous) if previous else 0)
        if type(to) is not int or (to != 0 and (to not in pages or not pages[to]["enabled"])):
            unresolved.append({"id": clip["id"], "name": clip["media"].get("name") or "Video"})
        else:
            inserts[to].append(piece)
    order = list(pages)
    # Honour deliberate drag order. Place newly authored pages immediately before
    # their next surviving neighbour, without moving a film off its original page.
    if old_order != sorted(old_order):
        kept = [matches[n] for n in old_order if n in matches]
        if not kept or len(kept) != len(old_order):
            raise ValueError("Review the changed slide order before replacing this presentation.")
        added = defaultdict(list)
        before = None
        known = set(kept)
        for num in reversed(order):
            if num in known:
                before = num
            else:
                added[before].append(num)
        order = [i for num in kept for i in [*reversed(added[num]), num]] + list(reversed(added[None]))
    result = inserts[0]
    for page in order:
        result.extend([pages[page], *inserts[page]])
    return result, unresolved
