import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--no-sandbox"])
        pg = await b.new_page()
        await pg.goto("http://127.0.0.1:8080/", wait_until="networkidle")
        await pg.wait_for_timeout(3000)
        print(await pg.evaluate("Object.keys(localStorage).map(k=>k+' => '+localStorage.getItem(k).slice(0,80))"))
        await b.close()
asyncio.run(main())
