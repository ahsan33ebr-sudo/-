import json
from playwright.async_api import async_playwright

URL = "http://127.0.0.1:8080/"
KEY = "flutter.microblock.project.v1"


async def saved(pg):
    raw = await pg.evaluate(f"localStorage.getItem('{KEY}')")
    if raw is None:
        return None
    if raw.startswith("!"):
        raw = raw[1:]
    d = json.loads(raw)
    if isinstance(d, str):
        d = json.loads(d)
    p = d.get("project", d)
    return [(n["id"], n.get("params", {})) for n in p["nodes"]]


async def open_app():
    p = await async_playwright().start()
    b = await p.chromium.launch(args=["--no-sandbox"])
    pg = await b.new_page(viewport={"width": 1280, "height": 800})
    errors = []
    pg.on("pageerror", lambda e: errors.append(str(e)))
    await pg.goto(URL, wait_until="networkidle")
    await pg.wait_for_timeout(3000)
    return b, pg, errors
