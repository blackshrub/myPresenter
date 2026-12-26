"""The languages a song can have (contracts/myplan/languages.json)."""
from aiohttp import web

LANGUAGES = {
    "id": "Indonesian", "en": "English", "zh": "Chinese", "af": "Afrikaans", "bbc": "Batak Toba",
    "ceb": "Cebuano", "cs": "Czech", "da": "Danish", "de": "German", "es": "Spanish", "fi": "Finnish",
    "fil": "Filipino", "fr": "French", "hi": "Hindi", "hu": "Hungarian", "it": "Italian", "ja": "Japanese",
    "jv": "Javanese", "ko": "Korean", "la": "Latin", "ms": "Malay", "nia": "Nias", "nl": "Dutch",
    "no": "Norwegian", "pl": "Polish", "pt": "Portuguese", "ro": "Romanian", "ru": "Russian",
    "su": "Sundanese", "sv": "Swedish", "sw": "Swahili", "ta": "Tamil", "th": "Thai", "uk": "Ukrainian",
    "vi": "Vietnamese", "yo": "Yoruba", "zu": "Zulu",
}


def song_language(code):
    return isinstance(code, str) and code in LANGUAGES


def supported(snapshot, *codes):
    """A booth before protocol 91 knows three languages."""
    return snapshot.get("planProtocol", 0) >= 91 or all(code in ("", "en", "id", "zh") for code in codes)


def check_booth(snapshot, *codes):
    if not supported(snapshot, *codes):
        raise web.HTTPConflict(text="Update myPresenter at the booth to send the song language.")


def lyric_codes(groups):
    pairs = [slide["lyricLanguages"] for group in groups for slide in group["slides"] if slide.get("lyricLanguages")]
    return {code for pair in pairs for code in (pair["source"], *(t["language"] for t in pair["translations"]))}
