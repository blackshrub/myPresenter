"""Browser demo and QA use the same booth connection."""
import runpy
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from aiohttp.test_utils import TestClient, TestServer


class DemoBoothTest(unittest.IsolatedAsyncioTestCase):
    async def test_old_control_closing_keeps_the_reconnected_booth_online(self):
        script = Path(__file__).resolve().parents[1] / 'tools/qa/gateway.py'
        with tempfile.TemporaryDirectory() as data, patch.object(sys, 'argv', [str(script), data, data]):
            demo = runpy.run_path(str(script))
            async with TestClient(TestServer(demo['app'])) as client:
                first = await client.ws_connect('/agent/control/demo')
                await first.receive_json(timeout=3)
                current = await client.ws_connect('/agent/control/demo')
                await current.receive_json(timeout=3)
                await first.close()
                self.assertEqual((await client.get('/ready')).status, 200)

                browser = await client.ws_connect('/access/core')
                request = await current.receive_json(timeout=3)
                self.assertEqual(request['event'], 'open')
                engine = await client.ws_connect('/agent/core', headers={'x-booth-session': request['session']})
                await browser.send_bytes(b'next')
                self.assertEqual(await engine.receive_bytes(timeout=3), b'next')
                await engine.send_bytes(b'slide')
                self.assertEqual(await browser.receive_bytes(timeout=3), b'slide')
                await browser.close()
                await engine.close()
                await current.close()
                self.assertEqual((await client.get('/ready')).status, 503)
