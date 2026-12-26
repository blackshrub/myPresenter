import asyncio
import base64
import copy
import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace

from aiohttp import web
from aiohttp.test_utils import TestClient, TestServer

from access import Gateway
from myplan import MyPlan
from plan_languages import LANGUAGES, lyric_codes, supported
from plan_preparation import Preparation


class PreparationEdits(unittest.TestCase):
    def setUp(self):
        self.song = {"id": "song", "name": "Lagu Pustaka", "library": "Song"}
        self.original = {"id": "rundown", "name": "Ibadah", "revision": "4", "segments": [{
            "id": "service", "name": "Firman", "items": [{
                "id": "video", "media": {"name": "Video", "path": "approved.mp4"},
                "operatorNote": "Putar setelah pengumuman.",
            }],
        }]}
        self.snapshot = {"rundowns": [self.original], "presentations": [self.song]}

    def test_preserve_the_entire_template_block_and_reject_ambiguous_payloads(self):
        segment = self.original["segments"][0]
        before = {"id": "intro", "placeholder": "Before"}
        block = [{"id": key, "placeholder": key, "level": "ITEM_LEVEL_TEMPLATE"} for key in ("a", "b")]
        segment["items"] = [before, *block]
        self.original["segments"].append({"id": "end", "name": "End"})
        offer = {"id": "rundown", "baseRevision": "4", "replace": self.original}
        for order in ([*reversed(block), before], [block[0], before, block[1]], [block[1], before]):
            draft = copy.deepcopy(self.original)
            draft["segments"][0]["items"] = order
            with self.assertRaises(web.HTTPConflict):
                MyPlan.prepare_edit("editRundown", offer | {"replace": draft}, self.snapshot)
        draft = copy.deepcopy(self.original)
        draft["segments"][0]["items"] = [before]
        draft["segments"][1]["items"] = block
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", offer | {"replace": draft}, self.snapshot)
        for invalid in (offer | {"create": {}}, offer | {"copyFrom": {}},
                        offer | {"replace": self.original | {"id": "other"}}):
            with self.assertRaises(web.HTTPBadRequest):
                MyPlan.prepare_edit("editRundown", invalid, self.snapshot)
        segment["items"] = [*block, before]
        checked = MyPlan.prepare_edit("editRundown", offer, self.snapshot)
        self.assertEqual(checked["replace"]["segments"][0]["items"][:2], block)
        before["stageNote"] = "Ambiguous"
        with self.assertRaises(web.HTTPBadRequest):
            MyPlan.prepare_edit("editRundown", offer, self.snapshot)

    def test_imported_titles_and_stale_placements_survive_an_unrelated_edit(self):
        original = self.original
        original["name"] = "長" * 180
        card = {"id": "slot", "placeholder": "", "planningTitle": "Original", "operatorNote": "  x\n" * 1200,
                "placement": {"anchorItemId": "removed", "position": "PLAN_POSITION_AFTER", "slideIndex": 0}}
        original["segments"][0]["items"] = [card]
        draft = copy.deepcopy(original)
        draft["segments"][0]["items"][0]["durationSeconds"] = 0
        offer = {"id": "rundown", "baseRevision": "4", "replace": draft}
        snapshot = self.snapshot | {"planCategories": True}
        checked = MyPlan.prepare_edit("editRundown", offer, snapshot)["replace"]
        self.assertEqual(checked["name"], original["name"])
        self.assertEqual(checked["segments"][0]["items"][0], card | {"durationSeconds": 0, "libraryCategory": ""})
        draft["name"] += "x"
        with self.assertRaises(web.HTTPBadRequest):
            MyPlan.prepare_edit("editRundown", offer, snapshot)

    def test_offline_placeholder_edit_conflicts_when_booth_replaces_it_with_media(self):
        from plan_conflicts import merge_plan
        base = copy.deepcopy(self.original)
        base["segments"][0]["items"] = [{"id": "video", "placeholder": "Welcome"}]
        draft = copy.deepcopy(base)
        draft["segments"][0]["items"][0]["placeholder"] = "New title"
        merged, conflicts = merge_plan(base, draft, self.original)
        self.assertEqual([c["key"] for c in conflicts], ["card/video/link"])
        self.assertEqual(merged["segments"][0]["items"][0]["media"]["path"], "approved.mp4")
        self.assertNotIn("placeholder", merged["segments"][0]["items"][0])

    def test_stage_timer_roundtrip_conflicts_and_protected_booth_settings(self):
        from plan_conflicts import merge_plan
        self.original["segments"][0]["media"] = {"backgroundPath": "booth.mp4", "seconds": 12}
        draft = copy.deepcopy(self.original)
        draft["segments"][0]["media"] = {"stageTimerSeconds": 2400, "musicTracks": ["unapproved.mp3"]}
        edit = {"id": "rundown", "baseRevision": "4", "replace": draft}
        snap = self.snapshot | {"planProtocol": 56}
        checked = MyPlan.prepare_edit("editRundown", edit, snap)["replace"]
        self.assertEqual(checked["segments"][0]["media"],
                         {"backgroundPath": "booth.mp4", "seconds": 12, "stageTimerSeconds": 2400})
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", edit, snap | {"planProtocol": 55})
        both = copy.deepcopy(self.original)
        both["segments"][0]["media"]["stageTimerSeconds"] = 1800
        merged, conflicts = merge_plan(self.original, checked, both)
        self.assertEqual(merged["segments"][0]["media"]["stageTimerSeconds"], 1800)
        self.assertEqual([(c["draft"], c["booth"]) for c in conflicts], [("40:00", "30:00")])
        for value in (0, 86401, True, "40:00"):
            draft["segments"][0]["media"]["stageTimerSeconds"] = value
            with self.assertRaises(web.HTTPBadRequest):
                MyPlan.prepare_edit("editRundown", edit, snap)
        draft["segments"][0]["media"]["stageTimerSeconds"] = None
        result = MyPlan.prepare_edit("editRundown", edit, snap | {"rundowns": [checked]})
        self.assertEqual(result["replace"]["segments"][0]["media"], self.original["segments"][0]["media"])

    def test_reading_and_language_follow_the_card_but_never_modify_the_link(self):
        base = copy.deepcopy(self.original)
        base["segments"][0]["items"] = [
            {"id": "prayer", "libraryCategory": "Liturgi", "placeholder": "Creed", "operatorNote": "After the prayer"},
            {"id": "song1", "libraryCategory": "Song", "presentation": {"presentationId": "song", "name": "Lagu Pustaka"}},
        ]
        snap = self.snapshot | {"rundowns": [base], "planProtocol": 42, "planCategories": True}
        draft = copy.deepcopy(base)
        prayer, song = draft["segments"][0]["items"]
        prayer["liturgyText"] = "Pemimpin: Damai sejahtera.\n\nJemaat: Amin."
        song["sungLanguage"] = "en"
        offer = {"id": "rundown", "baseRevision": "4", "replace": draft}
        checked = MyPlan.prepare_edit("editRundown", offer, snap)
        cards = checked["replace"]["segments"][0]["items"]
        self.assertEqual(cards[0]["liturgyText"], prayer["liturgyText"])
        self.assertEqual(cards[0]["operatorNote"], "After the prayer")
        self.assertEqual(cards[1]["sungLanguage"], "en")
        self.assertEqual(cards[1]["presentation"], base["segments"][0]["items"][1]["presentation"])
        row = {"document": "rundown", "kind": "editRundown", "issue": "", "edit": json.dumps(checked),
               "base": MyPlan.fingerprint(base), "base_payload": json.dumps(base)}
        booth = copy.deepcopy(base)
        booth["revision"] = "5"
        booth["segments"][0]["items"][0]["operatorNote"] = "After the song"
        latest = snap | {"rundowns": [booth]}
        service = object.__new__(MyPlan)
        result = service.replay(row, latest)["editRundown"]["replace"]["segments"][0]["items"]
        self.assertEqual(result[0]["operatorNote"], "After the song")
        self.assertEqual(result[0]["liturgyText"], prayer["liturgyText"])
        self.assertEqual(result[1]["sungLanguage"], "en")
        booth["segments"][0]["items"][0]["liturgyText"] = "Another reading"
        with self.assertRaises(web.HTTPConflict):
            service.replay(row, latest)
        row["issue"] = "Review changes"
        self.assertEqual(service.pending_payload(row, latest)["conflicts"][0]["key"], "card/prayer/liturgyText")
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", offer, snap | {"planProtocol": 41})
        song["sungLanguage"] = "es"
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", offer, snap)
        cards = MyPlan.prepare_edit("editRundown", offer, snap | {"planProtocol": 91})["replace"]["segments"][0]["items"]
        self.assertEqual(cards[1]["sungLanguage"], "es")
        song["sungLanguage"] = "en"
        for item, field, value in ((prayer, "liturgyText", "a" * 20001), (song, "sungLanguage", "xx"),
                                   (prayer, "sungLanguage", "zh"), (song, "liturgyText", "Text")):
            old = item.get(field, "")
            item[field] = value
            with self.assertRaises(web.HTTPBadRequest):
                MyPlan.prepare_edit("editRundown", offer, snap)
            item[field] = old

    def test_song_languages_are_those_of_the_contract(self):
        shared = json.loads((Path(__file__).resolve().parents[1] / "contracts/myplan/languages.json").read_text())
        self.assertEqual(LANGUAGES, {row["code"]: row["en"] for row in shared["languages"]})
        slide = {"lyricLanguages": {"primary": "es", "source": "es", "translations": [{"language": "id", "text": "Kudus"}]}}
        codes = lyric_codes([{"slides": [slide, {}]}])
        self.assertEqual(codes, {"es", "id"})
        self.assertTrue(supported({"planProtocol": 91}, *codes))
        self.assertFalse(supported({"planProtocol": 90}, *codes))
        self.assertTrue(supported({"planProtocol": 41}, "id", "zh"))

    def test_speaker_and_title_travel_with_the_card_and_conflict_per_field(self):
        base = copy.deepcopy(self.original)
        base["segments"][0]["items"] = [{"id": "talk", "libraryCategory": "PPT", "placeholder": "Khotbah"}]
        snap = self.snapshot | {"rundowns": [base], "planProtocol": 75, "planCategories": True}
        draft = copy.deepcopy(base)
        talk = draft["segments"][0]["items"][0]
        talk |= {"speaker": " Pdt. Yohanes ", "topic": "Hidup dalam kasih"}
        offer = {"id": "rundown", "baseRevision": "4", "replace": draft}
        checked = MyPlan.prepare_edit("editRundown", offer, snap)
        card = checked["replace"]["segments"][0]["items"][0]
        self.assertEqual((card["speaker"], card["topic"]), ("Pdt. Yohanes", "Hidup dalam kasih"))
        row = {"document": "rundown", "kind": "editRundown", "issue": "", "edit": json.dumps(checked),
               "base": MyPlan.fingerprint(base), "base_payload": json.dumps(base)}
        booth = copy.deepcopy(base)
        booth["revision"] = "5"
        booth["segments"][0]["items"][0]["topic"] = "Kasih yang memulihkan"
        service = object.__new__(MyPlan)
        with self.assertRaises(web.HTTPConflict):
            service.replay(row, snap | {"rundowns": [booth]})
        row["issue"] = "Review changes"
        conflicts = service.pending_payload(row, snap | {"rundowns": [booth]})["conflicts"]
        self.assertEqual([c["key"] for c in conflicts], ["card/talk/topic"])
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", offer, snap | {"planProtocol": 74})
        for value in ("a" * 161, "Pdt.\nYohanes", 7):
            talk["speaker"] = value
            with self.assertRaises(web.HTTPBadRequest):
                MyPlan.prepare_edit("editRundown", offer, snap)

    def test_a_pic_adds_and_renames_a_laptop_card_but_never_converts_one(self):
        base = copy.deepcopy(self.original)
        base["segments"][0]["items"] = [{"id": "talk", "libraryCategory": "PPT", "placeholder": "Khotbah"}]
        snap = self.snapshot | {"rundowns": [base], "planProtocol": 75, "planCategories": True}
        draft = copy.deepcopy(base)
        draft["segments"][0]["items"].append({"id": "own", "laptop": " Laptop pembicara ", "speaker": "Pdt. Yohanes"})
        offer = {"id": "rundown", "baseRevision": "4", "replace": draft}
        card = MyPlan.prepare_edit("editRundown", offer, snap)["replace"]["segments"][0]["items"][1]
        self.assertEqual(card, {"id": "own", "laptop": "Laptop pembicara", "speaker": "Pdt. Yohanes", "operatorNote": ""})
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", offer, snap | {"planProtocol": 74})
        saved = copy.deepcopy(base)
        saved["segments"][0]["items"].append(card)
        renamed = copy.deepcopy(saved)
        renamed["segments"][0]["items"][1]["laptop"] = "Laptop Pdt. Yohanes"
        later = snap | {"rundowns": [saved]}
        offer = {"id": "rundown", "baseRevision": "4", "replace": renamed}
        self.assertEqual(MyPlan.prepare_edit("editRundown", offer, later)["replace"]["segments"][0]["items"][1]["laptop"],
                         "Laptop Pdt. Yohanes")
        for talk, change in ((0, {"laptop": "Laptop"}), (1, {"placeholder": "Khotbah"})):
            converted = copy.deepcopy(saved)
            item = converted["segments"][0]["items"][talk]
            for kind in ("placeholder", "laptop"):
                item.pop(kind, None)
            item |= change
            with self.assertRaises(web.HTTPConflict):
                MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": converted}, later)

    def test_new_song_keeps_paired_lines_and_enforces_one_language_profile(self):
        from plan_preparation import slides_of
        for limit in range(5):
            action, _ = Gateway.lyric_action({"text": "A lyric", "linesPerSlide": limit})
            self.assertEqual(action["proposeSong"]["autoReflow"], not limit)
            self.assertEqual(action["proposeSong"].get("linesPerSlide", 0), limit)
        for limit in (True, -1, 5, "2"):
            with self.assertRaises(web.HTTPBadRequest):
                Gateway.lyric_action({"text": "A lyric", "linesPerSlide": limit})
        pair = {"source": "id", "primary": "en", "pairsPerSlide": 1,
                "translations": [{"language": "en", "text": "First"}]}
        doc = {"groups": [{"id": "verse", "slides": [
            {"id": "a", "elements": [{"text": {"text": "Satu"}}], "lyricLanguages": pair},
            {"id": "b", "elements": [{"text": {"text": "Dua"}}], "lyricLanguages": {
                **pair, "continuationOf": "a", "translations": [{"language": "en", "text": "Second"}]}}
        ]}]}
        original = copy.deepcopy(doc)
        MyPlan.check_new_translations(doc)
        self.assertEqual(doc, original)
        self.assertEqual([s["text"] for s in slides_of(doc)], ["First\n(Satu)", "Second\n(Dua)"])
        for patch in ({"primary": "id"}, {"continuationOf": "missing"}, {"pairsPerSlide": 2},
                      {"translations": [{"language": "en", "text": "Second\nExtra"}]},
                      {"translations": [{"language": "id", "text": "Dua"}]}, {"translations": []}):
            bad = copy.deepcopy(original)
            bad["groups"][0]["slides"][1]["lyricLanguages"].update(patch)
            with self.assertRaises(web.HTTPBadRequest):
                MyPlan.check_new_translations(bad)

    def test_lyric_additions_keep_booth_cues_and_repeat_order(self):
        def page(key):
            return {"id": key, "elements": [{"text": {"text": key}}]}
        saved = {"groups": [{"id": "v", "slides": [page("v1")]},
                            {"id": "c", "slides": [page("c1"), page("c2"), {"id": "blank", "elements": []}]}],
                 "selectedArrangement": "a",
                 "arrangements": [{"id": "a", "groups": ["v", "c", "v"]}, {"id": "b", "groups": ["c"]}]}
        draft = copy.deepcopy(saved)
        draft["groups"].insert(1, {"id": "pc", "name": "Pre-Chorus", "slides": [page("pc1")]})
        slides = draft["groups"][2]["slides"]
        slides.insert(2, page("c3") | {"enabled": False, "notes": "do not import"})
        draft["arrangements"] = []
        with self.assertRaises(web.HTTPConflict):
            MyPlan.check_lyric_edits(saved, copy.deepcopy(draft))
        MyPlan.check_lyric_edits(saved, draft, allow_add=True)
        self.assertEqual(draft["arrangements"], [{"id": "a", "groups": ["v", "c", "v", "pc"]},
                                                {"id": "b", "groups": ["c"]}])
        self.assertEqual(slides[2], page("c3") | {"enabled": True})
        self.assertEqual(saved["arrangements"][0]["groups"], ["v", "c", "v"])
        for broken in ([*slides, page("c3")], slides[1:], slides[::-1], [*slides, page("v1")],
                       [*slides, page(" ")], [*slides, {"id": "empty", "elements": [{"text": {"text": " "}}]}]):
            bad = copy.deepcopy(draft)
            bad["groups"][2]["slides"] = copy.deepcopy(broken)
            with self.assertRaises((web.HTTPBadRequest, web.HTTPConflict)):
                MyPlan.check_lyric_edits(saved, bad, allow_add=True)

    def test_lyric_merge_requires_explicit_ids_and_keeps_serialized_booth_data(self):
        def page(key, text):
            return {"id": key, "enabled": True, "elements": [{"text": {"text": text}}]}
        original = {"groups": [{"id": "v", "slides": [page("a", "One\nTwo") | {"notes": "Intro"},
                                                         page("b", "Three\nFour"), page("c", "Five")]}],
                    "arrangements": [{"id": "main", "groups": ["v", "v"]}], "selectedArrangement": "main"}
        draft = {"groups": [{"id": "v", "slides": [page("a", "One\nTwo\nThree\nFour"), page("c", "Five")]}]}
        def apply(saved=original, doc=draft, ids=None, supported=True):
            copy_doc = copy.deepcopy(doc)
            MyPlan.check_lyric_edits(saved, copy_doc, allow_add=True, allow_merge=supported, merged_ids=ids)
            return copy_doc
        for invalid in (None, [], ["a"], ["b", "b"], ["b","c"]):
            with self.assertRaises(web.HTTPConflict):
                apply(ids=invalid)
        with self.assertRaises(web.HTTPConflict):
            apply(ids=["b"], supported=False)
        edited = apply(ids=["b"])
        self.assertEqual(edited["groups"][0]["slides"], [draft["groups"][0]["slides"][0] | {"notes": "Intro"}, page("c","Five")])
        self.assertEqual(edited["arrangements"], original["arrangements"])
        self.assertEqual(len(original["groups"][0]["slides"]), 3)
        for extra in ({"actions": [{"timer": "Keep"}]}, {"notes": "Keep"}, {"label": "Keep"}, {"elements": []},
                      {"lyricLanguages": {"source": "id"}}, {"enabled": False}, {"completion": {"seconds": 10}}):
            protected = copy.deepcopy(original)
            protected["groups"][0]["slides"][1].update(extra)
            with self.assertRaises(web.HTTPUnprocessableEntity):
                apply(protected, ids=["b"])
        dropped = copy.deepcopy(draft)
        dropped["groups"][0]["slides"][0] = page("a", "One\nTwo")
        with self.assertRaises(web.HTTPUnprocessableEntity):
            apply(doc=dropped, ids=["b"])
        # An edit can split another slide in the same draft without moving the third cue.
        changed = copy.deepcopy(draft)
        changed["groups"][0]["slides"].insert(1, page("new", "Additional words"))
        self.assertEqual([p["id"] for p in apply(doc=changed, ids=["b"])["groups"][0]["slides"]], ["a", "new", "c"])

    def test_explicit_slide_deletes_never_consume_merges_notes_or_the_last_lyric(self):
        def page(k):
            return {"id": k, "enabled": True, "elements": [{"text": {"text": k}}]}
        saved = {"groups": [{"id": "v", "slides": [page("a"),page("b"),page("c")]}]}
        result = {"groups": [{"id": "v", "slides": [page("b"),page("c")]}]}
        def remove(ids, doc=result, original=saved, **flags):
            MyPlan.check_lyric_edits(original, copy.deepcopy(doc), allow_add=True, allow_delete=True,
                                   deleted_ids=ids, **flags)
        remove(["a"])
        with self.assertRaises(web.HTTPConflict):
            MyPlan.check_lyric_edits(saved, copy.deepcopy(result), allow_add=True, deleted_ids=["a"])
        for ids in ([], ["b"], ["a","a"], ["c","a"]):
            with self.assertRaises(web.HTTPConflict):
                remove(ids)
        with self.assertRaises(web.HTTPConflict):
            remove(["a"], merged_ids=["a"], allow_merge=True)
        with self.assertRaises(web.HTTPConflict):
            remove(["a","b","c"], {"groups":[{"id":"v", "slides":[]}]})
        for extra in ({"notes":"local"}, {"actions":[{"timer":"Local"}]}, {"lyricLanguages":{"source":"id"}},
                      {"completion":{"seconds":2}}, {"label":"Booth"}, {"elements":[]}):
            doc = copy.deepcopy(saved)
            doc["groups"][0]["slides"][0].update(extra)
            self.assertEqual(MyPlan.protected_slide_ids(doc), ["a"])
            with self.assertRaises(web.HTTPUnprocessableEntity):
                remove(["a"], original=doc)
        with self.assertRaises(web.HTTPUnprocessableEntity):
            remove(["a"], original=saved | {"_protectedSlideIds":["a"]})

    def test_lyrics_keep_the_operator_layout_and_never_lose_an_aligned_translation(self):
        from plan_preparation import slides_of
        source = {"id": "s1", "elements": [{"text": {"text": "Hope\nGrace", "font": "Example"}}]}
        column = {"language": "id", "text": "Harapan\nKasih"}
        original = {"groups": [{"id": "v", "slides": [source]}]}
        draft = copy.deepcopy(original)
        slide = draft["groups"][0]["slides"][0]
        slide["lyricLanguages"] = {"source": "en", "primary": "en", "translations": [column]}
        slide["elements"][0]["text"]["font"] = "Different"
        MyPlan.check_lyric_edits(original, draft)
        self.assertEqual(slide["elements"][0]["text"]["font"], "Example")
        self.assertEqual(slides_of(draft)[0]["text"], "Hope\n(Harapan)\nGrace\n(Kasih)")
        single = copy.deepcopy(original)
        block = single["groups"][0]["slides"][0]
        block["elements"][0]["text"].update(font="Other", text="Changed")
        single["selectedArrangement"] = "other"
        MyPlan.check_lyric_edits(original, single)
        self.assertEqual(block["elements"][0]["text"], {"text": "Changed", "font": "Example"})
        self.assertNotIn("selectedArrangement", single)
        single["groups"][0]["slides"].append(copy.deepcopy(block))
        with self.assertRaises(web.HTTPConflict):
            MyPlan.check_lyric_edits(original, single)
        pair = slide["lyricLanguages"]
        pair.update(primary="id", continuationOf="s0", pairsPerSlide=2)
        pair["translations"].append({"language": "zh", "text": "（希望）\n恩典"})
        saved = copy.deepcopy(draft)
        self.assertEqual(slides_of(saved)[0]["text"], "Harapan\n(Hope)\n（希望）\nKasih\n(Grace)\n(恩典)")
        for change in ({"primary": "zh"}, {"pairsPerSlide": 1}, {"continuationOf": "other"},
                       {"translations": [column]}, {"translations": [column, column]},
                       {"translations": [column, {"language": "zh", "text": "孤单"}]}):
            bad = copy.deepcopy(saved)
            bad["groups"][0]["slides"][0]["lyricLanguages"].update(change)
            with self.assertRaises(web.HTTPBadRequest):
                MyPlan.check_lyric_edits(saved, bad)
        with self.assertRaises(web.HTTPBadRequest):
            MyPlan.check_lyric_edits(saved, original)
        with self.assertRaises(web.HTTPConflict):
            MyPlan.check_lyric_edits(saved, {"groups": []})

    def test_song_order_is_item_specific_and_existing_paths_are_preserved(self):
        changed = copy.deepcopy(self.original)
        existing = changed["segments"][0]["items"][0]
        existing["media"]["path"] = "untrusted.mp4"
        existing["operatorNote"] = "Putar sesudah pengumuman donor darah."
        changed["segments"][0]["items"].append({
            "id": "one-song-use", "presentation": {"presentationId": "song", "path": "untrusted.png",
                                                  "groupOrder": ["verse", "chorus", "chorus"]},
        })
        edit = MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": changed}, self.snapshot)
        video, song = edit["replace"]["segments"][0]["items"]
        self.assertEqual(video["media"]["path"], "approved.mp4")
        self.assertEqual(video["operatorNote"], existing["operatorNote"])
        self.assertEqual(song["presentation"], {"presentationId": "song", "name": "Lagu Pustaka",
                                                "groupOrder": ["verse", "chorus", "chorus"]})

    def test_linked_content_gets_the_booth_category_when_the_client_only_sends_an_id(self):
        changed = copy.deepcopy(self.original)
        sources = [self.song, {"id": "bible", "library": "Ayat"}, {"id": "sermon", "library": "PPT"},
                   {"id": "text", "library": "Teks rundown"}, {"id": "prayer", "library": "Liturgi"}]
        for source in sources:
            changed["segments"][0]["items"].append({"id": source["id"], "presentation": {"presentationId": source["id"]}})
        snap = self.snapshot | {"planCategories": True, "presentations": sources}
        edit = {"id": "rundown", "baseRevision": "4", "replace": changed}
        cards = MyPlan.prepare_edit("editRundown", edit, snap)["replace"]["segments"][0]["items"]
        self.assertEqual([i["libraryCategory"] for i in cards], ["Media", "Song", "Ayat", "PPT", "Teks rundown", "Liturgi"])
        changed["segments"][0]["items"][0]["libraryCategory"] = "PPT"
        with self.assertRaises(web.HTTPBadRequest):
            MyPlan.prepare_edit("editRundown", edit, snap)

    def test_category_is_saved_with_its_own_title_and_reused_by_a_copy(self):
        changed = copy.deepcopy(self.original)
        changed["segments"][0]["items"].extend([
            {"id": "prayer", "placeholder": "Doa syafaat", "libraryCategory": "Liturgi"},
            {"id": "song-use", "libraryCategory": "Song", "planningTitle": "Lagu pengutusan",
             "presentation": {"presentationId": "song"},
             "placement": {"anchorItemId": "prayer", "position": "PLAN_POSITION_AFTER"}},
        ])
        snapshot = self.snapshot | {"planCategories": True}
        edit = {"id": "rundown", "baseRevision": "4", "replace": changed}
        cards = MyPlan.prepare_edit("editRundown", edit, snapshot)["replace"]["segments"][0]["items"]
        self.assertEqual((cards[1]["placeholder"], cards[1]["libraryCategory"]), ("Doa syafaat", "Liturgi"))
        self.assertEqual((cards[2]["planningTitle"], cards[2]["presentation"]["name"]), ("Lagu pengutusan", "Lagu Pustaka"))
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", edit, self.snapshot)
        changed["segments"][0]["items"][2]["libraryCategory"] = "PPT"
        with self.assertRaises(web.HTTPBadRequest):
            MyPlan.prepare_edit("editRundown", edit, snapshot)

        template = {"id": "template", "name": "Minggu", "revision": "8",
                    "segments": changed["segments"][:1]}
        template["segments"][0]["items"] = cards
        snapshot["templates"] = [template]
        copy_edit = {"id": "service", "baseRevision": "0", "copyFrom": {
            "kind": "editTemplate", "id": "template", "revision": "8",
            "date": "2026-12-20", "startMinute": 540,
        }}
        copied = MyPlan.prepare_edit("editRundown", copy_edit, snapshot)["replace"]
        self.assertEqual(copied["date"], "2026-12-20")
        self.assertEqual(copied["startMinute"], 540)
        self.assertNotIn("templateId", copied)
        duplicate = copied["segments"][0]["items"]
        self.assertEqual(duplicate[2]["libraryCategory"], "Song")
        self.assertNotEqual(duplicate[1]["id"], "prayer")
        self.assertEqual(duplicate[2]["placement"]["anchorItemId"], duplicate[1]["id"])
        self.assertEqual(MyPlan.prepare_edit("editRundown", copy_edit, snapshot)["replace"], copied)

    def test_base_document_conflicts_but_playback_changes_do_not_affect_offline_merge(self):
        restarted = self.original | {"revision": "1", "progress": {"run": 3, "itemId": "video"}}
        self.assertEqual(MyPlan.fingerprint(restarted), MyPlan.fingerprint(self.original))
        self.assertNotEqual(MyPlan.fingerprint(restarted | {"name": "Ibadah sore"}), MyPlan.fingerprint(self.original))
        with self.assertRaises(web.HTTPConflict):
            MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "3", "replace": self.original}, self.snapshot)

    def test_assign_and_replace_song_in_a_saved_slot_without_replacing_the_card(self):
        slot = {"id": "opening", "placeholder": "Opening song", "libraryCategory": "Song",
                "durationSeconds": 240, "operatorNote": "Wait for the piano."}
        self.original["segments"][0]["items"].append(slot)
        second = {"id": "other", "name": "Morning praise", "library": "Song"}
        deck = {"id": "deck", "name": "Slides", "library": "PPT"}
        snapshot = self.snapshot | {"planCategories": True, "presentations": [self.song, second, deck]}

        def assign(card):
            next_doc = copy.deepcopy(self.original)
            next_doc["segments"][0]["items"][1] = card
            return MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": next_doc}, snapshot)

        requested = {"id": slot["id"], "planningTitle": slot["placeholder"], "libraryCategory": "Song",
                     "presentation": {"presentationId": "song", "path": "untrusted", "groupOrder": ["a", "b"]}}
        result = assign(requested)
        linked = result["replace"]["segments"][0]["items"][1]
        self.assertNotIn("placeholder", linked)
        self.assertEqual(linked["presentation"], {"presentationId": "song", "name": self.song["name"], "groupOrder": ["a", "b"]})
        for key in ("id", "durationSeconds", "operatorNote"):
            self.assertEqual(linked[key], slot[key])
        for pid in ("deck", "missing"):
            with self.assertRaises(web.HTTPBadRequest):
                assign(requested | {"presentation": {"presentationId": pid}})

        row = {"document": "rundown", "kind": "editRundown", "issue": "", "edit": json.dumps(result),
               "base": MyPlan.fingerprint(self.original), "base_payload": json.dumps(self.original)}
        gateway = object.__new__(MyPlan)
        slot["operatorNote"] = "Start after the prayer."
        merged = gateway.replay(row, snapshot)["editRundown"]["replace"]["segments"][0]["items"][1]
        self.assertEqual(merged["operatorNote"], slot["operatorNote"])
        self.assertEqual(merged["presentation"], linked["presentation"])
        self.assertNotIn("placeholder", merged)
        slot.pop("placeholder")
        slot.update(planningTitle="Opening song", presentation={"presentationId": "other", "name": second["name"]})
        with self.assertRaises(web.HTTPConflict):
            gateway.replay(row, snapshot)
        selected = gateway.replay(row, snapshot, choices={"card/opening/link": "draft"})
        self.assertEqual(selected["editRundown"]["replace"]["segments"][0]["items"][1]["presentation"], linked["presentation"])
        unlinked = assign({"id": slot["id"], "placeholder": "Opening song"})["replace"]["segments"][0]["items"][1]
        self.assertNotIn("presentation", unlinked)
        self.assertEqual(unlinked["placeholder"], "Opening song")
        slot["presentation"]["slideRange"] = {"firstSlideId": "first"}
        with self.assertRaises(web.HTTPConflict):
            assign(requested)

    def test_plan_fields_survive_offline_replay_and_nil_clears_values(self):
        self.original["startMinute"] = 545
        self.original["targetEndMinute"] = 600
        cards = self.original["segments"][0]["items"]
        cards[0]["durationSeconds"] = 180
        cards[0]["clarification"] = {"question": "Video mulai kapan?"}
        cards.append({"id": "sermon", "placeholder": "Khotbah"})
        changed = copy.deepcopy(self.original)
        changed["startMinute"] = 0
        changed["targetEndMinute"] = None
        changed_cards = changed["segments"][0]["items"]
        changed_cards[0].update({
            "durationSeconds": None, "placement": {"anchorItemId": "sermon", "position": "PLAN_POSITION_AFTER", "slideIndex": 0},
            "clarification": {"question": "Video mulai kapan?", "answer": " Setelah pengantar. "},
        })
        offer = {"id": "rundown", "baseRevision": "4", "replace": changed}
        accepted = MyPlan.prepare_edit("editRundown", offer, self.snapshot)
        result = accepted["replace"]
        video, _ = result["segments"][0]["items"]
        self.assertEqual(result["startMinute"], 0)
        self.assertIsNone(result["targetEndMinute"])
        self.assertIsNone(video["durationSeconds"])
        self.assertEqual(video["placement"], changed_cards[0]["placement"])
        self.assertEqual(video["clarification"], cards[0]["clarification"])
        self.assertEqual(MyPlan.prepare_edit("editRundown", accepted, self.snapshot), accepted)

        changed_cards[0]["clarification"]["question"] = "Pertanyaan lama"
        changed_cards[1]["clarification"] = {"question": "Pertanyaan baru"}
        again = MyPlan.prepare_edit("editRundown", offer, self.snapshot)["replace"]["segments"][0]["items"]
        self.assertEqual(again[0]["clarification"], cards[0]["clarification"])
        self.assertNotIn("clarification", again[1])
        changed_cards[0].pop("clarification")
        changed_cards[0]["placement"]["anchorItemId"] = "absent"
        with self.assertRaises(web.HTTPBadRequest):
            MyPlan.prepare_edit("editRundown", offer, self.snapshot)

    def test_song_order_uses_one_conflict_for_custom_sections_and_a_booth_arrangement(self):
        item = {"id": "music", "presentation": {"presentationId": "song", "name": "Morning",
                                                  "arrangement": "default", "path": "booth-only"}}
        self.original["segments"][0]["items"] = [item]
        draft = copy.deepcopy(self.original)
        order = ["verse", "chorus", "chorus"]
        draft["segments"][0]["items"][0]["presentation"]["groupOrder"] = order
        edit = MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": draft}, self.snapshot)
        row = {"document": "rundown", "kind": "editRundown", "issue": "Review changes", "edit": json.dumps(edit),
               "base": MyPlan.fingerprint(self.original), "base_payload": json.dumps(self.original)}
        booth = copy.deepcopy(self.original)
        booth["revision"] = "5"
        saved = booth["segments"][0]["items"][0]
        saved["presentation"]["arrangement"] = "short"
        saved["operatorNote"] = "After the welcome"
        snapshot = self.snapshot | {"rundowns": [booth]}
        gateway = object.__new__(MyPlan)
        with self.assertRaises(web.HTTPConflict):
            gateway.replay(row, snapshot)
        key = "card/music/groupOrder"
        self.assertEqual(gateway.pending_payload(row, snapshot)["conflicts"], [
            {"key": key, "label": "Song order · Morning", "draft": "3 sections", "booth": "Order from myPresenter"},
        ])
        for choice in ("draft", "booth"):
            result = gateway.replay(row, snapshot, choices={key: choice})["editRundown"]["replace"]["segments"][0]["items"][0]
            self.assertEqual(result["presentation"].get("groupOrder", []), order if choice == "draft" else [])
            self.assertEqual(result["presentation"]["arrangement"], "short")
            self.assertEqual(result["presentation"]["path"], "booth-only")
            self.assertEqual(result["operatorNote"], "After the welcome")
        # Identical requests and an unrelated edit never require another decision.
        saved["presentation"]["groupOrder"] = order
        self.assertNotIn("conflicts", gateway.pending_payload(row, snapshot))
        saved["presentation"] = item["presentation"]
        merged = gateway.replay(row, snapshot)["editRundown"]["replace"]["segments"][0]["items"][0]
        self.assertEqual(merged["presentation"]["groupOrder"], order)
        self.assertEqual(merged["operatorNote"], "After the welcome")

    def test_replay_resolves_the_category_with_its_reading_or_song_language(self):
        service = object.__new__(MyPlan)
        base = copy.deepcopy(self.original)
        card = {"id": "card", "placeholder": "Response", "libraryCategory": "Liturgi"}
        base["segments"][0]["items"] = [card]
        snap = self.snapshot | {"rundowns": [base], "planProtocol": 42, "planCategories": True}
        reading = "Jemaat menjawab bersama."
        for linked in (False, True):
            song = {"id": "card", "libraryCategory": "Song", "sungLanguage": "en"}
            if linked:
                song["presentation"] = {"presentationId": "song", "name": self.song["name"]}
            else:
                song["placeholder"] = card["placeholder"]
            for pic, operator in [(card | {"liturgyText": reading}, song), (song, card | {"liturgyText": reading})]:
                with self.subTest(linked=linked, pic=pic["libraryCategory"]):
                    draft, booth = copy.deepcopy(base), copy.deepcopy(base)
                    draft["segments"][0]["items"] = [pic | {"durationSeconds": 50}]
                    booth["segments"][0]["items"] = [operator | {"operatorNote": "Stand"}]
                    booth["revision"] = "5"
                    checked = MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": draft}, snap)
                    row = {"document": "rundown", "kind": "editRundown", "issue": "Review changes",
                           "edit": json.dumps(checked), "base": MyPlan.fingerprint(base), "base_payload": json.dumps(base)}
                    latest = snap | {"rundowns": [booth]}
                    with self.assertRaises(web.HTTPConflict):
                        service.replay(row, latest)
                    conflict, = service.pending_payload(row, latest)["conflicts"]
                    for choice, expected in (("draft", pic), ("booth", operator)):
                        self.assertIn(reading if "liturgyText" in expected else "English", conflict[choice])
                        result = service.replay(row, latest, choices={conflict["key"]: choice})
                        saved = result["editRundown"]["replace"]["segments"][0]["items"][0]
                        self.assertEqual((saved["durationSeconds"], saved["operatorNote"]), (50, "Stand"))
                        self.assertEqual(saved["libraryCategory"], expected["libraryCategory"])
                        for field in ("liturgyText", "sungLanguage", "presentation", "placeholder"):
                            self.assertEqual(saved.get(field, ""), expected.get(field, ""))

    def test_booth_deletion_ignores_empty_fields_and_derived_categories_but_checks_real_edits(self):
        from plan_conflicts import merge_plan
        base = copy.deepcopy(self.original)
        base["segments"][0]["items"].extend([
            {"id": "prayer", "placeholder": "Prayer", "libraryCategory": "Liturgi"},
            {"id": "song", "presentation": {"presentationId": "song", "name": self.song["name"]}},
        ])
        booth = copy.deepcopy(base)
        booth["segments"][0]["items"] = []
        draft = MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": base},
                                    self.snapshot | {"planCategories": True, "rundowns": [base]})["replace"]
        draft["date"] = "2030-07-14"
        merged, conflicts = merge_plan(base, draft, booth)
        self.assertFalse(conflicts)
        self.assertEqual((merged["date"], merged["segments"][0]["items"]), (draft["date"], []))
        for index, change in enumerate(({"planningTitle": "Intro"}, {"libraryCategory": "Song"}, {"durationSeconds": 0})):
            changed = copy.deepcopy(draft)
            changed["segments"][0]["items"][index].update(change)
            self.assertEqual([c["key"] for c in merge_plan(base, changed, booth)[1]], ["segments"])

    def test_disjoint_offline_edits_merge_and_conflicts_keep_both_values(self):
        draft = copy.deepcopy(self.original)
        draft["startMinute"] = 530
        draft_card = draft["segments"][0]["items"][0]
        draft_card["operatorNote"] = "Sesudah khotbah."
        draft["segments"][0]["items"].append({"id": "song-use", "presentation": {"presentationId": "song"}})
        edit = MyPlan.prepare_edit("editRundown", {"id": "rundown", "baseRevision": "4", "replace": draft}, self.snapshot)
        row = {"document": "rundown", "kind": "editRundown", "issue": "", "edit": json.dumps(edit),
               "base": MyPlan.fingerprint(self.original), "base_payload": json.dumps(self.original)}
        booth = copy.deepcopy(self.original)
        booth["targetEndMinute"] = 615
        booth["revision"] = "7"
        snapshot = self.snapshot | {"rundowns": [booth]}
        gateway = object.__new__(MyPlan)
        changes = gateway.replay(row, snapshot)["editRundown"]
        self.assertEqual(changes["baseRevision"], "7")
        self.assertEqual(changes["replace"]["startMinute"], 530)
        self.assertEqual(changes["replace"]["targetEndMinute"], 615)
        self.assertEqual(len(changes["replace"]["segments"][0]["items"]), 2)
        booth["segments"][0]["items"][0]["operatorNote"] = "Sesudah kolekte."
        with self.assertRaises(web.HTTPConflict):
            gateway.replay(row, snapshot)
        pending = gateway.pending_payload(row | {"issue": "Perlu ditinjau"}, snapshot)
        self.assertEqual(pending["conflicts"], [{"key": "card/video/operatorNote", "label": "Operator note · Video",
                                                "draft": "Sesudah khotbah.", "booth": "Sesudah kolekte."}])
        self.assertEqual(len(pending["conflictToken"]), 64)
        merged = gateway.replay(row, snapshot, choices={"card/video/operatorNote": "booth"})["editRundown"]["replace"]
        self.assertEqual(merged["segments"][0]["items"][0]["operatorNote"], "Sesudah kolekte.")
        self.assertEqual(merged["startMinute"], 530)


