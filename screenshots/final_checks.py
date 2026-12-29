import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(800)   # add Digital In
    names = [n[0] for n in (await saved(pg)) or []]
    await pg.mouse.click(20, 28); await pg.wait_for_timeout(800)      # dark theme
    dark = await pg.evaluate("localStorage.getItem('flutter.microblock.dark')")
    await pg.mouse.click(60, 28); await pg.wait_for_timeout(800)      # English
    lang = await pg.evaluate("localStorage.getItem('flutter.microblock.lang_fa')")
    await pg.screenshot(path="final_en_dark.png")
    await pg.reload(wait_until="networkidle"); await pg.wait_for_timeout(3000)
    after = [n[0] for n in (await saved(pg)) or []]
    dark2 = await pg.evaluate("localStorage.getItem('flutter.microblock.dark')")
    print("added:", names, "| dark stored:", dark, "| lang_fa stored:", lang)
    print("after reload nodes:", after, "| dark after reload:", dark2, "| errors:", errors)
    await b.close()
asyncio.run(main())
