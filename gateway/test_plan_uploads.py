"""Resumable PIC file checks across interrupted requests and process restarts."""

import asyncio
import hashlib
import secrets
import shutil
from unittest.mock import AsyncMock, patch

from aiohttp import web

from plan_assets import MAX_BOOTH
from test_plan_devices import BASE, BOOTH as BOOTH_ID, PlanDeviceCase

URL = BASE+"/documents/service/items/talk/uploads"
# A valid single-page PDF with room for more than one HTTP chunk.
def pdf(title=b"test", padding=0):
    result = b"%PDF-1.5\n%" + b" " * padding + b"\n"
    stream = b"BT /F1 20 Tf 12 20 Td (" + title + b") Tj ET"
    offsets = []
    for n, body in enumerate((
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Count 1 /Kids [3 0 R] >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 256 128] /Contents 4 0 R "
        b"/Resources << /Font << /F1 5 0 R >> >> >>",
        b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    ), 1):
        offsets.append(len(result))
        result += b"%d 0 obj\n" % n + body + b"\nendobj\n"
    start = len(result)
    result += b"xref\n0 6\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % v for v in offsets)
    return result + b"trailer\n<< /Root 1 0 R /Size 6 >>\nstartxref\n%d\n%%%%EOF\n" % start


def digest(chunk):
    return hashlib.sha256(chunk).hexdigest()


def describe(data, **fields):
    return {"name": "message.pdf", "bytes": len(data), "sha256": digest(data),
            "upload": secrets.token_hex(16)} | fields


