#!/usr/bin/env python3
"""Fills an empty library of a running core with a sample service, over the same API that the operator app uses.
usage: python3 tools/demo/fill.py [en|id] [ws://127.0.0.1:4790]
The English hymns are in the public domain. The Indonesian songs were written for this demo."""
import asyncio, datetime, json, pathlib, sys, uuid
import aiohttp

EN = {
    'name': 'Sunday Service', 'segments': ['Before the service', 'Opening', 'Praise & Worship', 'Scripture', 'Sermon', 'Closing'],
    'songs': [('Joy to the World', 'natal-malam-bintang-jatuh', """[Verse 1]
Joy to the world, the Lord is come
Let earth receive her King
Let every heart prepare Him room
And heaven and nature sing

[Verse 2]
Joy to the earth, the Savior reigns
Let men their songs employ
While fields and floods, rocks, hills and plains
Repeat the sounding joy

[Verse 3]
No more let sins and sorrows grow
Nor thorns infest the ground
He comes to make His blessings flow
Far as the curse is found

[Verse 4]
He rules the world with truth and grace
And makes the nations prove
The glories of His righteousness
And wonders of His love
"""), ('Holy, Holy, Holy', 'trinitas-tiga-lingkar', """[Verse 1]
Holy, holy, holy, Lord God Almighty
Early in the morning our song shall rise to Thee
Holy, holy, holy, merciful and mighty
God in three Persons, blessed Trinity

[Verse 2]
Holy, holy, holy, all the saints adore Thee
Casting down their golden crowns around the glassy sea
Cherubim and seraphim falling down before Thee
Which wert and art and evermore shalt be
"""), ('Amazing Grace', 'minggu-biasa-bukit-pagi', """[Verse 1]
Amazing grace, how sweet the sound
That saved a wretch like me
I once was lost, but now am found
Was blind, but now I see

[Verse 2]
Through many dangers, toils and snares
I have already come
'Tis grace hath brought me safe thus far
And grace will lead me home
""")],
    'reading': 'Luke 2:8-14', 'countdown': 'The service starts in', 'welcome': 'Welcome', 'sermon': 'Good news for everyone', 'notices': 'This week',
    'closing': ('O Come, All Ye Faithful', 'natal-jendela-natal', """[Verse 1]
O come, all ye faithful, joyful and triumphant
O come ye, O come ye to Bethlehem
Come and behold Him, born the King of angels

[Chorus]
O come, let us adore Him
O come, let us adore Him
O come, let us adore Him, Christ the Lord
"""),
}
ID = {
    'name': 'Ibadah Minggu', 'segments': ['Sebelum ibadah', 'Pembukaan', 'Pujian dan Penyembahan', 'Pembacaan Alkitab', 'Khotbah', 'Penutup'],
    'songs': [('Fajar Baru', 'paskah-langit-pagi', """[Verse 1]
Malam telah lewat, fajar pun datang
Rahmat-Mu menyapa setiap rumah
Kami berdiri di dalam terang
Membawa syukur dan lagu yang ramah

[Chorus]
Fajar baru, kasih-Mu tetap
Fajar baru, janji-Mu genap
Seluruh hidupku memuji-Mu
Tuhan, Engkau setia selalu

[Verse 2]
Jalan yang jauh tak kutempuh sendiri
Tangan-Mu menuntun setiap langkah
Hari yang berat Kau ubah berseri
Dalam hadirat-Mu hatiku tabah
"""), ('Tuntun Langkahku', 'minggu-biasa-air-tenang', """[Verse 1]
Tuntun langkahku di jalan-Mu, Tuhan
Terangi hatiku dengan firman-Mu
Saat ku ragu, jadilah pegangan
Saat ku lelah, Kau tempat berteduh

[Chorus]
Ke mana pun Engkau memimpin
Di sana aku mau berjalan
Dalam tenang dan dalam angin
Engkaulah Gembala dan Kawan
"""), ('Satu Suara', 'kristus-raja-titik-mahkota', """[Verse 1]
Dari utara sampai selatan
Umat-Mu datang dengan pujian
Banyak bahasa, satu harapan
Satu suara bagi Sang Raja

[Chorus]
Mulia, mulia, mulia nama-Mu
Di bumi ini dan di surga
""")],
    'reading': 'Luke 2:8-14', 'countdown': 'Ibadah dimulai dalam', 'welcome': 'Selamat datang', 'sermon': 'Kabar baik untuk semua orang', 'notices': 'Warta minggu ini',
    'closing': ('Pulang dengan Damai', 'minggu-biasa-pohon-kehidupan', """[Verse 1]
Kami pulang membawa damai
Kasih-Mu tinggal di hati kami
Setiap tangan yang Kau rangkai
Menjadi berkat bagi bumi ini
"""),
}


