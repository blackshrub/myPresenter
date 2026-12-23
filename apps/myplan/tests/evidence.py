"""Observable results of the shared PIC journey, on the loopback fixture only."""
import json

from aiohttp import web


def observe(app, example):
    booth = "/plan/api/booths/" + example["accessId"]
    plans = booth + "/plans"
    card = f'{booth}/documents/{example["document"]}/items/{example["item"]}'
    steps = set()
    latest = {}

    @web.middleware
    async def record(request, handler):
        response = await handler(request)
        if not 200 <= response.status < 300:
            return response
        route = request.path
        if request.method == "POST":
            if route == "/plan/api/otp/send" and (await request.json()).get("channel") == "sms":
                steps.add("sms")
            if route == "/plan/api/otp/verify":
                steps.add("login")
            if route == card + "/uploads":
                steps.add("startUpload")
            if route.startswith(card + "/uploads/") and route.endswith("/complete"):
                steps.add("completeUpload")
            if route == booth + "/drive":
                steps.add("drive")
            if route == card + "/attachments/drive":
                steps.add("attachDrive")
            # A view is also a POST. Only count an acknowledged document change.
            if route == booth + "/materials" and json.loads(response.body).keys() & {"document", "queued"}:
                steps.add("useAttachment")
        if request.method == "PATCH" and route.startswith(card + "/uploads/"):
            steps.add("sendChunk")
        if request.method == "GET" and route == plans:
            # Only fields needed by the gate. No credentials, URLs, drafts or user data.
            data = json.loads(response.body)
            doc = next((d for d in data["rundowns"] if d["id"] == example["document"]), {})
            item = next((i for s in doc.get("segments", []) for i in s.get("items", [])
                         if i["id"] == example["item"]), {})
            receipts = [
                {"name": f["name"], "digest": f["digest"], "bytes": f["bytes"],
                 "arrived": bool(f.get("arrived")), "selected": f.get("usedBy") == example["item"]}
                for f in data["attachments"]
                if f["document"] == example["document"] and f["item"] == example["item"]
            ]
            latest.update(
                confirmed=data["confirmed"], categories=data.get("planCategories", False),
                protocol=data.get("planProtocol"), features=sorted(data["features"]),
                edited=item.get("planningTitle", item.get("placeholder")) == example["newTitle"],
                receipts=sorted(receipts, key=lambda f: f["name"]),
            )
        return response

    async def evidence(_request):
        return web.json_response(dict(latest, operations=sorted(steps)),
                                 headers={"Cache-Control": "no-store"})

    app.middlewares.append(record)
    app.router.add_get("/fixture/evidence", evidence)
