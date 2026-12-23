#!/usr/bin/env python3
"""Make myPresenter's own fonts (ui/assets/fonts/curated) from pinned Google Fonts files.

Run once when the list changes:  python3 -I tools/fonts/curated.py <empty download dir>
Needs fontTools. The booth draws glyph outlines at the font's default axis values and Flutter's
bold does not move a weight axis, so each variable font becomes static Regular, Bold, Italic and
Bold Italic files. Every download is checked against the sha256 below (google/fonts at one commit).
Only Latin is kept (Indonesian, English, Vietnamese, punctuation) and hinting is dropped, which halves
the files: the booth draws other scripts in its fallback font and never hints.
"""
import hashlib, json, pathlib, sys, urllib.parse, urllib.request

from fontTools.ttLib import TTFont
from fontTools import subset
from fontTools.varLib import instancer

GF = 'https://raw.githubusercontent.com/google/fonts/97b86ff6f36da243cc5de16185f9e82eebec2970/ofl/'
OUT = pathlib.Path(__file__).resolve().parents[2] / 'ui/assets/fonts/curated'

# family, group, folder in google/fonts, roman file, italic file ('' when none), sha256 of each.
# A static family names its four files instead: (regular, bold, italic, bold italic).
FAMILIES = [
    ('Montserrat', 'lyrics', 'montserrat', 'Montserrat[wght].ttf', 'Montserrat-Italic[wght].ttf'),
    ('Poppins', 'lyrics', 'poppins', ('Poppins-Regular.ttf', 'Poppins-Bold.ttf', 'Poppins-Italic.ttf', 'Poppins-BoldItalic.ttf'), None),
    ('Inter', 'lyrics', 'inter', 'Inter[opsz,wght].ttf', 'Inter-Italic[opsz,wght].ttf'),
    ('Open Sans', 'lyrics', 'opensans', 'OpenSans[wdth,wght].ttf', 'OpenSans-Italic[wdth,wght].ttf'),
    ('Lato', 'lyrics', 'lato', ('Lato-Regular.ttf', 'Lato-Bold.ttf', 'Lato-Italic.ttf', 'Lato-BoldItalic.ttf'), None),
    ('Nunito Sans', 'lyrics', 'nunitosans', 'NunitoSans[YTLC,opsz,wdth,wght].ttf', 'NunitoSans-Italic[YTLC,opsz,wdth,wght].ttf'),
    ('Figtree', 'lyrics', 'figtree', 'Figtree[wght].ttf', 'Figtree-Italic[wght].ttf'),
    ('Oswald', 'titles', 'oswald', 'Oswald[wght].ttf', ''),
    ('Bebas Neue', 'titles', 'bebasneue', ('BebasNeue-Regular.ttf',), None),
    ('Anton', 'titles', 'anton', ('Anton-Regular.ttf',), None),
    ('Lora', 'verses', 'lora', 'Lora[wght].ttf', 'Lora-Italic[wght].ttf'),
    ('Merriweather', 'verses', 'merriweather', 'Merriweather[opsz,wdth,wght].ttf', 'Merriweather-Italic[opsz,wdth,wght].ttf'),
    ('Playfair Display', 'verses', 'playfairdisplay', 'PlayfairDisplay[wght].ttf', 'PlayfairDisplay-Italic[wght].ttf'),
]
# Static files that came with the ready-made elements (their designs name these families).
KEPT = [('Plus Jakarta Sans', 'lyrics', 'PlusJakartaSans'), ('Newsreader 72pt', 'verses', 'Newsreader72pt')]
STYLES = ['Regular', 'Bold', 'Italic', 'BoldItalic']
LATIN = ('U+0000-024F,U+0259,U+02B0-02FF,U+0300-036F,U+1E00-1EFF,U+2000-206F,U+20A0-20CF,U+2100-218F,'
         'U+2190-21FF,U+2200-22FF,U+2C60-2C7F,U+A720-A7FF,U+FB00-FB06,U+FEFF,U+FFFD')


