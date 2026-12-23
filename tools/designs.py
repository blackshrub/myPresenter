"""Writes ui/assets/designs.json: the ready-made elements, in 1920 x 1080 slide pixels (proto3 JSON).
Then draw them with the booth, which also stores where each plate falls around the sample words:
  python3 tools/designs.py ui/assets/designs.json
  cargo run -q --manifest-path core/Cargo.toml --bin render_designs -- ui/assets/designs.json ui/assets/designs --width 400 --fix-rects
"""
import json, sys

SANS, SERIF = "Plus Jakarta Sans", "Newsreader 72pt"
FIXED = "@fixed-text"
GOLD = [0.886, 0.753, 0.486, 1]
GOLD_DARK = [0.487, 0.414, 0.267, 1]
WHITE = [1, 1, 1, 1]
INK = [0.078, 0.086, 0.106, 1]


def white(a):
    return [1, 1, 1, a]


def text(rect, txt, size, color, font=SANS, bold=False, italic=False, caps=False, align="LEFT", valign="TOP",
         field=None, slot=None, fit=False, group="a"):
    t = {"name": slot if slot is not None else FIXED, "rect": rect, "text": txt, "font": font, "size": size,
         "color": color, "align": "ALIGN_" + align, "valign": "V_ALIGN_" + valign,
         "scale": "TEXT_SCALE_SHRINK_TO_FIT" if fit else "TEXT_SCALE_FIXED", "group": group}
    if bold: t["bold"] = True
    if italic: t["italic"] = True
    if caps: t["allCaps"] = True
    if field: t["field"] = "TEXT_FIELD_" + field
    return {"text": t}


def shape(rect, color, form=None, radius=0, outline=None, gradient=None, shadow=None, hug=None, group="a"):
    s = {"group": group}
    if form: s["form"] = "SHAPE_FORM_" + form
    if radius: s["radius"] = radius
    if outline: s["outline"] = {"width": outline[0], "color": outline[1]}
    if gradient: s["gradient"] = {"color": gradient[0], "angle": gradient[1]}
    if shadow: s["shadow"] = {"color": shadow[0], "offset": shadow[1], "blur": shadow[2]}
    if hug:
        h = {"padding": hug[0]}
        if len(hug) > 1 and hug[1]: h["side"] = "HUG_SIDE_" + hug[1]
        if len(hug) > 2: h["target"] = "TEXT_FIELD_" + hug[2]
        s["hug"] = h
    return {"shape": {"name": "", "rect": rect, "color": color, "style": s}}


def glass(pad, radius=21, group="a"):
    return shape([0, 0, 10, 10], [0.063, 0.075, 0.11, 0.64], radius=radius, outline=(1.5, white(0.16)),
                 shadow=([0, 0, 0, 0.28], [0, 23], 58), hug=(pad,), group=group)


def scrim():
    return shape([0, 540, 1920, 540], [0.016, 0.02, 0.031, 0], gradient=([0.016, 0.02, 0.031, 0.82], 90))


def dim(a=0.72, group="a"):
    return shape([0, 0, 1920, 1080], [0.024, 0.027, 0.043, a], group=group)


D = []


def design(id, cat, *els, thumb=None):
    D.append({"id": id, "category": cat, "elements": list(els), **({"thumb": thumb} if thumb else {})})


# Speaker name: lower thirds at the left, bottom edge about 955.
design("speaker-glass", "speaker",
       glass([46, 30, 54, 32]),
       shape([0, 0, 6, 10], GOLD, radius=3, hug=([46, 5, 54, 7], "LEFT")),
       text([152, 790, 1500, 28], "{speaker_label}", 20, GOLD, bold=True, caps=True),
       text([152, 822, 1500, 62], "{name}", 50, WHITE, bold=True, field="SPEAKER"),
       text([152, 890, 1500, 40], "{role}", 28, white(0.78)))