class Resumable(PlanDeviceCase):
    async def begin(self, data, **fields):
        info = describe(data, **fields)
        reply = await self.client.post(URL, json=info, headers=self.headers)
        self.assertEqual(reply.status, 201, await reply.text())
        return URL+"/"+info["upload"], info

    async def chunk(self, path, data, start=0, *, expected=None, status=200):
        h = self.headers | {"Upload-Offset": str(start), "X-Chunk-SHA256": expected or digest(data)}
        reply = await self.client.patch(path, data=data, headers=h)
        self.assertEqual(reply.status, status, await reply.text())
        if status == 200:
            self.assertEqual((await reply.json())["offset"], start+len(data))

    async def finish(self, path, status=200):
        reply = await self.client.post(path+"/complete", headers=self.headers)
        self.assertEqual(reply.status, status, await reply.text())
        if status == 200:
            return (await reply.json())["attachment"]

    async def test_disconnect_restart_cellular_and_lost_completion_response(self):
        data = pdf(padding=1050000)
        path, info = await self.begin(data)
        boundary = 1024*1024
        await self.chunk(path, data[:boundary])
        await self.chunk(path, data[:boundary], status=409)
        await self.finish(path, 409)
        # Terminate the socket in the middle of the next chunk.
        host = self.client.make_url("/")
        _, writer = await asyncio.open_connection(host.host, host.port)
        h = self.headers | {"Host": host.authority, "Upload-Offset": str(boundary),
                            "X-Chunk-SHA256": digest(data[boundary:]), "Content-Length": str(len(data)-boundary)}
        writer.write((f"PATCH {path} HTTP/1.1\r\n" + "".join(f"{k}: {v}\r\n" for k, v in h.items())
                      + "\r\n").encode() + data[boundary:boundary+12])
        await writer.drain()
        writer.close()
        await writer.wait_closed()
        # Simulate a crash between flushing bytes and committing an offset.
        part, = self.plan.assets.uploads.root.iterdir()
        with part.open("ab") as file:
            file.write(b"uncommitted")
        await self.stop()
        await self.start()
        state = await (await self.client.post(URL, json=info, headers=self.headers)).json()
        self.assertEqual(state["offset"], boundary)
        self.assertEqual(self.plan.assets.available_bytes(BOOTH_ID), MAX_BOOTH - len(data))
        with patch.object(self.gateway, "client", return_value=("phone", "192.0.2.7", "cellular")):
            await self.chunk(path, data[boundary:], boundary)
        first = await self.finish(path)
        await self.stop()
        await self.start()
        self.assertEqual(await self.finish(path), first)
        second, _ = await self.begin(data)
        await self.chunk(second, data[:boundary])
        await self.chunk(second, data[boundary:], boundary)
        self.assertEqual(await self.finish(second), first)
        self.assertEqual(self.db.execute("SELECT count(*) FROM plan_assets").fetchone()[0], 1)
        self.assertEqual((self.plan.assets.root / first["version"]).read_bytes(), data)
        self.assertFalse(list(self.plan.assets.uploads.root.iterdir()))
        self.assertEqual(self.plan.assets.available_bytes(BOOTH_ID), MAX_BOOTH - len(data))

    async def test_bad_chunks_and_integrity_cancel_cleanup_and_quota(self):
        data = pdf()
        path, info = await self.begin(data, sha256="a"*64)
        self.assertEqual((await self.client.post(URL, json=info | {"name": "other.pdf"}, headers=self.headers)).status, 409)
        await self.chunk(path, data, expected="0"*64, status=422)
        await self.chunk(path, data)
        await self.finish(path, 422)
        self.assertFalse(self.plan.assets.shelf(BOOTH_ID))
        self.assertEqual((await self.client.delete(path, headers=self.headers)).status, 204)
        self.assertEqual((await self.client.get(path, headers=self.headers)).status, 404)
        path, _ = await self.begin(data)
        await self.chunk(path, data[:60])
        with patch("plan_assets.MAX_BOOTH", 2*len(data)-1):
            reply = await self.client.post(URL, headers=self.headers, json=describe(data))
            self.assertEqual(reply.status, 413)
        self.db.execute("UPDATE plan_transfers SET touched=1")
        self.plan.assets.uploads.cleanup()
        self.assertFalse(list(self.plan.assets.uploads.root.iterdir()))
        self.assertEqual(self.plan.assets.available_bytes(BOOTH_ID), MAX_BOOTH)
        for change in ({"upload": ".."}, {"sha256": "f"}, {"name": "../a.pdf"}, {"bytes": -1}, {"asset": "a"*32}):
            response = await self.client.post(URL, json=describe(data, **change), headers=self.headers)
            self.assertEqual(response.status, 400)

    async def test_live_lock_scanner_and_expired_session_at_commit(self):
        data = pdf()
        path, _ = await self.begin(data)
        await self.chunk(path, data)
        self.member = "two"
        other = await self.login()
        self.assertEqual((await self.client.get(path, headers=other)).status, 404)
        self.plan.speakers.set_live(BOOTH_ID, "service")
        await self.finish(path, 423)
        self.plan.speakers.set_live(BOOTH_ID, "")
        with patch.object(self.plan.assets, "scan", AsyncMock(side_effect=web.HTTPUnprocessableEntity())):
            await self.finish(path, 422)

        async def revoke(_):
            self.db.execute("DELETE FROM plan_access WHERE member='one'")
            self.db.commit()

        with patch.object(self.plan.assets, "scan", revoke):
            await self.finish(path, 401)
        self.assertFalse(self.plan.assets.shelf(BOOTH_ID))

    async def test_previous_complete_version_remains_until_replacement_is_valid(self):
        data = pdf()
        path, _ = await self.begin(data)
        await self.chunk(path, data)
        first = await self.finish(path)
        fields = {"asset": first["id"], "version": first["version"]}
        bad = b"%PDF-1.5\nmissing document"
        broken, _ = await self.begin(bad, **fields)
        await self.chunk(broken, bad)
        renderer = bool(shutil.which("pdfinfo") and shutil.which("pdftoppm"))
        await self.finish(broken, 422 if renderer else 503)
        self.assertEqual(self.plan.assets.shelf(BOOTH_ID)[0]["version"], first["version"])
        self.assertEqual((self.plan.assets.root/first["version"]).read_bytes(), data)
        if renderer:
            new = pdf(b"Next")
            next_path, _ = await self.begin(new, **fields)
            await self.chunk(next_path, new)
            replaced = await self.finish(next_path)
            self.assertEqual(first["id"], replaced["id"])
            self.assertNotEqual(first["version"], replaced["version"])
            self.assertEqual(self.plan.rehearsal.report(replaced["version"])["pages"], 1)
            self.assertEqual(await self.finish(next_path), replaced)
            await self.finish(broken, 409)

    async def test_resumed_checks_keep_page_history_and_reuse_renamed_material(self):
        checks = self.plan.rehearsal

        def render(path, kind, checksum, work, output, *args):
            self.assertTrue(checks.renderer.locked())
            (output/"1.jpg").write_bytes(b"preview")
            return {"pages": 1, "proofs": [checksum], "keys": [checksum]}

        async def replace(previous, data, name):
            fields = {"asset": previous["id"], "version": previous["version"]} if previous else {}
            path, _ = await self.begin(data, name=name, **fields)
            await self.chunk(path, data)
            saved = await self.finish(path)
            self.assertEqual(await self.finish(path), saved)
            self.assertNotIn(saved["version"], checks.waiting)
            return saved

        with patch("rehearsal.inspect", side_effect=render) as inspect, \
                patch.object(self.plan.speakers, "settle", wraps=self.plan.speakers.settle) as settle:
            first = await replace(None, pdf(), "First.pdf")
            renamed = await replace(first, pdf(), "Talk.pdf")
            report = checks.report(renamed["version"])
            self.assertTrue(report["reused"])
            self.assertEqual(report["changes"]["kept"], 1)
            self.assertNotIn("engine", report)
            self.assertTrue(checks.report(renamed["version"], internal=True)["engine"])
            self.assertEqual(checks.picture(renamed["version"], 1).read_bytes(), b"preview")
            updated = await replace(renamed, pdf(b"changed"), "Talk.pdf")
            self.assertEqual(checks.report(updated["version"])["changes"]["changed"], 1)
            self.assertEqual(inspect.call_count, 2)
            self.assertEqual(settle.call_count, 3)
