import asyncio
from params_lib import saved, open_app

async def main():
    b, pg, errors = await open_app()
    logs = []
    pg.on("console", lambda m: logs.append(m.text))
    await pg.mouse.click(500, 125)
    await pg.wait_for_timeout(600)
    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(500)
    await pg.keyboard.press("Control+A")
    await pg.keyboard.type("2")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(800)
    # enable semantics tree for Flutter web
    ph = pg.locator("flt-semantics-placeholder")
    if await ph.count():
        await ph.first.dispatch_event("click")
        await pg.wait_for_timeout(500)
    btn = pg.get_by_role("button", name="Undo")
    print("undo buttons:", await btn.count())
    if await btn.count():
        print("disabled attr:", await btn.first.get_attribute("aria-disabled"))
        await btn.first.click()
        await pg.wait_for_timeout(800)
    print([l for l in logs if "DBG" in l])
    print("stored after undo:", await saved(pg))
    print("errors:", errors)
    await b.close()

asyncio.run(main())