class Core:
    def __init__(self, ws): self.ws, self.n, self.empty = ws, 0, False

    async def ask(self, **body):
        self.n += 1
        await self.ws.send_str(json.dumps({'request': {'id': str(self.n), **body}}))
        async for m in self.ws:
            if m.type != aiohttp.WSMsgType.TEXT: continue
            msg = json.loads(m.data)
            if 'snapshot' in msg:
                self.empty = not any(msg['snapshot'].get(k) for k in ('presentations', 'playlists', 'audioPlaylists', 'rundowns'))
            r = msg.get('response')
            if r and str(r.get('id')) == str(self.n):
                if 'error' in r: raise RuntimeError(f'{next(iter(body))}: {r["error"]}')
                return r
        raise RuntimeError('the core closed the connection')

    async def song(self, title, background, text):
        p = (await self.ask(proposeSong={'text': text, 'name': title, 'linesPerSlide': 2, 'library': 'Song'}))['songProposal']['presentation']
        p['id'] = p.get('id') or str(uuid.uuid4())
        await self.ask(editPresentation={'id': p['id'], 'ops': [{'replace': p}]})
        return card(presentation={'name': title, 'presentationId': p['id'], 'backgroundPath': 'latar:' + background}, libraryCategory='Song')


    async def deck(self, language, title):
        path = pathlib.Path(__file__).resolve().parent / language / f'{title}.pptx'
        r = await self.ask(importDeck={'path': str(path), 'library': 'PPT'})
        return card(presentation={'name': title, 'presentationId': r['deckImported']['presentationId']}, libraryCategory='PPT')


def card(**kind): return {'id': str(uuid.uuid4()), **kind}


async def main():
    t = ID if 'id' in sys.argv[1:] else EN
    url = next((a for a in sys.argv[1:] if a.startswith('ws')), 'ws://127.0.0.1:4790')
    async with aiohttp.ClientSession() as http, http.ws_connect(url, max_msg_size=0) as ws:
        await ws.send_str(json.dumps({'hello': {'protocolMajor': 1, 'protocolMinor': 84, 'client': 'demo'}}))
        core = Core(ws)
        settings = (await core.ask(getSetup={}))['setup']['settings']
        if not core.empty or not settings.get('firstRun'):
            raise SystemExit('The demo needs a new, empty library. No settings or files changed.')
        settings['firstRun'] = False
        settings.setdefault('operator', {})['language'] = 'id' if t is ID else 'en'
        if sys.platform == 'linux': settings.setdefault('audio', {})['output'] = 'null'  # the core plays sound on Windows and macOS
        settings['screens'] = [
            {'id': 'default-screen', 'name': 'Screen', 'output': 'ndi:Screen', 'width': 1920, 'height': 1080},
            {'id': 'demo-broadcast', 'name': 'Broadcast', 'output': 'ndi:Broadcast', 'width': 1920, 'height': 1080, 'alpha': True},
            {'id': 'demo-stage', 'name': 'Stage', 'stage': True, 'output': 'ndi:Stage', 'width': 1920, 'height': 1080}]
        await core.ask(setSettings={'settings': settings})
        opening, *rest = [await core.song(*s) for s in t['songs']]
        closing = await core.song(*t['closing'])
        verse = (await core.ask(makeScripture={'bible': 'KJV', 'reference': t['reading'], 'verseNumbers': True, 'fitOutputs': True}))['presentation']
        verse = verse.get('presentation', verse)
        reading = card(presentation={'name': verse['name'], 'presentationId': verse['id'], 'backgroundPath': 'latar:natal-malam-di-betlehem'}, libraryCategory='Ayat')
        lang = 'id' if t is ID else 'en'
        notices, sermon = await core.deck(lang, t['notices']), await core.deck(lang, t['sermon'])
        cards = [[notices], [opening], rest, [reading], [sermon], [closing]]
        segments = [{'id': str(uuid.uuid4()), 'name': n, 'items': c} for n, c in zip(t['segments'], cards)]
        # Both announcement decks leave the upper right clear on every slide.
        place = {'x': 6900, 'y': 350, 'width': 2600, 'height': 1650}
        segments[0]['media'] = {
            'countdown': {'seconds': 600, 'label': t['countdown'], 'finishText': t['welcome'], 'colorRgb': 0xFFFFFF,
                'frame': place, 'positions': [{'screenId': i, 'frame': place} for i in ('default-screen', 'demo-broadcast')]},
            'backgroundPath': 'latar:natal-malam-kudus'}
        day = datetime.date.today(); day += datetime.timedelta((6 - day.weekday()) % 7)
        done = (await core.ask(editRundown={'replace': {'name': t['name'], 'date': day.isoformat(),
            'startMinute': 600, 'targetEndMinute': 690, 'segments': segments}}))['done']
        await core.ask(live={'selectRundown': done['id']})
        print(f'{t["name"]}, {day}: {len(t["songs"]) + 1} songs and a reading')

asyncio.run(main())