def save(font, path):
    options = subset.Options(layout_features=['*'], name_IDs=['*'], notdef_outline=True, hinting=False)
    s = subset.Subsetter(options)
    s.populate(unicodes=subset.parse_unicodes(LATIN))
    s.subset(font)
    font.save(path)

PINS = {f['url']: f['sha256'] for f in json.loads((OUT.parents[3] / 'assets/fonts/pptx.json').read_text())}
if (OUT / 'fonts.json').exists():
    PINS.update(json.loads((OUT / 'fonts.json').read_text())['pins'])


USED = set()


def fetch(folder, name, cache):
    url = GF + folder + '/' + urllib.parse.quote(name, safe='')
    path = cache / (folder + '-' + name)
    if not path.exists():
        with urllib.request.urlopen(url, timeout=60) as r:
            path.write_bytes(r.read())
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    pin = PINS.get(url)
    if pin and pin != digest:
        sys.exit(f'{url}: sha256 {digest}, expected {pin}')
    PINS[url] = digest
    USED.add(url)
    return path


def name(font, family, style):
    bold, italic = 'Bold' in style, 'Italic' in style
    sub = {'Regular': 'Regular', 'Bold': 'Bold', 'Italic': 'Italic', 'BoldItalic': 'Bold Italic'}[style]
    table = font['name']
    for i in (1, 2, 3, 4, 6, 16, 17, 21, 22, 25):
        table.removeNames(nameID=i)
    ps = family.replace(' ', '') + '-' + style
    for i, v in ((1, family), (2, sub), (3, ps + ' myPresenter'), (4, f'{family} {sub}'), (6, ps)):
        table.setName(v, i, 3, 1, 0x409)
    os2 = font['OS/2']
    os2.usWeightClass = 700 if bold else 400
    os2.fsSelection = (os2.fsSelection & ~0b1100001) | (1 if italic else 0) | (0b100000 if bold else 0) | (0 if bold or italic else 0b1000000)
    font['head'].macStyle = (1 if bold else 0) | (2 if italic else 0)
    if 'STAT' in font:
        del font['STAT']


def main():
    cache = pathlib.Path(sys.argv[1]).resolve()
    OUT.mkdir(parents=True, exist_ok=True)
    manifest = []
    for family, group, folder, roman, italic in FAMILIES:
        stem = family.replace(' ', '')
        files = []
        if isinstance(roman, tuple):
            for style, src in zip(STYLES, roman):
                font = TTFont(fetch(folder, src, cache))
                name(font, family, style)
                save(font, OUT / f'{stem}-{style}.ttf')
                files.append(f'{stem}-{style}.ttf')
        else:
            for src, styles in ((roman, ['Regular', 'Bold']), (italic, ['Italic', 'BoldItalic'])):
                if not src:
                    continue
                path = fetch(folder, src, cache)
                for style in styles:
                    font = TTFont(path)
                    axes = {a.axisTag: a.defaultValue for a in font['fvar'].axes}
                    axes['wght'] = 700 if 'Bold' in style else 400
                    static = instancer.instantiateVariableFont(font, axes)
                    name(static, family, style)
                    save(static, OUT / f'{stem}-{style}.ttf')
                    files.append(f'{stem}-{style}.ttf')
        (OUT / f'OFL-{stem}.txt').write_bytes(fetch(folder, 'OFL.txt', cache).read_bytes())
        manifest.append({'family': family, 'group': group, 'files': files})
    for family, group, stem in KEPT:
        files = sorted(p.name for p in OUT.glob(stem + '-*.ttf'))
        if not files or not (OUT / f'OFL-{stem}.txt').exists():
            sys.exit(f'{family}: put its static files and OFL-{stem}.txt in {OUT} first')
        manifest.append({'family': family, 'group': group, 'files': files})
    order = ['lyrics', 'titles', 'verses']
    manifest.sort(key=lambda f: order.index(f['group']))
    sums = {p.name: hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(OUT.glob('*.ttf'))}
    (OUT / 'fonts.json').write_text(json.dumps({'families': manifest, 'sha256': sums, 'pins': {u: PINS[u] for u in sorted(USED)}}, indent=1) + '\n')


if __name__ == '__main__':
    main()
