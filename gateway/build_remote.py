"""Build the same Remote Web assets for the gateway and for artifact checks."""
from pathlib import Path


def build():
    # The booth also serves phone.html directly on the LAN. On the public
    # origin CSP requires an external script, including the speaker portal.
    root = Path(__file__).parent
    before, payload = (root / "phone.html").read_bytes().split(b"<script>")
    controller, after = payload.split(b"</script>")
    script = b"\n".join([controller, (root / "speaker.js").read_bytes(), (root / "events.js").read_bytes()])
    return before + b'<script src="/remote/controller.js"></script>' + after, script


def qr_reader():
    return Path(__file__).with_name("qr.js").read_bytes()


def home(page):
    return page.replace(b"<main>", b"<main data-events hidden>", 1)


def speaker(page):
    return page.replace(b"<main>", b"<main data-speaker hidden>", 1)


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    out = parser.parse_args().destination / "remote"
    out.mkdir(parents=True, exist_ok=True)
    page, script = build()
    (out / "index.html").write_bytes(home(page))
    (out / "speaker.html").write_bytes(speaker(page))
    (out / "phone.html").write_bytes(page)
    (out / "controller.js").write_bytes(script)
    (out / "qr.js").write_bytes(qr_reader())
