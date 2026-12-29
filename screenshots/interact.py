import asyncio
import json
from playwright.async_api import async_playwright

URL = "http://127.0.0.1:8080/"
KEY = "flutter.microblock.project.v1"
OUT = "/home/user/microblock/screenshots"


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
    return {
        "nodes": [(n["id"], n["block"], n.get("params", {})) for n in p["nodes"]],
        "wires": [(w["from"], w["to"]) for w in p["wires"]],
        "layout": d.get("layout"),
    }


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        pg = await b.new_page(viewport={"width": 1280, "height": 800})
        errors = []
        pg.on("pageerror", lambda e: errors.append(str(e)))
        await pg.goto(URL, wait_until="networkidle")
        await pg.wait_for_timeout(3000)
        print("1 initial:", await saved(pg))

        # select blink (header)
        await pg.mouse.click(500, 125)
        await pg.wait_for_timeout(800)
        await pg.screenshot(path=f"{OUT}/s1_selected.png")

        # add digital out from palette
        await pg.mouse.click(1150, 302)
        await pg.wait_for_timeout(800)
        s = await saved(pg)
        print("2 after add:", [n[:2] for n in s["nodes"]])
        await pg.screenshot(path=f"{OUT}/s2_added.png")

        # wire blink.state -> digital_out.value
        await pg.mouse.click(621, 150)
        await pg.wait_for_timeout(300)
        await pg.mouse.click(545, 230)
        await pg.wait_for_timeout(800)
        s = await saved(pg)
        print("3 after wire:", s["wires"])
        await pg.screenshot(path=f"{OUT}/s3_wired.png")

        # drag blink card by (+40,+30)
        await pg.mouse.move(500, 125)
        await pg.mouse.down()
        for i in range(1, 11):
            await pg.mouse.move(500 + i * 4, 125 + i * 3)
            await pg.wait_for_timeout(30)
        await pg.mouse.up()
        await pg.wait_for_timeout(800)
        s = await saved(pg)
        print("4 layout after drag:", s["layout"])

        # undo should revert the drag
        await pg.click("text=\u0648\u0627\u06af\u0631\u062f", timeout=1000) if False else None
        print("errors:", errors)
        await b.close()


asyncio.run(main())
