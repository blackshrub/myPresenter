"""Builds the test decks for the PPTX import research (docs/import/pptx.md).

church30.pptx           30 slides in the church's style: Gill Sans MT titles, Open Sans body, Arial
                        scripture, dark and picture backgrounds, bullets with builds, Indonesian text.
speaker-embedded.pptx   A visiting speaker's deck in fonts the church PC lacks (Oswald, Merriweather,
                        both OFL), with the fonts embedded the way LibreOffice 25.8+ writes them.
speaker-missing.pptx    The same deck without the fonts.
speaker-unknown.pptx    The same deck in two made-up fonts that no computer has, for the import test:
                        myPresenter itself brings Oswald and Merriweather.

Usage: python make_decks.py <fonts_dir> <out_dir>
The fonts dir holds Oswald-Regular/Bold.ttf and Merriweather-Regular/Bold.ttf (static instances).
"""

import io
import random
import re
import struct
import sys
import zipfile
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFilter
from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
from pptx.oxml.ns import qn
from pptx.util import Emu, Pt
from lxml import etree

W, H = 12192000, 6858000  # 16:9, 13.333 x 7.5 in
A = "http://schemas.openxmlformats.org/drawingml/2006/main"
P = "http://schemas.openxmlformats.org/presentationml/2006/main"

TITLES = [
    "Kasih yang Tidak Berkesudahan",
    "Hidup dalam Pengharapan",
    "Tiga Langkah Bertumbuh dalam Iman",
    "Firman-Nya Pelita bagi Kakiku",
    "Pertanyaan untuk Direnungkan",
]
BULLETS = [
    "Mengampuni seperti Kristus telah mengampuni kita",
    "Bersyukur dalam segala keadaan, bukan hanya ketika semuanya berjalan baik",
    "Melayani sesama dengan rendah hati dan sukacita",
    "Membaca dan merenungkan firman-Nya setiap hari",
    "Bersekutu dengan saudara seiman di kelompok kecil",
]
# our own wording, so that no published Bible translation is in these files
VERSES = [
    ("Sabda-Mu menerangi langkahku dan menunjukkan jalanku.", "Mazmur 119:105"),
    ("Apa pun yang terjadi, Allah memakai semuanya demi kebaikan setiap orang yang mencintai Dia.", "Roma 8:28"),
    ("Datanglah kepada-Ku, kamu yang lelah dan menanggung beban yang berat, dan Aku memberimu istirahat.", "Matius 11:28"),
    ("Aku tahu rencana-Ku bagimu, kata Tuhan: rencana yang baik, yang memberimu masa depan dan harapan.", "Yeremia 29:11"),
    ("Aku sanggup menghadapi semuanya karena Kristus menguatkan aku.", "Filipi 4:13"),
]
# also our own wording
LONG = (
    "Orang yang mengasihi mau menunggu dan mau menolong. Kasih tidak iri, tidak membanggakan diri, tidak angkuh. "
    "Kasih menjaga kata dan tindakan serta tidak mengejar untung untuk diri sendiri. Kasih tidak cepat marah dan "
    "tidak mencatat kesalahan orang lain. Kasih tidak senang melihat yang tidak adil, tetapi gembira saat yang benar menang. "
    "Kasih melindungi, tetap percaya, tetap berharap, dan bertahan dalam keadaan apa pun yang datang kepadanya."
)


