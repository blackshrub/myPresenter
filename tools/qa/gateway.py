"""Local stand-in for access.mypresenter.app, for tools/demo/run and tools/qa/run: serves the Web build, accepts any browser
and plays the gateway's side of the booth tunnel, so the browser takes the real Web path (previews,
control) to a real core. It has no file uploads, accounts or myPlan.
usage: python3 gateway.py <data dir> <web build dir> [port]   (env CORE, BIBLES, CORE_API, CORE_AUDIO, CORE_ARGS, HOST, SOCKET)"""
import asyncio, json, mimetypes, os, secrets, sys, signal
from pathlib import Path
from aiohttp import web, WSMsgType

mimetypes.add_type('application/wasm', '.wasm'); mimetypes.add_type('text/javascript', '.mjs')
data, webdir = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
port = int(sys.argv[3]) if len(sys.argv) > 3 else 17950
app = web.Application(client_max_size=64 * 2**20)
control = {'ws': None}
waiting: dict[str, asyncio.Future] = {}
log = lambda *a: print(*a, flush=True)

@web.middleware
async def isolate(request, handler):
    resp = await handler(request)
    resp.headers['Cross-Origin-Opener-Policy'] = 'same-origin'
    resp.headers['Cross-Origin-Embedder-Policy'] = 'require-corp'
    resp.headers['Cache-Control'] = 'no-store'
    return resp
app.middlewares.append(isolate)

async def resume(r): return web.json_response({'authenticated': True, 'transferred': True})
async def ok204(r): return web.Response(status=204)
async def handover(r): return web.json_response({})

async def agent_control(r):
    ws = web.WebSocketResponse(heartbeat=20, max_msg_size=64 * 2**20); await ws.prepare(r)
    control['ws'] = ws; log('booth control connected')
    try:
        await ws.send_str(json.dumps({'event': 'state', 'entries': []}))
        async for m in ws:
            if m.type == WSMsgType.TEXT and '"phone"' not in m.data[:40]: log('booth:', m.data[:160])
    finally:
        # The booth can reconnect before its previous socket finishes closing.
        if control['ws'] is ws:
            control['ws'] = None
            log('booth control closed')
    return ws

async def agent_core(r):
    ws = web.WebSocketResponse(max_msg_size=64 * 2**20); await ws.prepare(r)
    fut = waiting.get(r.headers.get('x-booth-session', ''))
    if fut and not fut.done(): fut.set_result(ws)
    else: await ws.close(); return ws
    while not ws.closed: await asyncio.sleep(0.5)
    return ws

async def browser_core(r):
    ws = web.WebSocketResponse(heartbeat=15, max_msg_size=64 * 2**20); await ws.prepare(r)
    booth = control['ws']
    if booth is None or booth.closed: log('no booth'); await ws.close(code=1013); return ws
    session = secrets.token_urlsafe(24); fut = asyncio.get_running_loop().create_future(); waiting[session] = fut
    try:
        await booth.send_str(json.dumps({'event': 'open', 'session': session, 'operate': True, 'control_epoch': 0}))
        target = await asyncio.wait_for(fut, 8)
    except (TimeoutError, ConnectionError): log('booth did not open the tunnel'); await ws.close(code=1013); return ws
    finally: waiting.pop(session, None)
    log('browser tunnel open')
    async def pump(src, dst):
        async for m in src:
            if m.type != WSMsgType.BINARY: break
            await dst.send_bytes(m.data)
    tasks = [asyncio.create_task(pump(ws, target)), asyncio.create_task(pump(target, ws))]
    try:
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    finally:
        for t in tasks: t.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        await target.close(); await ws.close(); log('browser tunnel closed')
    return ws

async def ready(r):
    booth = control['ws']
    return web.Response(status=200 if booth is not None and not booth.closed else 503)
async def index(r): return web.FileResponse(webdir / 'index.html')

app.router.add_post('/access/resume', resume)
app.router.add_post('/access/session', ok204)
app.router.add_delete('/access/session', ok204)
app.router.add_post('/access/control', handover)
app.router.add_get('/access/core', browser_core)
app.router.add_get('/agent/control/{id}', agent_control)
app.router.add_get('/agent/core', agent_core)
app.router.add_get('/ready', ready)
app.router.add_get('/', index)
app.router.add_static('/', webdir)

async def main():
    runner = web.AppRunner(app); await runner.setup()
    await web.TCPSite(runner, os.environ.get('HOST', '127.0.0.1'), port).start()
    if os.environ.get('SOCKET'): await web.UnixSite(runner, os.environ['SOCKET']).start()  # tools/demo/public
    log(f'gateway http://127.0.0.1:{port}/')
    env = os.environ | {'MP_ACCESS_GATEWAY': f'ws://127.0.0.1:{port}', 'MYPRESENTER_TEST_PROFILE': str(data),
        'XDG_CONFIG_HOME': str(data), 'XDG_DATA_HOME': str(data), 'XDG_RUNTIME_DIR': str(data),
        'LYRICREF_CACHE': str(data / 'refs')}
    env.pop('ANTHROPIC_API_KEY', None)
    args = [os.environ['CORE'], '--store', str(data / 'library.db'), '--settings', str(data / 'settings.json'),
            '--api', os.environ.get('CORE_API', '127.0.0.1:4790'), '--audio-device', os.environ.get('CORE_AUDIO', 'none'), '--seconds', '0', '--advance', '0',
            '--bibles', os.environ['BIBLES'], '--imports', str(data / 'imports'), '--supervised', *os.environ.get('CORE_ARGS', '').split()]
    core = await asyncio.create_subprocess_exec(*args, stdin=asyncio.subprocess.PIPE, env=env,
        stdout=open(data / 'core.log', 'ab'), stderr=asyncio.subprocess.STDOUT)
    log('core pid', core.pid)
    stop = asyncio.Event()
    if sys.platform != 'win32':  # there Ctrl+C ends this program, and the core ends when its input closes
        for s in (signal.SIGTERM, signal.SIGINT): asyncio.get_running_loop().add_signal_handler(s, stop.set)
    waiter = asyncio.create_task(core.wait())
    await asyncio.wait([asyncio.create_task(stop.wait()), waiter], return_when=asyncio.FIRST_COMPLETED)
    if core.returncode is None:
        core.stdin.close()
        try: await asyncio.wait_for(core.wait(), 15)
        except TimeoutError: core.terminate(); await core.wait()
    log('core exit', core.returncode); await runner.cleanup()

if __name__ == '__main__':
    asyncio.run(main())
