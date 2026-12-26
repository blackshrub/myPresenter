"""Merge PIC edits using stable segment and card IDs on a confirmed booth version."""
from plan_languages import LANGUAGES

CARD_KINDS = frozenset(("presentation", "placeholder", "media", "cue", "stageNote", "laptop"))


def _shape(document):
    return [(segment["id"], tuple(item["id"] for item in segment.get("items", [])))
            for segment in document.get("segments", [])]


def _index(document):
    segments = {segment["id"]: segment for segment in document.get("segments", [])}
    items = {item["id"]: item for segment in segments.values() for item in segment.get("items", [])}
    return segments, items


def _song_order(link):
    # Explicit sections override a named arrangement on this card.
    groups = link.get("groupOrder") or []
    return groups, None if groups else link.get("arrangement")


def _display(value, key, items):
    if key.endswith("/groupOrder"):
        groups, arrangement = value
        if groups:
            return "1 section" if len(groups) == 1 else f"{len(groups)} sections"
        return "Order from myPresenter" if arrangement else "Library order"
    if value is None or value == "":
        return "Empty"
    if key.endswith("/sungLanguage"):
        return LANGUAGES.get(value, value) if isinstance(value, str) else value
    if key.endswith("/libraryCategory"):
        return {"Liturgi": "Liturgy", "Song": "Song", "Ayat": "Bible passage", "PPT": "Presentation",
                "Media": "Announcements and media", "Teks rundown": "Welcome and transitions"}.get(value, value)
    if isinstance(value, dict) and "question" in value:
        return " · ".join(filter(None, (value["question"], value.get("answer", ""))))
    if isinstance(value, dict) and "anchorItemId" in value:
        position = "Before" if value["position"] == "PLAN_POSITION_BEFORE" else "After"
        target = _item_name(items.get(value["anchorItemId"], {}))
        slide = f" · Slide {value['slideIndex'] + 1}" if "slideIndex" in value else ""
        return f"{position} {target}{slide}"
    if key.endswith(("startMinute", "targetEndMinute")):
        return f"{value // 60:02d}:{value % 60:02d}"
    if key.endswith(("durationSeconds", "stageTimerSeconds")):
        minutes, seconds = divmod(value, 60)
        return f"{minutes}:{seconds:02d}"
    if isinstance(value, (list, tuple)):
        return " · ".join(map(str, value)) or "Empty"
    return str(value)


def _item_name(item):
    for key in ("planningTitle", "presentation", "media", "placeholder", "laptop", "cue", "stageNote"):
        value = item.get(key)
        if value:
            return value.get("name", "Card") if isinstance(value, dict) else value
    return "Card"


def _content_label(item, link, category):
    parts = []
    if link:
        title = _item_name(item)
        linked = item.get("presentation", {}).get("name")
        parts.append(f"{title} · {linked}" if linked and linked != title else title)
    if category:
        parts.append(_display(item.get("libraryCategory"), "/libraryCategory", {}))
        if item.get("sungLanguage"):
            parts.append(_display(item["sungLanguage"], "/sungLanguage", {}))
        if item.get("liturgyText"):
            parts.append(item["liturgyText"])
    return " · ".join(parts)