design("speaker-porcelain", "speaker",
       shape([0, 0, 10, 10], [0.969, 0.961, 0.941, 1], radius=6, shadow=([0, 0, 0, 0.35], [0, 23], 58),
             hug=([62, 40, 62, 42],)),
       shape([168, 770, 58, 4], GOLD_DARK),
       text([168, 797, 1500, 28], "{role}", 21, [0.353, 0.373, 0.42, 1], bold=True, caps=True),
       text([168, 830, 1500, 64], "{name}", 52, INK, bold=True, field="SPEAKER"),
       text([168, 900, 1500, 40], "{service}", 28, [0.333, 0.357, 0.4, 1]))
design("speaker-elegant", "speaker",
       shape([0, 0, 10, 10], [0.031, 0.035, 0.051, 0.84], radius=8, outline=(1.3, white(0.1)), hug=([21, 21, 50, 21],)),
       shape([127, 818, 88, 88], GOLD, form="ELLIPSE", gradient=(white(0.53), 50)),
       text([127, 818, 88, 88], "{initials}", 33, INK, font=SERIF, align="CENTER", valign="MIDDLE", field="INITIALS"),
       text([242, 806, 1400, 26], "{preacher_label}", 18, GOLD, bold=True, caps=True),
       text([242, 834, 1400, 62], "{name}", 50, WHITE, font=SERIF, italic=True, field="SPEAKER"),
       text([242, 898, 1400, 28], "{role}", 19, white(0.66), caps=True))
design("speaker-underline", "speaker",
       scrim(),
       text([106, 835, 1500, 66], "{name}", 56, WHITE, bold=True, field="SPEAKER"),
       shape([0, 0, 10, 4], GOLD, gradient=([0.886, 0.753, 0.486, 0.15], 0), hug=([0, 0, 0, 22], "BOTTOM", "SPEAKER")),
       text([106, 925, 1500, 40], "{role}", 28, white(0.82)))
frame = white(0.75)
design("speaker-frame", "speaker",
       scrim(),
       text([160, 838, 1600, 56], "{name}", 46, WHITE, bold=True, caps=True, align="CENTER", field="SPEAKER"),
       text([160, 912, 1600, 30], "{role}", 22, GOLD, bold=True, caps=True, align="CENTER"),
       *[shape([0, 0, w, h], frame, hug=([80, -28, 80, 28], side)) for side, w, h in
         [("LEFT", 2.5, 10), ("RIGHT", 2.5, 10), ("BOTTOM", 10, 2.5), ("TOP_LEFT", 48, 2.5), ("TOP_RIGHT", 48, 2.5)]])

# Sermon title: the topic and speaker of the live card.
design("title-editorial", "title",
       dim(),
       shape([958.5, 300, 3, 44], WHITE), shape([947.5, 312, 25, 3], WHITE),
       text([360, 370, 1200, 30], "{sermon_label}", 22, GOLD, bold=True, caps=True, align="CENTER"),
       *[shape([0, 0, 69, 2], [0.886, 0.753, 0.486, 0.7], hug=([92, -14, 92, 0], side, "TYPED"))
         for side in ("TOP_LEFT", "TOP_RIGHT")],
       text([345, 420, 1230, 240], "{title}", 100, WHITE, font=SERIF, align="CENTER", valign="MIDDLE", field="TOPIC", fit=True),
       text([360, 690, 1200, 44], "{name}", 33, white(0.75), font=SERIF, italic=True, align="CENTER", field="SPEAKER"))
design("title-cinema", "title",
       dim(0.6),
       shape([0, 0, 1920, 211], [0, 0, 0, 1]), shape([0, 869, 1920, 211], [0, 0, 0, 1]),
       text([360, 380, 1200, 28], "{series}", 20, GOLD, bold=True, caps=True, align="CENTER"),
       text([200, 425, 1520, 230], "{title}", 75, WHITE, font=SERIF, caps=True, align="CENTER", valign="MIDDLE",
            field="TOPIC", fit=True),
       text([360, 680, 1200, 28], "{name}", 20, white(0.66), bold=True, caps=True, align="CENTER", field="SPEAKER"))
