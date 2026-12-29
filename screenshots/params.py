import asyncio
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


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        pg = await b.new_page(viewport={"width": 1280, "height": 800})
        errors = []
        pg.on("pageerror", lambda e: errors.append(str(e)))
        await pg.goto(URL, wait_until="networkidle")
        await pg.wait_for_timeout(3000)

        # select blink, then edit frequency
        await pg.mouse.click(500, 125)
        await pg.wait_for_timeout(600)
        await pg.mouse.click(190, 273)
        await pg.wait_for_timeout(400)
        await pg.keyboard.press("Control+A")
        await pg.keyboard.type("2")
        await pg.keyboard.press("Enter")
        await pg.wait_for_timeout(800)
        print("after frequency=2:", await saved(pg))
        await pg.screenshot(path="/home/user/microblock/screenshots/p1_freq2.png")

        # undo (AppBar undo button)
        await pg.mouse.click(140, 28)
        await pg.wait_for_timeout(800)
        print("after undo:", await saved(pg))
        print("errors:", errors)
        await b.close()


asyncio.run(main())