def merge_plan(base, draft, booth, choices=None):
    """Return a booth-based replacement and explicit conflicts with both candidate values."""
    choices = choices or {}
    conflicts = []
    base_segments, base_items = _index(base)
    draft_segments, draft_items = _index(draft)
    booth_segments, booth_items = _index(booth)

    def choose(key, label, pic, current, *, labels=None):
        draft_label, booth_label = labels or (_display(pic, key, draft_items), _display(current, key, booth_items))
        conflicts.append({"key": key, "label": label, "draft": draft_label, "booth": booth_label})
        return pic if choices.get(key) == "draft" else current

    def field(key, label, original, pic, current, *, labels=None):
        if pic == current or pic == original:
            return current
        if current == original:
            return pic
        return choose(key, label, pic, current, labels=labels)

    def text_fields(original, pic, current, values, prefix="", name=""):
        output = current.copy()
        for key, label, default in values:
            before, draft_value, live = (version.get(key, default) for version in (original, pic, current))
            result = field(prefix + key, label + name, before, draft_value, live)
            if result != live:
                output[key] = result
        return output

    # The IDs also reveal a deletion versus an edit to the deleted card, even when only one
    # user moved cards. Do not drop the edited side while resolving their other fields.
    original_shape, draft_shape, booth_shape = map(_shape, (base, draft, booth))

    def removed_while_changed(original, removed_from, changed_in, *, excluded=()):
        def clean(item):
            return {key: value for key, value in item.items()
                    if key not in excluded and value is not None and
                    (value or key not in ("operatorNote", "liturgyText", "sungLanguage", "planningTitle", "libraryCategory",
                                         "speaker", "topic"))}
        for identifier, prior in original.items():
            if identifier in removed_from or identifier not in changed_in:
                continue
            edited = clean(changed_in[identifier])
            # prepare_edit fills in a missing category on linked booth cards.
            # This is not a PIC edit. A placeholder's category is editable.
            if changed_in is draft_items and not prior.get("libraryCategory") and (
                    "media" in prior or prior.get("presentation", {}).get("presentationId")):
                edited.pop("libraryCategory", None)
            if edited != clean(prior):
                return True
        return False

    def outline(document):
        return " / ".join(segment["name"] + ": " + ", ".join(map(_item_name, segment.get("items", [])))
                          for segment in document.get("segments", [])) or "Empty"

    shape_key = "segments"
    removal_conflict = (removed_while_changed(base_items, draft_items, booth_items)
                        or removed_while_changed(base_items, booth_items, draft_items)
                        or removed_while_changed(base_segments, draft_segments, booth_segments, excluded=("items",))
                        or removed_while_changed(base_segments, booth_segments, draft_segments, excluded=("items",)))
    if removal_conflict:
        shape = choose(shape_key, "Rundown order and removed cards", draft_shape, booth_shape, labels=(outline(draft), outline(booth)))
    else:
        shape = field(shape_key, "Rundown order", original_shape, draft_shape, booth_shape,
                      labels=(outline(draft), outline(booth)) if booth_shape != original_shape and draft_shape != original_shape
                      and booth_shape != draft_shape else None)

    merged = text_fields(base, draft, booth, (
        ("name", "Service name", ""), ("date", "Service date", ""),
        ("startMinute", "Start time", None), ("targetEndMinute", "Target end time", None),
        ("deleteRequestedBy", "Delete request", ""),
    ))
    segments = []
    for sid, ids in shape:
        original = base_segments.get(sid, {})
        current = booth_segments.get(sid, draft_segments.get(sid, {}))
        pic = draft_segments.get(sid, current)
        segment = text_fields(original, pic, current, (("name", "Segment name", ""),), sid + "/", f" · {current['name']}")
        media = text_fields(original.get("media", {}), pic.get("media", {}), current.get("media", {}),
                            (("stageTimerSeconds", "Stage timer", None),), sid + "/", f" · {current['name']}")
        if media:
            segment["media"] = media
        items = []
        for iid in ids:
            original = base_items.get(iid, {})
            current = booth_items.get(iid, draft_items.get(iid, {}))
            pic = draft_items.get(iid, current)
            if current.get("level") in ("ITEM_LEVEL_TEMPLATE", 1):
                items.append(current)
                continue
            name = f" · {_item_name(current)}"
            prefix = "card/" + iid + "/"
            # A placeholder can become a video or a cue without a presentation ID.
            # Group the kind and its content in one conflict instead of losing a PIC title.
            links = {(CARD_KINDS.intersection(v),
                      v.get("presentation", {}).get("presentationId")) for v in (original, pic, current) if v}
            relink = len(links) > 1
            category = pic.get("libraryCategory", "") != current.get("libraryCategory", "")
            fields = [("operatorNote", "Operator note", ""), ("durationSeconds", "Duration", None),
                      ("placement", "Placement in myPresenter", None), ("speaker", "Speaker name", ""),
                      ("topic", "Title or topic", "")]
            if not category:
                fields.extend([("liturgyText", "Reading text", ""), ("sungLanguage", "Sung in", "")])
            if not relink:
                fields.append(("planningTitle", "Card title", ""))
            item = text_fields(original, pic, current, fields, prefix, name)
            # Song order belongs to its presentation. A reading and a sung
            # language must stay with the category that permits them.
            if relink or category:
                keys = ["libraryCategory"]
                if relink:
                    keys.extend(("placeholder", "presentation", "media", "cue", "stageNote", "laptop", "planningTitle"))
                if category:
                    keys.extend(("liturgyText", "sungLanguage"))
                versions = [{k: v[k] for k in keys if v.get(k) or k in v and k in ("placeholder", "cue", "stageNote", "laptop")}
                            for v in (original, pic, current)]
                key, label = ("link", "Presentation") if relink else ("libraryCategory", "Library category")
                content = field(prefix + key, label + name, *versions,
                                labels=(_content_label(pic, relink, category), _content_label(current, relink, category)))
                for k in keys:
                    # Omitting a planning field would keep its old booth value.
                    if k in current and k in ("libraryCategory", "liturgyText", "sungLanguage"):
                        item[k] = ""
                    else:
                        item.pop(k, None)
                item.update(content)
                if relink:
                    items.append(item)
                    continue
            for kind in ("placeholder", "laptop"):
                if kind in current:
                    item = text_fields(original, pic, item, ((kind, "Card title", ""),), prefix, name)
            if "presentation" in current:
                # Selecting a named arrangement in myPresenter and dragging sections
                # in myPlan change the same order. Do not silently override either edit.
                prior = original.get("presentation", {})
                proposal = pic.get("presentation", {})
                saved = current["presentation"]
                draft_order = prior | {"groupOrder": proposal.get("groupOrder", prior.get("groupOrder"))}
                groups, _ = field(prefix + "groupOrder", "Song order" + name, _song_order(prior),
                                  _song_order(draft_order), _song_order(saved))
                if groups != (saved.get("groupOrder") or []):
                    # Only the booth can set the named arrangement and display settings.
                    item["presentation"] = saved | {"groupOrder": groups}
            items.append(item)
        segments.append(segment | {"items": items})
    return merged | {"segments": segments}, conflicts
