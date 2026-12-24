# Using the myPresenter API from a script

Every client (the operator app, browsers, and external tools) talks to the myPresenter core over **one WebSocket** carrying messages defined in [`api/proto/mypresenter/api/v1/api.proto`](../api/proto/mypresenter/api/v1/api.proto).

You can send either **binary protobuf frames** or **canonical proto3 JSON text frames** — the type of your first `hello` frame picks the format for the connection:

- Field names are `lowerCamelCase`
- Enum values use their string names
- 64-bit integers are strings
- Absent fields mean default values

## 1. Start the demo core

```sh
tools/demo/run
```

By default the core listens on `ws://127.0.0.1:4790` (clients on the same PC do not need a token). See [`tools/demo/fill.py`](../tools/demo/fill.py) for an example that populates the library over the same API.

## 2. Listen for slide changes and print the current words

Install `aiohttp` (`pip install aiohttp`), then save and run the script below:

```python
#!/usr/bin/env python3
"""Print the text of each live slide as it changes on the myPresenter core."""
import asyncio
import json
import sys
import aiohttp


def ordered_slides(presentation: dict) -> list[dict]:
    """Flatten groups into slides in default presentation order."""
    return [
        slide
        for group in presentation.get("groups", [])
        for slide in group.get("slides", [])
    ]


def slide_words(slide: dict) -> str:
    """Join text from all TextBox elements on a slide."""
    parts = [
        el["text"]["text"].strip()
        for el in slide.get("elements", [])
        if "text" in el and el["text"].get("text", "").strip()
    ]
    return "\n".join(parts)


async def fetch_presentation(ws, req_id: int, presentation_id: str) -> dict | None:
    await ws.send_str(
        json.dumps(
            {
                "request": {
                    "id": str(req_id),
                    "getPresentation": {"id": presentation_id},
                }
            }
        )
    )
    async for msg in ws:
        if msg.type != aiohttp.WSMsgType.TEXT:
            continue
        data = json.loads(msg.data)
        resp = data.get("response")
        if resp and str(resp.get("id")) == str(req_id):
            if "error" in resp:
                return None
            return resp.get("presentation")
    return None


async def main() -> None:
    url = sys.argv[1] if len(sys.argv) > 1 else "ws://127.0.0.1:4790"
    cache: dict[str, dict] = {}
    req_id = 0

    async with aiohttp.ClientSession() as http, http.ws_connect(url, max_msg_size=0) as ws:
        await ws.send_str(
            json.dumps(
                {
                    "hello": {
                        "protocolMajor": 1,
                        "protocolMinor": 84,
                        "client": "slide-listener-example",
                        "telemetry": False,
                    }
                }
            )
        )

        async for msg in ws:
            if msg.type != aiohttp.WSMsgType.TEXT:
                continue
            payload = json.loads(msg.data)
            live = payload.get("event", {}).get("live", {})
            slide_changed = live.get("slideChanged")
            if not slide_changed:
                continue

            pres_id = slide_changed["presentationId"]
            index = int(slide_changed.get("index", 0))

            pres = cache.get(pres_id)
            if pres is None:
                req_id += 1
                pres = await fetch_presentation(ws, req_id, pres_id)
                if pres is not None:
                    cache[pres_id] = pres

            if pres is None:
                print(f"[unknown presentation {pres_id} slide {index}]")
                continue

            slides = ordered_slides(pres)
            if 0 <= index < len(slides):
                print(f"--- {pres.get('name', pres_id)} (#{index + 1}) ---")
                print(slide_words(slides[index]) or "(no text on slide)")


if __name__ == "__main__":
    asyncio.run(main())
```

## Notes

- **Arrangements:** `slideChanged.index` uses the playing order (the item's arrangement if set, otherwise the presentation's selected arrangement). The simplified `ordered_slides` helper above walks groups in default order; for custom arrangements, resolve group IDs through `presentation["arrangements"]`.
- **Cache invalidation:** listen for `event.presentationChanged` and drop the matching entry from `cache` so edits made during a service are picked up immediately.
- **Remote clients:** when connecting from another computer on the network, the core sends an `authChallenge` message after `hello`. Answer with `authenticate` using `base64(sha256(base64(sha256(token + salt)) + challenge))` (see the `AuthChallenge` comment in `api.proto`).
- **Versioning:** clients match `protocolMajor`; additive changes bump `protocolMinor`. Unknown fields and enum values should be ignored.
