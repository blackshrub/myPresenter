# Using the myPresenter API from a script

The operator app, browsers and other programs all talk to the myPresenter core over one WebSocket. The messages are in [`api/proto/mypresenter/api/v1/api.proto`](../api/proto/mypresenter/api/v1/api.proto).

You can send binary protobuf frames, or the JSON form of the same messages in text frames. Your first frame, `hello`, picks the format for the connection. In JSON:

- Field names are `lowerCamelCase`
- Enum values use their string names
- 64-bit integers are strings
- Absent fields mean default values

## 1. Start the demo

```sh
tools/demo/run
```

This starts a core on `ws://127.0.0.1:4790` with a sample service, and the operator app on `http://127.0.0.1:17950`. An installed myPresenter listens on `ws://127.0.0.1:4710`: **Settings** shows its **API address**. Clients on the same computer do not need a token.

[`tools/demo/fill.py`](../tools/demo/fill.py), which makes the sample service, shows how to send commands over the same API.

## 2. Print the words on the screens

Save this script as `listen.py`:

```python
#!/usr/bin/env python3
"""Print the words of the slide on air, each time it changes."""
import asyncio
import json
import sys

import aiohttp


def playing_order(presentation: dict, live: dict) -> list[dict]:
    """The slides as the operator plays them. Telemetry says in which order and which part."""
    groups = {g["id"]: g.get("slides", []) for g in presentation.get("groups", [])}
    arrangements = {a["id"]: a.get("groups", []) for a in presentation.get("arrangements", [])}
    order = (
        live.get("groupOrder")
        or arrangements.get(live.get("arrangement"))
        or arrangements.get(presentation.get("selectedArrangement"))
        or list(groups)
    )
    slides = [slide for group in order for slide in groups.get(group, [])]
    part = live.get("slideRange", {})
    if "slideOrder" in part:
        rank = {slide_id: n for n, slide_id in enumerate(part["slideOrder"])}
        slides.sort(key=lambda slide: rank.get(slide["id"], len(rank)))
    ids = [slide["id"] for slide in slides]
    first = ids.index(part["firstSlideId"]) if "firstSlideId" in part else 0
    end = len(ids) - ids[::-1].index(part["lastSlideId"]) if "lastSlideId" in part else len(ids)
    return slides[first:end]


def words(slide: dict) -> str:
    """The text of every text box on a slide."""
    boxes = (e["text"].get("text", "").strip() for e in slide.get("elements", []) if "text" in e)
    return "\n".join(box for box in boxes if box)


async def main() -> None:
    url = sys.argv[1] if len(sys.argv) > 1 else "ws://127.0.0.1:4790"
    live: dict = {}  # the newest telemetry
    song = None  # the presentation on air
    asked = None  # its id and revision
    shown = None  # what was printed last
    request = 0

    async with aiohttp.ClientSession() as http, http.ws_connect(url, max_msg_size=0) as ws:
        await ws.send_json(
            {"hello": {"protocolMajor": 1, "protocolMinor": 84, "client": "listen-example", "telemetry": True}}
        )
        async for frame in ws:
            if frame.type != aiohttp.WSMsgType.TEXT:
                continue
            message = json.loads(frame.data)
            response = message.get("response", {})
            if "telemetry" in message:
                live = message["telemetry"]
            elif response.get("id") == str(request) and "presentation" in response:
                song = response["presentation"]["presentation"]  # beside it stands its revision
            else:
                continue

            if "slide" not in live:  # nothing on air, or a picture or video without a slide
                shown = None
                continue
            wanted = (live["presentationId"], live.get("onAirRevision"))
            if wanted != asked:  # another song, or this one was edited
                asked, song = wanted, None
                request += 1
                await ws.send_json({"request": {"id": str(request), "getPresentation": {"id": wanted[0]}}})
            if song is None:
                continue  # its answer is on the way
            slides = playing_order(song, live)
            now = (wanted, live["slide"])
            if now != shown and live["slide"] < len(slides):
                shown = now
                print(f"--- {song['name']}, slide {live['slide'] + 1} of {len(slides)}")
                print(words(slides[live["slide"]]) or "(no text)", flush=True)


if __name__ == "__main__":
    asyncio.run(main())
```

It needs `aiohttp`, which the demo has already installed for itself. In a second terminal:

```sh
target/demo/venv/bin/python listen.py
```

With a Python of your own, run `pip install aiohttp` first. Open the operator app and press **Space** a few times: the terminal prints the words of each slide.

## How it works

- **Telemetry** is the live state: which presentation and slide are on air, and in which order they play. The core sends the newest state when something changed, also right after you connect, so a script that starts in the middle of a service knows the slide at once.
- **The slide number** counts in the playing order. A rundown card can have its own order or play a part of a song, so `groups` from top to bottom is not enough. `playing_order` does what the core does.
- **Edits:** `onAirRevision` changes when an edited song goes on air. The script then asks for the song again.
- **Events:** a script that needs only the moments can leave `telemetry` out of `hello` and read `event.live`, for example `slideChanged` or `cleared`. While you wait for a response, other messages keep arriving on the same connection, so read them all in one loop, as above.
- **Another computer:** in **Settings**, set **Who can connect** to **Allow local network**, and copy the token there. The core then sends an `authChallenge`, and the client answers with `authenticate`. The comment at `AuthChallenge` in `api.proto` says how to calculate the response from the token.
- **Versions:** the core accepts a client with the same `protocolMajor`. New features only add fields and messages, so ignore what you do not know.