design("title-lower", "title",
       glass([50, 31, 50, 31]),
       shape([0, 0, 10, 10], GOLD, radius=8, hug=([17, 10, 17, 10], None, "TYPED")),
       text([156, 786, 1100, 28], "{today}", 20, INK, bold=True, caps=True),
       text([156, 830, 1100, 64], "{title}", 52, WHITE, bold=True, field="TOPIC", fit=True),
       text([156, 906, 1100, 36], "{name}", 26, white(0.78), field="SPEAKER"))

# Bible verse: the verse and reference of the Bible slide on air.
VERSE, REF = "Scripture verse", "Scripture reference"
design("verse-label", "verse",
       scrim(),
       shape([106, 800, 69, 4], GOLD),
       text([106, 825, 1600, 92], "{ref}", 84, WHITE, bold=True, slot=REF),
       text([106, 930, 1600, 40], "{reader}", 29, white(0.78)))
design("verse-center", "verse",
       dim(),
       text([326, 140, 1268, 600], "{verse}", 56, WHITE, align="CENTER", valign="BOTTOM", slot=VERSE, fit=True),
       shape([931, 782, 58, 4], GOLD),
       text([360, 812, 1200, 34], "{ref}", 23, white(0.78), bold=True, caps=True, align="CENTER", slot=REF))
design("verse-card", "verse",
       shape([326, 0, 1268, 10], [0.063, 0.075, 0.11, 0.64], radius=27, outline=(1.5, white(0.16)),
             shadow=([0, 0, 0, 0.28], [0, 23], 58), hug=([0, 50, 0, 54], "HEIGHT")),
       shape([388, 330, 50, 4], GOLD),
       text([388, 352, 1144, 28], "{reading}", 20, GOLD, bold=True, caps=True),
       text([388, 352, 1144, 28], "{ref}", 22, GOLD, bold=True, caps=True, align="RIGHT", slot=REF),
       text([388, 404, 1144, 420], "{verse}", 41, WHITE, slot=VERSE, fit=True))
design("quote", "verse",
       dim(),
       text([810, 330, 300, 190], "\u201c", 154, GOLD, font=SERIF, align="CENTER", valign="BOTTOM"),
       text([384, 400, 1152, 340], "{quote}", 65, WHITE, font=SERIF, align="CENTER", valign="MIDDLE", slot="", fit=True),
       shape([931, 772, 58, 3.5], white(0.5)),
       text([360, 802, 1200, 30], "{name}", 23, WHITE, bold=True, caps=True, align="CENTER", field="SPEAKER", group="b"),
       text([360, 840, 1200, 30], "{role}", 23, white(0.66), align="CENTER", group="b"))

# Songs: the title of the live card and who leads it.
design("song-tag", "song",
       glass([48, 27, 54, 27]),
       shape([0, 0, 10, 10], GOLD, radius=8, hug=([21, 13, 21, 13], None, "TYPED")),
       text([154, 859, 110, 40], "{song_label}", 30, INK, bold=True, caps=True, fit=True),
       text([320, 828, 1400, 62], "{hymn}", 50, WHITE, bold=True, field="TITLE"),
       text([320, 892, 1400, 36], "{leader}", 27, white(0.75), field="SPEAKER"))

# Livestream: the segment and the time at the top left, a LIVE badge at the top right, and a news ticker.
design("segment-tag", "broadcast",
       shape([77, 77, 5, 58], GOLD, radius=3),
       text([100, 74, 900, 34], "{segment}", 25, WHITE, bold=True, caps=True, field="SEGMENT"),
       text([100, 108, 300, 30], "{clock}", 21, white(0.63), field="CLOCK"))
design("live-badge", "broadcast",
       glass([65, 17, 35, 17], radius=31),
       shape([0, 0, 19, 10], [1, 0.302, 0.302, 1], form="ELLIPSE", hug=([36, -4.5, 0, -4.5], "LEFT")),
       text([1300, 86, 508, 28], "{live}", 22, WHITE, bold=True, caps=True, align="RIGHT"))