class PlanTransfers(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.gateway = Gateway(Path(folder.name) / "gateway.sqlite", "g" * 32, "e" * 32, "http://127.0.0.1")
        self.addCleanup(self.gateway.db.close)
        self.plan = MyPlan(self.gateway, "http://127.0.0.1", "http://127.0.0.1/api", "gkbj")

    async def test_privacy_page_is_public_and_revalidated(self):
        app = web.Application()
        self.plan.routes(app)
        with tempfile.TemporaryDirectory() as folder:
            root = self.plan.web_root = Path(folder)
            (root / "_expo").mkdir()
            (root / "index.html").touch()
            (root / "myplan-sw.js").touch()
            (root / "privacy.html").write_text("Privacy policy")
            async with TestClient(TestServer(app)) as client:
                self.plan.origin = str(client.make_url("/"))
                async with client.get("/privacy.html") as reply:
                    self.assertEqual(reply.status, 200)
                    self.assertEqual(reply.content_type, "text/html")
                    self.assertEqual(reply.headers["Cache-Control"], "no-cache")
                    self.assertEqual(await reply.text(), "Privacy policy")

    async def test_font_assets_have_explicit_media_types(self):
        app = web.Application()
        app.router.add_get(r"/{asset:assets/.+}", self.plan.asset)
        async with TestClient(TestServer(app)) as client:
            self.plan.origin = str(client.make_url("/"))
            with tempfile.TemporaryDirectory() as folder:
                self.plan.web_root = Path(folder)
                (self.plan.web_root / "index.html").touch()
                (self.plan.web_root / "myplan-sw.js").touch()
                (self.plan.web_root / "_expo").mkdir()
                assets = self.plan.web_root / "assets"
                assets.mkdir()
                for extension in ("woff", "woff2", "ttf"):
                    name = "inter." + extension
                    (assets / name).write_bytes(b"font")
                    async with client.get("/assets/" + name) as reply:
                        self.assertEqual(reply.status, 200)
                        self.assertEqual(reply.content_type, "font/" + extension)
                        self.assertIn("immutable", reply.headers["Cache-Control"])
                        self.assertEqual(await reply.read(), b"font")

    def test_disconnected_booth_cannot_block_other_transfers(self):
        database = self.gateway.db
        for booth in ("offline", "online", "other"):
            database.execute("INSERT INTO booths VALUES (?,?,?,?,?,?)", (booth, booth, "", booth, 1, 1))
            database.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", (booth, '{"epoch":"e"}', 1))
            for index in range(41 if booth == "offline" else 2):
                result = self.plan.enqueue(booth, "gkbj:pic", "editRundown", {
                    "id": f"service-{index}", "baseRevision": "0", "replace": {"segments": []},
                }, "e")
                self.assertEqual(json.loads(result.text)["draft"]["revision"], "0")
        ready = self.plan.ready_transfers({"online", "other"})
        self.assertEqual([(p["booth"], p["document"]) for p in ready], [("online", "service-0"), ("other", "service-0")])

    def offline_rundown(self):
        self.plan.identity = lambda request: {"church": "gkbj", "member": "pic", "name": "PIC"}
        self.plan.paired = lambda booth, account: {"online": False}
        segments = [{"id": "a", "name": "Song", "media": {"stageTimerSeconds": 300}},
                    {"id": "b", "name": "Reading", "media": {"stageTimerSeconds": 120, "backgroundPath": "booth.png"}}]
        snapshot = {"epoch": "e", "planProtocol": 56, "rundowns": [
            {"id": "doc", "name": "Sunday", "revision": "1", "segments": segments}
        ]}
        self.gateway.db.execute("INSERT INTO booths VALUES (?,?,?,?,?,?)", ("booth", "Booth", "", "test", 1, 1))
        self.gateway.db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", ("booth", json.dumps(snapshot), 1))
        return snapshot

    def test_timer_removal_survives_reopen_second_edit_and_replay(self):
        snapshot = self.offline_rundown()
        draft = copy.deepcopy(snapshot["rundowns"][0])
        for segment in draft["segments"]:
            segment["media"] = {"stageTimerSeconds": None}
        edit = {"id": "doc", "baseRevision": "1", "replace": draft}
        saved = json.loads(self.plan.enqueue("booth", "gkbj:pic", "editRundown", edit, "e").text)
        row = self.plan.ready_transfers({"booth"})[0]
        reopened = self.plan.pending_payload(row, snapshot)
        self.assertEqual(saved["draft"], reopened["draft"])
        self.assertEqual(saved["pendingToken"], reopened["pendingToken"])
        edit["replace"] = reopened["draft"] | {"name": "Sunday morning"}
        self.plan.enqueue("booth", "gkbj:pic", "editRundown", edit, "e", pending_token=saved["pendingToken"])
        row = self.plan.ready_transfers({"booth"})[0]
        for name in ("Song", "Booth edit"):
            snapshot["rundowns"][0]["segments"][0]["name"] = name
            replayed = self.plan.replay(row, snapshot)["editRundown"]["replace"]
            self.assertEqual(replayed["name"], "Sunday morning")
            self.assertEqual(replayed["segments"][0]["name"], name)
            self.assertNotIn("media", replayed["segments"][0])
            self.assertEqual(replayed["segments"][1]["media"], {"backgroundPath": "booth.png"})
        snapshot["rundowns"][0]["segments"][0]["media"]["stageTimerSeconds"] = 600
        with self.assertRaises(web.HTTPConflict):
            self.plan.replay(row, snapshot)
        for choice in ("draft", "booth"):
            replayed = self.plan.replay(row, snapshot, choices={"a/stageTimerSeconds": choice})
            first = replayed["editRundown"]["replace"]["segments"][0]
            self.assertEqual(first.get("media"), None if choice == "draft" else {"stageTimerSeconds": 600})

    async def test_stale_tab_cannot_replace_cancel_or_recreate_another_transfer(self):
        snapshot = self.offline_rundown()
        edit = {"id": "doc", "baseRevision": "1", "replace": snapshot["rundowns"][0] | {"name": "First"}}
        body = {"kind": "editRundown", "epoch": "e", "edit": edit}
        app = web.Application()
        app.router.add_post("/{id}", self.plan.plans)
        app.router.add_delete("/{id}/{kind}/{document}", self.plan.pending)
        async with TestClient(TestServer(app)) as client:
            first = await (await client.post("/booth", json=body)).json()
            version = first["pendingToken"]
            # A retry after a lost response is safe.
            self.assertEqual((await client.post("/booth", json=body)).status, 202)
            edit["replace"]["name"] = "Second"
            self.assertEqual((await client.post("/booth", json=body)).status, 409)
            body["pendingToken"] = version
            second = await (await client.post("/booth", json=body)).json()
            self.assertNotEqual(version, second["pendingToken"])
            edit["replace"]["name"] = "Stale"
            self.assertEqual((await client.post("/booth", json=body)).status, 409)
            cancel = "/booth/editRundown/doc?version="
            self.assertEqual((await client.delete(cancel + version)).status, 409)
            row = self.plan.ready_transfers({"booth"})[0]
            self.assertEqual(self.plan.pending_payload(row, snapshot)["draft"]["name"], "Second")
            self.assertEqual((await client.delete(cancel + second["pendingToken"])).status, 200)
            self.assertEqual((await client.post("/booth", json=body)).status, 409)
            self.assertFalse(self.plan.ready_transfers({"booth"}))

    async def test_conflict_resolution_cannot_be_canceled_while_booth_receives_it(self):
        snapshot = self.offline_rundown()
        edit = {"id": "doc", "baseRevision": "1", "replace": snapshot["rundowns"][0] | {"name": "PIC"}}
        self.plan.enqueue("booth", "gkbj:pic", "editRundown", edit, "e")
        row = self.plan.ready_transfers({"booth"})[0]
        self.plan.finish_pending(row, "Review changes")
        self.plan.paired = lambda booth, account: {"online": True}
        snapshot["rundowns"][0]["name"] = "Booth"
        request = {"choices": {"name": "draft"}, "conflictToken": self.plan.conflict_token(row, snapshot["rundowns"][0])}
        url = "/booth/editRundown/doc"

        async def exchange(booth, identity, resolve):
            self.assertEqual(resolve(snapshot)["editRundown"]["replace"]["name"], "PIC")
            self.assertEqual((await client.delete(url + "?version=" + self.plan.pending_token(row))).status, 409)
            self.assertEqual((await client.post(url, json=request)).status, 409)
            return {"done": {"revision": "2"}}, "e"

        self.gateway.plan_exchange = exchange
        app = web.Application()
        app.router.add_route("*", "/{id}/{kind}/{document}", self.plan.pending)
        async with TestClient(TestServer(app)) as client:
            self.assertEqual((await client.post(url, json=request)).status, 200)
        self.assertFalse(self.plan.sending)
        self.assertIsNone(self.gateway.db.execute("SELECT 1 FROM plan_pending").fetchone())

    async def test_large_rundown_can_be_saved_within_the_item_limit(self):
        self.plan.identity = lambda request: {"church": "gkbj", "member": "pic", "name": "PIC"}
        self.plan.paired = lambda booth, account: {"online": False}
        self.gateway.db.execute("INSERT INTO booths VALUES (?,?,?,?,?,?)", ("booth", "Booth", "", "test", 1, 1))
        self.gateway.db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)", ("booth", '{"epoch":"e"}', 1))
        app = web.Application(client_max_size=128 * 1024)
        app.router.add_post("/{id}", self.plan.plans)
        cards = [{"id": f"card-{n}", "placeholder": "Announcements", "durationSeconds": 60,
                  "operatorNote": "Start video after the first slide."} for n in range(1200)]
        body = {"kind": "editRundown", "epoch": "e", "edit": {"id": "doc", "baseRevision": "0",
                "replace": {"segments": [{"id": "opening", "items": cards}]}}}
        async with TestClient(TestServer(app)) as client:
            async with client.post("/booth", json=body) as reply:
                self.assertEqual(reply.status, 202)
                self.assertEqual(len((await reply.json())["draft"]["segments"][0]["items"]), 1200)
            cards.append({"id": "extra", "placeholder": "More"})
            self.assertEqual((await client.post("/booth", json=body)).status, 400)

    async def test_undo_after_save_recovers_only_the_original_booth_media(self):
        self.plan.identity = lambda request: {"church": "gkbj", "member": "pic", "name": "PIC"}
        self.plan.paired = lambda booth, account: {"online": True}
        card = {"id": "video", "media": {"name": "Video", "path": "original.mp4"}}
        original = {"id": "doc", "revision": "1", "name": "Sunday",
                    "segments": [{"id": "opening", "name": "Opening", "items": [card]}]}
        snapshot = {"rundowns": [original]}

        async def exchange(booth, client, prepare, **options):
            change = prepare(snapshot)["editRundown"]
            revision = str(int(change["baseRevision"]) + 1)
            snapshot["rundowns"] = [change["replace"] | {"revision": revision}]
            return {"done": {"id": "doc", "revision": revision}}, "epoch"

        self.gateway.plan_exchange = exchange
        app = web.Application()
        app.router.add_post("/{id}", self.plan.plans)
        async with TestClient(TestServer(app)) as client:
            body = {"kind": "editRundown", "epoch": "epoch", "edit": {"id": "doc", "baseRevision": "1",
                    "replace": {"segments": [{"id": "opening", "name": "Opening"}]}}}
            async with client.post("/booth", json=body) as reply:
                proof = (await reply.json())["restore"]
            body["edit"].update(baseRevision="2", replace=copy.deepcopy(original))
            body["edit"]["replace"]["segments"][0]["items"][0]["media"]["path"] = "changed.mp4"
            self.assertEqual((await client.post("/booth", json=body)).status, 422)
            body["restore"] = proof
            self.assertEqual((await client.post("/other", json=body)).status, 422)
            tampered = proof | {"content": proof["content"].replace("original.mp4", "changed.mp4")}
            self.assertEqual((await client.post("/booth", json=body | {"restore": tampered})).status, 422)
            self.gateway.db.execute("INSERT INTO booths VALUES (?,?,?,?,?,?)", ("booth", "Booth", "", "test", 1, 1))
            self.gateway.db.execute("INSERT INTO plan_snapshots VALUES (?,?,?)",
                                    ("booth", json.dumps(snapshot | {"epoch": "epoch"}), 1))
            self.plan.paired = lambda booth, account: {"online": False}
            async with client.post("/booth", json=body) as queued:
                self.assertEqual(queued.status, 202)
                version = (await queued.json())["pendingToken"]
            body["edit"]["replace"]["segments"][0]["items"][0]["operatorNote"] = "Second edit"
            second = {k: v for k, v in body.items() if k != "restore"}
            self.assertEqual((await client.post("/booth", json=second | {"pendingToken": version})).status, 202)
            row = self.plan.ready_transfers({"booth"})[0]
            restored = self.plan.replay(row, snapshot)["editRundown"]["replace"]["segments"][0]["items"][0]
            self.assertEqual(restored["media"], card["media"])
            self.assertEqual(restored["operatorNote"], "Second edit")
            self.plan.paired = lambda booth, account: {"online": True}
            self.assertEqual((await client.post("/booth", json=body)).status, 409)
            self.plan.finish_pending(row, "")
            self.assertEqual((await client.post("/booth", json=body)).status, 200)
            restored = snapshot["rundowns"][0]["segments"][0]["items"][0]
            self.assertEqual(restored["media"], card["media"])
            body["edit"]["baseRevision"] = "3"
            self.assertEqual((await client.post("/booth", json=body)).status, 422)