def background(path, seed, warm):
    """A soft bokeh picture background, like the stock ones sermon decks use."""
    rnd = random.Random(seed)
    im = Image.new("RGB", (1920, 1080))
    d = ImageDraw.Draw(im)
    top, bottom = ((40, 22, 12), (120, 60, 20)) if warm else ((8, 18, 40), (20, 60, 90))
    for y in range(1080):
        t = y / 1079
        d.line([(0, y), (1919, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    glow = Image.new("RGB", (1920, 1080))
    g = ImageDraw.Draw(glow)
    for _ in range(40):
        x, y, r = rnd.randrange(1920), rnd.randrange(1080), rnd.randrange(20, 90)
        c = (255, 200, 120) if warm else (140, 200, 255)
        g.ellipse([x - r, y - r, x + r, y + r], fill=tuple(int(v * rnd.uniform(0.2, 0.6)) for v in c))
    im = Image.blend(im, Image.eval(Image.composite(glow, im, glow.convert("L")), lambda v: v), 0.5)
    im = im.filter(ImageFilter.GaussianBlur(6))
    im.save(path, quality=88)


def theme_fonts(theme_xml, major, minor):
    t = etree.fromstring(theme_xml)
    t.find(f".//{{{A}}}majorFont/{{{A}}}latin").set("typeface", major)
    t.find(f".//{{{A}}}minorFont/{{{A}}}latin").set("typeface", minor)
    return etree.tostring(t, xml_declaration=True, encoding="UTF-8", standalone=True)


def scale_layouts(prs):
    """python-pptx's template is 4:3; stretch master and layout placeholders to 16:9."""
    f = W / prs.slide_width
    parts = [prs.slide_master] + list(prs.slide_layouts)
    for part in parts:
        for off in part.element.iter(qn("a:off")):
            off.set("x", str(int(int(off.get("x")) * f)))
        for ext in part.element.iter(qn("a:ext")):
            if ext.get("cx") is not None:
                ext.set("cx", str(int(int(ext.get("cx")) * f)))
    prs.slide_width, prs.slide_height = W, H


def solid_bg(slide, hexcolor):
    bg = slide.background.fill
    bg.solid()
    bg.fore_color.rgb = RGBColor.from_string(hexcolor)


def gradient_bg(slide, c1, c2):
    cSld = slide.element.find(qn("p:cSld"))
    old = cSld.find(qn("p:bg"))
    if old is not None:
        cSld.remove(old)
    bg = etree.fromstring(
        f'<p:bg xmlns:p="{P}" xmlns:a="{A}"><p:bgPr><a:gradFill rotWithShape="1"><a:gsLst>'
        f'<a:gs pos="0"><a:srgbClr val="{c1}"/></a:gs><a:gs pos="100000"><a:srgbClr val="{c2}"/></a:gs>'
        f'</a:gsLst><a:lin ang="5400000" scaled="0"/></a:gradFill><a:effectLst/></p:bgPr></p:bg>'
    )
    cSld.insert(0, bg)


def color_runs(tf, hexcolor):
    for p in tf.paragraphs:
        for r in p.runs:
            r.font.color.rgb = RGBColor.from_string(hexcolor)


def shadow(run_or_shape_rpr):
    run_or_shape_rpr.append(
        etree.fromstring(
            f'<a:effectLst xmlns:a="{A}"><a:outerShdw blurRad="76200" dist="38100" dir="2700000" algn="tl" rotWithShape="0">'
            f'<a:srgbClr val="000000"><a:alpha val="60000"/></a:srgbClr></a:outerShdw></a:effectLst>'
        )
    )


def build_by_paragraph(slide, shape, n):
    """Each paragraph of `shape` appears on its own click (PowerPoint's Appear, By paragraph)."""
    spid = shape.shape_id
    ids = iter(range(3, 1000))
    clicks = []
    for i in range(n):
        a, b, c, d = next(ids), next(ids), next(ids), next(ids)
        clicks.append(
            f'<p:par><p:cTn id="{a}" fill="hold"><p:stCondLst><p:cond delay="indefinite"/></p:stCondLst><p:childTnLst>'
            f'<p:par><p:cTn id="{b}" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst>'
            f'<p:par><p:cTn id="{c}" presetID="1" presetClass="entr" presetSubtype="0" fill="hold" grpId="0" nodeType="clickEffect">'
            f'<p:stCondLst><p:cond delay="0"/></p:stCondLst><p:childTnLst><p:set><p:cBhvr>'
            f'<p:cTn id="{d}" dur="1" fill="hold"><p:stCondLst><p:cond delay="0"/></p:stCondLst></p:cTn>'
            f'<p:tgtEl><p:spTgt spid="{spid}"><p:txEl><p:pRg st="{i}" end="{i}"/></p:txEl></p:spTgt></p:tgtEl>'
            f'<p:attrNameLst><p:attrName>style.visibility</p:attrName></p:attrNameLst></p:cBhvr>'
            f'<p:to><p:strVal val="visible"/></p:to></p:set></p:childTnLst></p:cTn></p:par>'
            f"</p:childTnLst></p:cTn></p:par></p:childTnLst></p:cTn></p:par>"
        )
    timing = etree.fromstring(
        f'<p:timing xmlns:p="{P}"><p:tnLst><p:par><p:cTn id="1" dur="indefinite" restart="never" nodeType="tmRoot"><p:childTnLst>'
        f'<p:seq concurrent="1" nextAc="seek"><p:cTn id="2" dur="indefinite" nodeType="mainSeq"><p:childTnLst>{"".join(clicks)}'
        f'</p:childTnLst></p:cTn><p:prevCondLst><p:cond evt="onPrev" delay="0"><p:tgtEl><p:sldTgt/></p:tgtEl></p:cond></p:prevCondLst>'
        f'<p:nextCondLst><p:cond evt="onNext" delay="0"><p:tgtEl><p:sldTgt/></p:tgtEl></p:cond></p:nextCondLst></p:seq>'
        f'</p:childTnLst></p:cTn></p:par></p:tnLst><p:bldLst><p:bldP spid="{spid}" grpId="0" build="p"/></p:bldLst></p:timing>'
    )
    slide.element.append(timing)


def fade(slide):
    t = etree.fromstring(f'<p:transition xmlns:p="{P}" spd="med"><p:fade/></p:transition>')
    clr = slide.element.find(qn("p:clrMapOvr"))
    clr.addnext(t)


def notes(slide, text):
    slide.notes_slide.notes_text_frame.text = text


def textbox(slide, x, y, w, h, paras, align=PP_ALIGN.CENTER, anchor=MSO_ANCHOR.MIDDLE, autofit=None, wrap=True):
    """paras: list of paragraphs, each a list of (text, font or None, size pt, bold, italic, color)."""
    tb = slide.shapes.add_textbox(Emu(x), Emu(y), Emu(w), Emu(h))
    tf = tb.text_frame
    tf.word_wrap = wrap
    tf.vertical_anchor = anchor
    for i, runs in enumerate(paras):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        for text, font, size, bold, italic, color in runs:
            r = p.add_run()
            r.text = text
            if font:
                r.font.name = font
            r.font.size = Pt(size)
            r.font.bold = bold
            r.font.italic = italic
            r.font.color.rgb = RGBColor.from_string(color)
    body = tf._txBody.find(qn("a:bodyPr"))
    for child in list(body):
        body.remove(child)
    if autofit == "shape":
        body.append(etree.fromstring(f'<a:spAutoFit xmlns:a="{A}"/>'))
    elif autofit == "norm":
        body.append(etree.fromstring(f'<a:normAutofit xmlns:a="{A}"/>'))
    return tb


def line_spacing(tb, pct, before_pt=0):
    for p in tb.text_frame.paragraphs:
        p.line_spacing = pct
        p.space_before = Pt(before_pt)


def placeholder_text(ph, lines, size=None, color="FFFFFF"):
    tf = ph.text_frame
    tf.text = lines[0]
    for line in lines[1:]:
        tf.add_paragraph().text = line
    for p in tf.paragraphs:
        for r in p.runs:
            r.font.color.rgb = RGBColor.from_string(color)
            if size:
                r.font.size = Pt(size)


def church(out, assets):
    prs = Presentation()
    scale_layouts(prs)
    bg_warm, bg_cool = assets / "bg-warm.jpg", assets / "bg-cool.jpg"
    for k in range(30):
        kind, n = k % 6, k // 6
        if kind == 0:  # title slide: dark, centred title and subtitle
            s = prs.slides.add_slide(prs.slide_layouts[0])
            solid_bg(s, "101820")
            placeholder_text(s.shapes.title, [TITLES[n]], 54)
            placeholder_text(s.placeholders[1], ["Ibadah Minggu, GKBJ Taman Kencana"], 28, "C9B37E")
            shadow(s.shapes.title.text_frame.paragraphs[0].runs[0]._r.get_or_add_rPr())
            fade(s)
        elif kind == 1:  # bullets on a gradient, appearing one by one
            s = prs.slides.add_slide(prs.slide_layouts[1])
            gradient_bg(s, "0B1F33", "1E4A6B")
            placeholder_text(s.shapes.title, [TITLES[(n + 2) % 5]], 44)
            body = s.placeholders[1]
            placeholder_text(body, BULLETS[: 3 + n % 3], 28)
            build_by_paragraph(s, body, len(body.text_frame.paragraphs))
        elif kind == 2:  # scripture on a picture, Arial verse, Gill Sans reference
            s = prs.slides.add_slide(prs.slide_layouts[6])
            s.shapes.add_picture(str(bg_warm if n % 2 else bg_cool), 0, 0, W, H)
            ov = s.shapes.add_shape(MSO_SHAPE.RECTANGLE, 0, 0, W, H)
            ov.fill.solid()
            ov.fill.fore_color.rgb = RGBColor(0, 0, 0)
            ov._element.spPr.find(qn("a:solidFill")).find(qn("a:srgbClr")).append(etree.fromstring(f'<a:alpha xmlns:a="{A}" val="45000"/>'))
            ov.line.fill.background()
            verse, ref = VERSES[n]
            textbox(s, 900000, 1400000, W - 1800000, 2800000, [[(f"“{verse}”", "Arial", 40, False, False, "FFFFFF")]])
            textbox(s, 900000, 4400000, W - 1800000, 800000, [[(ref, "Gill Sans MT", 30, False, True, "E8C872")]])
        elif kind == 3:  # one paragraph with mixed runs and 150% line spacing
            s = prs.slides.add_slide(prs.slide_layouts[5])
            solid_bg(s, "1A1A1A")
            placeholder_text(s.shapes.title, ["Renungan"], 40, "E8C872")
            tb = textbox(
                s, 1200000, 1900000, W - 2400000, 3600000,
                [[
                    ("Iman bukan berarti ", "Open Sans", 34, False, False, "FFFFFF"),
                    ("tidak pernah ragu", "Open Sans", 34, True, False, "E8C872"),
                    (", tetapi tetap ", "Open Sans", 34, False, False, "FFFFFF"),
                    ("melangkah", "Open Sans", 34, False, True, "9AD0FF"),
                    (" ketika jalan di depan belum terlihat jelas — kasih-Mu menuntun kami.", "Open Sans", 34, False, False, "FFFFFF"),
                ]],
            )
            line_spacing(tb, 1.5)
        elif kind == 4:  # long passage that must shrink: PowerPoint's "shrink text on overflow"
            s = prs.slides.add_slide(prs.slide_layouts[1])
            solid_bg(s, "0E1A12")
            placeholder_text(s.shapes.title, ["1 Korintus 13:4–7"], 40)
            body = s.placeholders[1]
            placeholder_text(body, [LONG], 32)
            pPr = body.text_frame.paragraphs[0]._p.get_or_add_pPr()
            pPr.set("marL", "0")
            pPr.set("indent", "0")
            pPr.insert(0, etree.fromstring(f'<a:buNone xmlns:a="{A}"/>'))
            bodyPr = body.text_frame._txBody.find(qn("a:bodyPr"))
            bodyPr.append(etree.fromstring(f'<a:normAutofit xmlns:a="{A}"/>'))
        else:  # shapes with text, gradient fill and shadow
            s = prs.slides.add_slide(prs.slide_layouts[5])
            solid_bg(s, "101820")
            placeholder_text(s.shapes.title, [TITLES[(n + 4) % 5]], 40)
            for i, label in enumerate(["Doa", "Firman", "Persekutuan"]):
                sh = s.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Emu(900000 + i * 3700000), Emu(2400000), Emu(3200000), Emu(2200000))
                sh.fill.gradient()
                sh.fill.gradient_angle = 90
                sh.fill.gradient_stops[0].color.rgb = RGBColor(0x2E, 0x6F, 0x9E)
                sh.fill.gradient_stops[1].color.rgb = RGBColor(0x14, 0x33, 0x52)
                sh.line.fill.background()
                shadow(sh._element.spPr)
                tf = sh.text_frame
                tf.text = label
                r = tf.paragraphs[0].runs[0]
                r.font.name, r.font.size, r.font.bold = "Open Sans", Pt(30), True
                r.font.color.rgb = RGBColor(255, 255, 255)
            textbox(s, 900000, 5000000, W - 1800000, 900000, [[("Tiga kebiasaan yang menumbuhkan iman setiap hari", "Gill Sans MT", 26, False, False, "C9C9C9")]])
        notes(s, f"Catatan pembicara {k + 1}: sampaikan poin ini perlahan, beri jeda untuk jemaat.")
    prs.save(out)


def speaker(out):
    prs = Presentation()
    scale_layouts(prs)
    ink, paper, accent = "1D1D1F", "F4EFE6", "B23A2E"
    # 1 title
    s = prs.slides.add_slide(prs.slide_layouts[0])
    solid_bg(s, paper)
    placeholder_text(s.shapes.title, ["BERANI MELANGKAH"], 80, ink)
    placeholder_text(s.placeholders[1], ["Seminar Pemuda • Sesi 2: Iman yang Bertindak"], 28, accent)
    # 2 bullets with a second level, appearing one by one
    s = prs.slides.add_slide(prs.slide_layouts[1])
    solid_bg(s, paper)
    placeholder_text(s.shapes.title, ["EMPAT LANGKAH PRAKTIS"], 48, ink)
    body = s.placeholders[1]
    placeholder_text(body, ["Mulai dari hal kecil yang bisa dilakukan hari ini", "Cari teman seperjalanan", "Catat apa yang Tuhan kerjakan", "Jangan menunggu semuanya sempurna"], 30, ink)
    body.text_frame.paragraphs[1].level = 0
    sub = body.text_frame.add_paragraph()
    sub.text = "kelompok kecil, mentor, atau sahabat yang dapat dipercaya"
    sub.level = 1
    sub.runs[0].font.color.rgb = RGBColor.from_string("5A5A5A")
    build_by_paragraph(s, body, len(body.text_frame.paragraphs))
    # 3 long text the author shrank to fit
    s = prs.slides.add_slide(prs.slide_layouts[1])
    solid_bg(s, "20232A")
    placeholder_text(s.shapes.title, ["KASIH ITU SABAR"], 44, "FFFFFF")
    body = s.placeholders[1]
    placeholder_text(body, [LONG], 30, "EDEDED")
    pPr = body.text_frame.paragraphs[0]._p.get_or_add_pPr()
    pPr.set("marL", "0")
    pPr.set("indent", "0")
    pPr.insert(0, etree.fromstring(f'<a:buNone xmlns:a="{A}"/>'))
    body.text_frame._txBody.find(qn("a:bodyPr")).append(etree.fromstring(f'<a:normAutofit xmlns:a="{A}"/>'))
    # 4 quote in a box that grows with its text
    s = prs.slides.add_slide(prs.slide_layouts[6])
    solid_bg(s, accent)
    textbox(
        s, 1300000, 1700000, W - 2600000, 2200000,
        [[("“Iman tanpa perbuatan pada hakekatnya adalah mati.”", "Merriweather", 40, False, True, "FFFFFF")], [("Yakobus 2:17", "Oswald", 28, False, False, "FFE3C2")]],
        autofit="shape",
    )
    # 5 tight and loose line spacing side by side
    s = prs.slides.add_slide(prs.slide_layouts[6])
    solid_bg(s, paper)
    a = textbox(s, 700000, 900000, 5200000, 5000000, [[("RAPAT 80%: Tuhan tidak memanggil yang mampu, Ia memampukan yang dipanggil.", "Oswald", 40, True, False, ink)]], anchor=MSO_ANCHOR.TOP)
    line_spacing(a, 0.8)
    b = textbox(s, 6300000, 900000, 5200000, 5000000, [[("Longgar 150%: setiap langkah kecil dalam ketaatan adalah ibadah.", "Merriweather", 30, False, False, ink)], [("Paragraf kedua dengan jarak sebelum 18 pt.", "Merriweather", 24, False, False, accent)]], align=PP_ALIGN.LEFT, anchor=MSO_ANCHOR.TOP)
    line_spacing(b, 1.5, 18)
    # 6 one line that does not wrap
    s = prs.slides.add_slide(prs.slide_layouts[6])
    solid_bg(s, "111111")
    textbox(s, 600000, 2900000, W - 1200000, 1100000, [[("TIDAK ADA YANG MUSTAHIL BAGI ALLAH", "Oswald", 66, True, False, "FFFFFF")]], wrap=False)
    textbox(s, 600000, 4200000, W - 1200000, 700000, [[("Lukas 1:37", "Merriweather", 26, False, False, "BBBBBB")]])
    # 7 mixed fonts in one paragraph: embedded Oswald, installed Arial, synthesised italic
    s = prs.slides.add_slide(prs.slide_layouts[5])
    solid_bg(s, paper)
    placeholder_text(s.shapes.title, ["CAMPURAN HURUF"], 44, ink)
    textbox(
        s, 900000, 2000000, W - 1800000, 3200000,
        [[
            ("Judul dengan Oswald, ", "Oswald", 36, False, False, ink),
            ("teks biasa dengan Arial, ", "Arial", 32, False, False, "3A5A8C"),
            ("dan Merriweather tebal miring.", "Merriweather", 32, True, True, accent),
        ]],
        align=PP_ALIGN.LEFT,
    )
    # 8 closing: two lines that just fit
    s = prs.slides.add_slide(prs.slide_layouts[6])
    solid_bg(s, ink)
    textbox(s, 800000, 1800000, W - 1600000, 3000000, [[("TERIMA KASIH,", "Oswald", 96, True, False, "FFFFFF")], [("TUHAN MEMBERKATI", "Oswald", 96, True, False, "E8C872")]])
    for i, sl in enumerate(prs.slides):
        notes(sl, f"Catatan sesi {i + 1}: tanyakan pengalaman peserta sebelum lanjut.")
    prs.save(out)


def eot(ttf: bytes) -> bytes:
    """Uncompressed EOT 2.2 around a TrueType face, laid out as PowerPoint and LibreOffice write it."""
    f = TTFont(io.BytesIO(ttf))
    os2, name = f["OS/2"], f["name"]
    p = os2.panose
    panose = bytes([p.bFamilyType, p.bSerifStyle, p.bWeight, p.bProportion, p.bContrast, p.bStrokeVariation,
                    p.bArmStyle, p.bLetterForm, p.bMidline, p.bXHeight])

    def string(nid):  # padding, byte size, UTF-16LE with a terminating NUL
        b = (name.getDebugName(nid) or "").encode("utf-16-le") + b"\0\0"
        return struct.pack("<HH", 0, len(b)) + b

    header = (
        struct.pack("<III", len(ttf), 0x00020002, 0) + panose + bytes([0, os2.fsSelection & 1])
        + struct.pack("<IHH", os2.usWeightClass, os2.fsType, 0x504C)
        + struct.pack("<4I2I", os2.ulUnicodeRange1, os2.ulUnicodeRange2, os2.ulUnicodeRange3, os2.ulUnicodeRange4,
                      os2.ulCodePageRange1, os2.ulCodePageRange2)
        + struct.pack("<I4I", f["head"].checkSumAdjustment, 0, 0, 0, 0)
        + string(1) + string(2) + string(5) + string(4)
        # padding, empty root string, its checksum, EUDC code page 1252, padding, no signature, no EUDC font
        + struct.pack("<HHIIHHII", 0, 0, 0x50475342, 1252, 0, 0, 0, 0)
    )
    return struct.pack("<I", 4 + len(header) + len(ttf)) + header + ttf


def latin_subset(path):
    """Latin and common punctuation only, so the test deck stays small (PowerPoint can subset too)."""
    f = TTFont(path)
    opts = subset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=list(range(0x20, 0x7F)) + list(range(0xA0, 0x180)) + list(range(0x2010, 0x2060)))
    sub.subset(f)
    out = io.BytesIO()
    f.save(out)
    return out.getvalue()


def embed_fonts(src, dst, fonts):
    """fonts: {typeface: {"regular": ttf bytes, "bold": ttf bytes}}; writes ppt/fonts/*.fntdata like PowerPoint."""
    zin = zipfile.ZipFile(src)
    files = {n: zin.read(n) for n in zin.namelist()}
    rels = files["ppt/_rels/presentation.xml.rels"].decode()
    used = [int(x) for x in re.findall(r'Id="rId(\d+)"', rels)]
    nxt, n_font, entries = max(used) + 1, 1, []
    for face, styles in fonts.items():
        refs = []
        for style, data in styles.items():
            part = f"fonts/font{n_font}.fntdata"
            files[f"ppt/{part}"] = eot(data)
            rels = rels.replace(
                "</Relationships>",
                f'<Relationship Id="rId{nxt}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/font" Target="{part}"/></Relationships>',
            )
            refs.append(f'<p:{style} r:id="rId{nxt}"/>')
            nxt, n_font = nxt + 1, n_font + 1
        entries.append(f'<p:embeddedFont><p:font typeface="{face}" pitchFamily="2" charset="0"/>{"".join(refs)}</p:embeddedFont>')
    files["ppt/_rels/presentation.xml.rels"] = rels.encode()
    pres = files["ppt/presentation.xml"].decode()
    pres = pres.replace("<p:presentation ", '<p:presentation embedTrueTypeFonts="1" ', 1)
    pres = re.sub(r"(<p:notesSz [^>]*/>)", r"\1<p:embeddedFontLst>" + "".join(entries) + "</p:embeddedFontLst>", pres, count=1)
    files["ppt/presentation.xml"] = pres.encode()
    ct = files["[Content_Types].xml"].decode()
    ct = ct.replace("<Default ", '<Default Extension="fntdata" ContentType="application/x-fontdata"/><Default ', 1)
    files["[Content_Types].xml"] = ct.encode()
    with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as z:
        for n, b in files.items():
            z.writestr(n, b)


def set_theme(path, major, minor):
    zin = zipfile.ZipFile(path)
    files = {n: zin.read(n) for n in zin.namelist()}
    for n in files:
        if re.fullmatch(r"ppt/theme/theme\d+\.xml", n):
            files[n] = theme_fonts(files[n], major, minor)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for n, b in files.items():
            z.writestr(n, b)


def rename_fonts(src, dst, names):
    with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as z:
        for n in zin.namelist():
            data = zin.read(n)
            for old, new in names.items():
                data = data.replace(f'typeface="{old}"'.encode(), f'typeface="{new}"'.encode())
            z.writestr(n, data)


def main():
    fonts, out = Path(sys.argv[1]), Path(sys.argv[2])
    assets = out / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    background(assets / "bg-warm.jpg", 1, True)
    background(assets / "bg-cool.jpg", 2, False)
    church(out / "church30.pptx", assets)
    set_theme(out / "church30.pptx", "Gill Sans MT", "Open Sans")
    speaker(out / "speaker-missing.pptx")
    set_theme(out / "speaker-missing.pptx", "Oswald", "Merriweather")
    rename_fonts(out / "speaker-missing.pptx", out / "speaker-unknown.pptx", {"Oswald": "Speaker Sans", "Merriweather": "Speaker Serif"})
    faces = {
        "Oswald": {"regular": (fonts / "Oswald-Regular.ttf").read_bytes(), "bold": (fonts / "Oswald-Bold.ttf").read_bytes()},
        "Merriweather": {"regular": latin_subset(fonts / "Merriweather-Regular.ttf"), "bold": latin_subset(fonts / "Merriweather-Bold.ttf")},
    }
    embed_fonts(out / "speaker-missing.pptx", out / "speaker-embedded.pptx", faces)
    for p in sorted(out.glob("*.pptx")):
        print(p.name, p.stat().st_size)


if __name__ == "__main__":
    main()