design("ticker", "broadcast",
       shape([0, 976, 1920, 104], [0.031, 0.039, 0.063, 0.86]),
       shape([0, 976, 1920, 1.5], white(0.13)),
       shape([0, 976, 290, 104], GOLD),
       text([0, 976, 290, 104], "{news_label}", 22, INK, bold=True, caps=True, align="CENTER", valign="MIDDLE", fit=True),
       text([332, 976, 1350, 104], "{news}", 30, WHITE, valign="MIDDLE", field="LINES", fit=True),
       shape([1712, 976, 1.5, 104], white(0.13)),
       text([1714, 976, 206, 104], "{clock}", 27, white(0.69), bold=True, align="CENTER", valign="MIDDLE", field="CLOCK"),
       thumb=[0, 540, 960, 540])  # the left half: the bar across the full width would be too thin to read

# Announcements and offering: a card at the side, so the camera picture stays in view.
y = 342
PAPER, MUTED = [0.969, 0.961, 0.941, 1], [0.239, 0.259, 0.298, 1]
design("announcement", "notice",
       shape([1114, y, 710, 396], PAPER, radius=23, shadow=([0, 0, 0, 0.4], [0, 31], 77)),
       text([1164, y + 46, 610, 24], "{ann_label}", 19, GOLD_DARK, bold=True, caps=True),
       text([1164, y + 82, 610, 72], "{ann}", 58, INK, bold=True, fit=True),
       shape([1166, y + 187, 14, 14], GOLD_DARK, form="DIAMOND"),
       text([1196, y + 176, 578, 36], "{ann_date}", 28, MUTED, fit=True),
       shape([1166, y + 238, 14, 14], GOLD_DARK, form="DIAMOND"),
       text([1196, y + 227, 578, 36], "{ann_place}", 28, MUTED, fit=True),
       shape([1114, y + 296, 710, 100], GOLD_DARK, radius=23),
       shape([1114, y + 296, 710, 40], GOLD_DARK),
       text([1164, y + 296, 610, 100], "{ann_cta}", 26, WHITE, bold=True, valign="MIDDLE", fit=True))
x = 167
design("offering-qris", "notice",
       shape([749 + x, 354, 908, 372], [0.063, 0.075, 0.11, 0.64], radius=27, outline=(1.5, white(0.16)),
             shadow=([0, 0, 0, 0.28], [0, 23], 58)),
       shape([791 + x, 396, 288, 288], WHITE, radius=19),
       {"image": {"name": "", "rect": [812 + x, 417, 246, 246], "path": "", "opacity": 1, "group": "a"}},
       shape([1129 + x, 424, 50, 4], GOLD),
       text([1129 + x, 446, 470, 70], "{offering}", 58, WHITE, bold=True, fit=True),
       text([1129 + x, 530, 470, 84], "{scan}", 28, white(0.78), fit=True),
       text([1129 + x, 632, 470, 30], "{account}", 23, GOLD, bold=True, caps=True, fit=True))

# Before the service: full screens for the projector and the stream.
design("countdown", "before",
       dim(0.86, group="b"),
       shape([958.5, 290, 3, 40], WHITE, group="b"), shape([948, 301, 24, 3], WHITE, group="b"),
       text([360, 362, 1200, 32], "{starts_in}", 24, white(0.85), bold=True, caps=True, align="CENTER"),
       *[shape([0, 0, 69, 2], [0.886, 0.753, 0.486, 0.7], hug=([92, -15, 92, 0], side, "TYPED"))
         for side in ("TOP_LEFT", "TOP_RIGHT")],
       text([260, 410, 1400, 280], "{countdown}", 250, WHITE, font=SERIF, align="CENTER", valign="MIDDLE",
            field="COUNTDOWN", fit=True),
       text([360, 720, 1200, 46], "{service}", 35, white(0.75), font=SERIF, italic=True, align="CENTER",
            field="SERVICE", group="b"))
design("welcome", "before",
       shape([0, 0, 1920, 1080], [0.11, 0.075, 0.047, 0.8], gradient=([0.02, 0.024, 0.035, 0.9], 90)),
       text([360, 388, 1200, 28], "{welcome}", 21, white(0.63), bold=True, caps=True, align="CENTER"),
       text([160, 430, 1600, 130], "{service}", 104, WHITE, font=SERIF, align="CENTER", valign="MIDDLE",
            field="SERVICE", fit=True),
       shape([931, 590, 58, 3.5], GOLD),
       text([360, 622, 1200, 46], "{welcome_line}", 33, white(0.78), align="CENTER"))