class Assignments(unittest.IsolatedAsyncioTestCase):
    async def test_email_session_reuses_faithflow_and_current_superadmin_permissions(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        gateway = Gateway(Path(folder.name) / "gateway.sqlite", "g" * 32, "e" * 32, "http://127.0.0.1")
        plan = MyPlan(gateway, "http://127.0.0.1", "http://127.0.0.1/api", "gkbj")
        upstream_token = "a" * 48
        role = "staff"
        member = {"id": "pic", "church_id": "gkbj", "full_name": "PIC", "is_active": True, "phone": "628123456789"}

        async def faith(method, path, **options):
            if path == "/auth/login":
                self.assertEqual(options["data"], {"email": "staff@example.test", "password": "test-only", "church_id": "gkbj"})
                return {"access_token": upstream_token, "refresh_token": "never stored"}
            self.assertEqual(options["token"], "Bearer " + upstream_token)
            return {"/auth/me": {"id": "actor", "role": role, "is_active": True},
                    "/members/": [member], "/members/pic": member}[path]

        plan.faith = faith
        async with TestClient(TestServer(gateway.app(plan=plan))) as client:
            plan.origin = str(client.make_url("/")).rstrip("/")
            headers = {"Origin": plan.origin}
            credentials = {"email": "Staff@example.test", "password": "test-only"}
            async with client.post("/plan/api/admin/session", headers=headers, json=credentials) as r:
                self.assertEqual(r.status, 403)
            role = "super_admin"
            async with client.post("/plan/api/admin/session", headers=headers, json=credentials) as r:
                self.assertEqual(r.status, 200)
                self.assertNotIn(upstream_token, await r.text())
                cookie = r.cookies["myplan_admin"]
                self.assertTrue(cookie["httponly"])
                self.assertEqual(cookie["path"], "/plan/api/admin")
                self.assertEqual(cookie["samesite"], "Strict")
                self.assertNotEqual(cookie.value, upstream_token)
                headers["Cookie"] = "myplan_admin=" + cookie.value
            async with client.get("/plan/api/me", headers=headers) as r:
                self.assertEqual(r.status, 401)
            async with client.put("/plan/api/admin/members/pic", headers=headers) as r:
                self.assertEqual(await r.json(), {"assigned": True})
            async with client.get("/plan/api/admin/members?q=PI", headers=headers) as r:
                self.assertTrue((await r.json())[0]["assigned"])
            role = "staff"
            async with client.delete("/plan/api/admin/members/pic", headers=headers) as r:
                self.assertEqual(r.status, 403)
            async with client.delete("/plan/api/admin/session", headers=headers) as r:
                self.assertEqual(r.status, 200)
            async with client.get("/plan/api/admin/session", headers=headers) as r:
                self.assertEqual(r.status, 401)
        gateway.db.close()

    async def test_dashboard_origin_superadmin_assignment_phone_otp_and_revocation(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        gateway = Gateway(Path(directory.name) / "test.db", "g" * 32, "e" * 32, "http://127.0.0.1")
        self.addCleanup(gateway.db.close)
        plan = MyPlan(gateway, "http://127.0.0.1", "http://127.0.0.1/api", "gkbj")
        plan.admin_origin = "https://admin.example.test"
        member = {"id": "pic", "church_id": "gkbj", "full_name": "PIC", "is_active": True, "phone": "628123456789"}
        role = "super_admin"
        calls = []

        async def faith(method, path, **kwargs):
            calls.append((method, path, kwargs.get("data")))
            return {
                "/auth/me": {"id": "superadmin", "role": role, "is_active": True},
                "/members/": [
                    member | {"photo_thumbnail_url": "https://files.flow.gkbj.org/fixtures/thumb.png",
                              "photo_url": "https://files.flow.gkbj.org/fixtures/full.png"},
                    member | {"id": "second-pic", "photo_thumbnail_url": "https://elsewhere.example/avatar.png",
                              "photo_url": "https://files.flow.gkbj.org:8443/fixtures/full.png"},
                    member | {"church_id": "another-church"},
                ],
                "/members/pic": member,
                "/member-auth/send-otp": {"success": True},
                "/member-auth/verify-otp": {"access_token": "fixture", "member": member},
            }[path]

        plan.faith = faith
        async with TestClient(TestServer(gateway.app(plan=plan))) as client:
            plan.origin = str(client.make_url("/")).rstrip("/")
            headers = {"Origin": plan.admin_origin, "Authorization": "Bearer " + "a" * 42}
            base = "/plan/api/admin/members"
            async with client.options(base + "/pic", headers=headers | {"Access-Control-Request-Method": "PUT"}) as r:
                self.assertEqual(r.status, 204)
                self.assertEqual(r.headers["Access-Control-Allow-Origin"], plan.admin_origin)
            async with client.put(base + "/pic", headers=headers | {"Origin": "https://untrusted.example.test"}) as r:
                self.assertEqual(r.status, 403)
                self.assertIsNone(r.headers.get("Access-Control-Allow-Origin"))
            role = "staff"
            async with client.put(base + "/pic", headers=headers) as r:
                self.assertEqual(r.status, 403)
            role = "super_admin"
            async with client.put(base + "/pic", headers=headers) as r:
                self.assertEqual(await r.json(), {"assigned": True})
            async with client.get(base + "?q=PI", headers=headers) as r:
                self.assertEqual(await r.json(), [
                    {"id": "pic", "name": "PIC", "canSignIn": True, "assigned": True,
                     "photo": "https://files.flow.gkbj.org/fixtures/thumb.png"},
                    {"id": "second-pic", "name": "PIC", "canSignIn": True, "assigned": False},
                ])
            origin = {"Origin": plan.origin}
            otp = "/plan/api/otp"
            for phone in ("08123456789", "+628123456789", "628123456789", "0812-3456-789"):
                async with client.post(otp + "/send", headers=origin, json={"phone": phone}) as r:
                    self.assertEqual(r.status, 200)
            async with client.post(otp + "/send", headers=origin, json={"phone": "628123456789"}) as r:
                self.assertEqual(r.status, 429)
            async with client.post(otp + "/verify", headers=origin, json={"phone": "08123456789", "otp": "1234"}) as r:
                self.assertEqual(await r.json(), {"name": "PIC"})
                self.assertTrue(r.cookies["myplan_session"]["httponly"])
                session = {"Cookie": "myplan_session=" + r.cookies["myplan_session"].value}
            async with client.get("/plan/api/me", headers=session) as r:
                self.assertEqual(r.status, 200)
            async with client.delete(base + "/pic", headers=headers) as r:
                self.assertEqual(await r.json(), {"assigned": False})
            async with client.get("/plan/api/me", headers=session) as r:
                self.assertEqual(r.status, 401)
        self.assertEqual(sum(path.endswith("send-otp") for _, path, _ in calls), 4)
        self.assertEqual([tuple(event) for event in gateway.db.execute(
            "SELECT actor,member,granted FROM plan_access_events ORDER BY rowid",
        )], [("superadmin", "pic", 1), ("superadmin", "pic", 0)])


class PreparationQueue(unittest.IsolatedAsyncioTestCase):
    async def test_canva_requires_confirmed_public_slides_before_a_card_can_use_them(self):
        gateway = Gateway(":memory:", "g" * 32, "e" * 32, "http://127.0.0.1")
        self.addCleanup(gateway.db.close)
        plan = object.__new__(MyPlan)
        plan.gateway = gateway
        plan.identity = lambda request: {"church": "test", "member": "pic", "name": "PIC"}
        plan.paired = lambda booth, account: {"online": True}
        gateway.plan_features["booth"] = {"canva"}
        prep = Preparation(plan)
        calls = []

        async def exchange(booth, client, action, **limits):
            calls.append(action["importDeck"]["canvaUrl"])
            if len(calls) == 1:
                return {"error": {"message": "Canva: link"}}, None
            return {"deckImported": {"canvaPages": 3, "canvaClips": 2, "presentationId": "canva-d",
                                     "revision": 1, "deck": {"file": "Sermon"}}}, None

        gateway.plan_call = exchange
        app = gateway.app()
        app.router.add_post("/canva/{id}", prep.canva)
        app.router.add_get("/canva/{id}/{ticket}", prep.canva)
        async with TestClient(TestServer(app)) as client:
            url = "/canva/booth"
            for bad in ["https://www.canva.com/design/a/b/edit", "https://canva.link.example.org/a"]:
                async with client.post(url, json={"url": bad}) as response:
                    self.assertEqual(response.status, 400)
            self.assertFalse(calls)
            for slug in ["collaboration", "public"]:
                async with client.post(url, json={"url": "https://canva.link/" + slug}) as response:
                    ticket = (await response.json())["pending"]
                async with client.get(url + "/" + ticket) as response:
                    data = await response.json()
                    if slug == "collaboration":
                        self.assertIn("public view link", data["error"])
                        self.assertNotIn("presentation", data)
                    else:
                        self.assertEqual(data["presentation"]["id"], "canva-d")
                        self.assertEqual((data["pages"], data["clips"]), (3, 2))

    def test_lyric_service_failure_cannot_return_local_only_results(self):
        review = {"status": "LYRIC_REFERENCE_STATUS_UNAVAILABLE", "suggestions": [{"after": "Darahku"}]}
        for result in (review, {"presentation": {"id": "draft"}, "review": review}):
            with self.assertRaises(web.HTTPServiceUnavailable):
                Gateway.checked_lyrics(result)
        for status in ("LYRIC_REFERENCE_STATUS_MATCHED", "LYRIC_REFERENCE_STATUS_NO_MATCH"):
            self.assertEqual(Gateway.checked_lyrics({"status": status}), {"status": status})

    async def test_titleless_lyrics_reuse_the_song_by_id_and_never_overwrite_a_title_match(self):
        gateway = Gateway(":memory:", "g" * 32, "e" * 32, "http://127.0.0.1")
        self.addCleanup(gateway.db.close)
        plan = object.__new__(MyPlan)
        plan.gateway = gateway
        plan.identity = lambda request: {"church": "test", "member": "pic", "name": "PIC"}
        plan.paired = lambda booth, account: {"online": True}
        existing = {"id": "known", "name": "A different title", "library": "Song"}
        saved = {"id": "known", "name": "A different title"}
        proposal = {"presentation": saved, "itemGroupOrder": ["c", "v", "c"]}
        requests = []

        async def exchange(booth, client, action, **limits):
            requests.append(action({"presentations": [existing, {"id": "poster", "library": "Media", "name": "New"}]}))
            return {"songProposal": proposal}, "epoch"

        gateway.plan_exchange = exchange
        app = gateway.app()
        app.router.add_post("/lyrics/{id}", plan.lyrics)
        async with TestClient(TestServer(app)) as client:
            async def prepare(**fields):
                async with client.post("/lyrics/booth", json={"text": "Opening line", **fields}) as response:
                    self.assertEqual(response.status, 200)
                    return await response.json()

            self.assertEqual(await prepare(title=""), proposal | {"fromLibrary": True})
            self.assertTrue(requests[-1]["proposeSong"]["reuseWithItemOrder"])
            self.assertFalse(requests[-1]["proposeSong"].get("reviewOnly", False))
            proposal = {"presentation": {"id": "other", "name": "A different title"}}
            self.assertEqual(await prepare(title=""), {"existingSongs": [saved]})
            proposal = {"presentation": {"id": "new", "name": "New"}}
            self.assertIn("preparation", await prepare(reviewOnly=True))
            self.assertTrue(requests[-1]["proposeSong"]["reviewOnly"])

    async def test_gateway_restart_ends_events_without_signing_out_the_pic(self):
        gateway = Gateway(":memory:", "g" * 32, "e" * 32, "http://127.0.0.1")
        self.addCleanup(gateway.db.close)
        plan = object.__new__(MyPlan)
        plan.gateway = gateway
        plan.identity = lambda request: {"church": "test", "member": "pic", "name": "PIC"}
        plan.file_sync = SimpleNamespace(activity={}, enabled=lambda _: False)
        gateway.plan_list = lambda account: [{"id": "booth"}]
        app = gateway.app()
        app.router.add_get("/booths/{id}/events", plan.watch)
        async with TestClient(TestServer(app)) as client:
            async with client.get("/booths/booth/events") as response:
                self.assertEqual(await response.content.readuntil(b"\n\n"), b": Ready\n\n")
                async with asyncio.timeout(2):
                    await app.shutdown()
                    self.assertEqual(await response.read(), b"")
                self.assertFalse(gateway.plan_watchers)

    async def test_preview_uses_a_library_revision_or_a_signed_passage_on_an_audience_screen(self):
        gateway = Gateway(":memory:", "g" * 32, "e" * 32, "http://127.0.0.1")
        self.addCleanup(gateway.db.close)
        plan = object.__new__(MyPlan)
        plan.gateway = gateway
        plan.identity = lambda request: {"church": "test", "member": "pic", "name": "PIC"}
        plan.paired = lambda booth, account: {"online": True}
        gateway.plan_features["booth"] = {"slidePreview"}
        snapshot = {"presentations": [{"id": "song", "revision": "4"}], "screens": [
            {"id": "led", "width": 1920, "height": 1080},
            {"id": "stage", "width": 800, "height": 600, "stage": True},
        ]}
        png = bytes.fromhex("89504e470d0a1a0a")
        calls = []

        async def exchange(booth, client, action, **limits):
            calls.append(action(snapshot))
            return {"outputPicture": {"png": base64.b64encode(png).decode(), "missingFonts": ["Private"]}}, "epoch"

        gateway.plan_exchange = exchange
        app = web.Application()
        Preparation(plan).routes(app)
        path = "/plan/api/booths/booth/preview-slide"
        selection = {"presentation": "song", "revision": "4", "screen": "led", "index": 0}
        async with TestClient(TestServer(app)) as client:
            async with client.post(path, json=selection) as response:
                self.assertEqual(response.status, 200)
                self.assertEqual(await response.read(), png)
                self.assertEqual(response.headers["Cache-Control"], "no-store")
                self.assertEqual(response.headers["X-Slide-Warnings"], "missingFonts")
            for change, status in [({"revision": "3"}, 409), ({"screen": "stage"}, 409),
                                   ({"index": False}, 400), ({"slide": {"elements": []}}, 400)]:
                async with client.post(path, json=selection | change) as response:
                    self.assertEqual(response.status, status)
            passage = {"query": "Yoh 3:16", "bible": "TB", "slideParts": 0, "verseNumbers": True,
                       "preparation": "4102444800.invalid"}
            async with client.post(path, json={"screen": "led", "index": 0, "passage": passage}) as response:
                self.assertEqual(response.status, 409)
            self.assertEqual(calls, [{"previewSlide": selection}])
            gateway.plan_features["booth"].add("lyricPreview")
            snapshot["presentations"][0]["library"] = "Song"
            lyric = {"words": ["Pagi"], "languages": {"source": "id", "primary": "id",
                     "translations": [{"language": "en", "text": "Morning"}]}}
            preview = {"screen": "led", "index": 0, "lyric": lyric}
            for args in (preview, selection | preview):
                self.assertEqual((await client.post(path, json=args)).status, 200)
                self.assertEqual(calls[-1], {"previewSlide": args})
            for change in ({"index": 1}, {"lyric": lyric | {"actions": []}}, {"screen": "stage"},
                           {"lyric": lyric | {"words": ["Two\nlines"]}}):
                self.assertIn((await client.post(path, json=preview | change)).status, (400, 409))

    async def test_save_waits_for_a_simultaneous_snapshot(self):
        gateway = Gateway(":memory:", "g" * 32, "e" * 32, "http://127.0.0.1")
        started, fetched = asyncio.Event(), asyncio.Event()
        sequence = []

        async def booth_call(_booth, _client, action, **_limits):
            if action is None:
                started.set()
                await fetched.wait()
                sequence.append("snapshot")
            else:
                sequence.append("save")

        gateway.plan_call = booth_call
        try:
            read = asyncio.create_task(gateway.plan_exchange("booth", ("browser", "", "")))
            await started.wait()
            write = asyncio.create_task(gateway.plan_exchange("booth", ("browser", "", ""), {"editRundown": {}}))
            await asyncio.sleep(0)
            self.assertFalse(write.done())
            fetched.set()
            await asyncio.gather(read, write)
            self.assertEqual(sequence, ["snapshot", "save"])
            self.assertFalse(gateway.plan_locks)
        finally:
            fetched.set()
            gateway.db.close()
