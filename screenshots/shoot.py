import asyncio
from playwright.async_api import async_playwright

URL = "http://127.0.0.1:8080/"


async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        for name, w, h in [("desktop", 1280, 800), ("phone", 390, 844)]:
            pg = await b.new_page(viewport={"width": w, "height": h})
            logs = []
            pg.on("console", lambda m: logs.append(f"{m.type}: {m.text}"))
            pg.on("pageerror", lambda e: logs.append(f"PAGEERROR: {e}"))
            await pg.goto(URL, wait_until="networkidle")
            await pg.wait_for_timeout(4000)
            await pg.screenshot(path=f"/home/user/microblock/screenshots/{name}.png")
            errs = [line for line in logs if "error" in line.lower()]
            print(name, "errors:", errs[:5])
            await pg.close()
        await b.close()


asyncio.run(main())