SAMPLES = {
    "id": {"speaker_label": "Pembicara", "name": "Pdt. Daniel Santoso", "role": "Gembala Sidang",
           "service": "Ibadah Raya 2", "preacher_label": "Pengkhotbah", "initials": "DS",
           "sermon_label": "Khotbah", "title": "Kasih yang Tidak Berkesudahan", "series": "Seri Natal 2026",
           "today": "Khotbah hari ini", "ref": "Yohanes 3:16", "reader": "Dibacakan oleh Ibu Ruth Sinaga",
           "reading": "Bacaan Alkitab",
           "verse": "Allah mencintai dunia sedemikian rupa sampai Ia memberikan Anak-Nya yang tunggal, agar setiap "
                    "orang yang percaya kepada-Nya tidak binasa, tetapi menerima hidup yang kekal.",
           "quote": "Kasih tidak pernah gagal, karena kasih datang dari Allah sendiri.",
           "song_label": "Pujian", "hymn": "Bapa Engkau Sungguh Baik", "leader": "Paduan Suara Gloria",
           "segment": "Doa Syafaat", "clock": "10.20", "live": "Langsung", "news_label": "Warta jemaat",
           "news": "Ibadah Malam Natal, Kamis 24 Desember pukul 18.00\nRetret Keluarga 16 sampai 18 Januari di Bogor\n"
                   "Persekutuan doa setiap Rabu pukul 19.00",
           "ann_label": "Pengumuman", "ann": "Retret Keluarga 2027", "ann_date": "16 sampai 18 Januari 2027",
           "ann_place": "Wisma Kinasih, Bogor", "ann_cta": "Daftar di meja informasi sampai 4 Januari",
           "offering": "Persembahan", "scan": "Pindai QRIS dengan aplikasi bank atau dompet digital Anda.",
           "account": "a.n. Gereja Kita", "starts_in": "Ibadah dimulai dalam", "countdown": "04:59",
           "welcome": "Selamat datang", "welcome_line": "Ibadah segera dimulai. Silakan mengambil tempat duduk."},
    "en": {"speaker_label": "Speaker", "name": "Ps. Daniel Santoso", "role": "Senior Pastor",
           "service": "Sunday Service 2", "preacher_label": "Preacher", "initials": "DS",
           "sermon_label": "Sermon", "title": "A Love That Never Ends", "series": "Christmas Series 2026",
           "today": "Today's sermon", "ref": "John 3:16", "reader": "Read by Ruth Sinaga",
           "reading": "Bible reading",
           "verse": "For God so loved the world that he gave his one and only Son, that whoever believes in him "
                    "shall not perish but have eternal life.",
           "quote": "Love never fails, because love comes from God himself.",
           "song_label": "Hymn", "hymn": "Great Is Thy Faithfulness", "leader": "Gloria Choir",
           "segment": "Prayers of the people", "clock": "10:20 AM", "live": "Live", "news_label": "Church news",
           "news": "Christmas Eve service, Thursday 24 December at 6 PM\nFamily retreat 16 to 18 January in Bogor\n"
                   "Prayer meeting every Wednesday at 7 PM",
           "ann_label": "Announcement", "ann": "Family Retreat 2027", "ann_date": "16 to 18 January 2027",
           "ann_place": "Wisma Kinasih, Bogor", "ann_cta": "Sign up at the information desk by 4 January",
           "offering": "Offering", "scan": "Scan the QR code with your bank or e-wallet app.",
           "account": "Gereja Kita", "starts_in": "The service starts in", "countdown": "04:59",
           "welcome": "Welcome", "welcome_line": "The service begins soon. Please take your seat."},
}

out = {"size": [1920, 1080], "samples": SAMPLES, "designs": D}
with open(sys.argv[1], "w") as f:
    json.dump(out, f, ensure_ascii=False, indent=1)
    f.write("\n")
print(len(D), "designs")
