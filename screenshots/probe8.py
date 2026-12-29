import asyncio
from params_lib import open_app, saved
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
    await pg.wait_for_timeout(1000)
    for l in logs: 
        if "DBG" in l: print(l)
    print("stored:", await saved(pg))
    print("errors:", errors)
    await b.close()
asyncio.run(main())
