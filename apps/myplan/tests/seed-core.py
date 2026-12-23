"""Prepare the shared scenario only on a fresh, disposable loopback booth."""
import argparse
import asyncio

from aiohttp import ClientSession, ClientError, DummyCookieJar

from server import BOOTH, EXAMPLE


async def seed(port, device_forward):
    headers = {"X-MyPlan-Client": "native"}
    if device_forward:
        headers["Host"] = "127.0.0.1:18745"
    async with ClientSession(f"http://127.0.0.1:{port}", cookie_jar=DummyCookieJar(),
                             headers=headers) as client:
        async def request(method, route, body=None):
            async with client.request(method, "/plan/api/"+route, json=body, allow_redirects=False) as response:
                response.raise_for_status()
                if response.status != 204:
                    return await response.json()

        await request("POST", "otp/send", {"phone": EXAMPLE["phone"]})
        login = await request("POST", "otp/verify", {"phone": EXAMPLE["phone"], "otp": EXAMPLE["otp"]})
        client.headers["Authorization"] = "Bearer "+login["token"]
        me = await request("GET", "me")
        client.headers["X-MyPlan-Account"] = me["account"]
        for _ in range(8):
            try:
                await request("POST", "booths", {"accessId": BOOTH, "passcode": EXAMPLE["passcode"]})
                break
            except ClientError:
                await asyncio.sleep(1)
        path = "booths/"+BOOTH+"/plans"
        initial = await request("GET", path)
        assert initial["confirmed"] and not initial["rundowns"], "Use a fresh disposable core"
        doc = EXAMPLE["rundown"] | {"revision": "0"}
        await request("POST", path, {"kind": "editRundown", "epoch": initial["epoch"],
                                    "edit": {"id": doc["id"], "baseRevision": "0", "replace": doc}})
        assert (await request("GET", path))["rundowns"][0]["id"] == doc["id"]
        await request("DELETE", "me")
        print("Disposable core ready")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=18745)
    parser.add_argument("--device-forward", action="store_true")
    args = parser.parse_args()
    asyncio.run(seed(args.port, args.device_forward))
