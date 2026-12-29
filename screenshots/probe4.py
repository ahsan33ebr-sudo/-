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
    await pg.mouse.move(140, 28)
    await pg.wait_for_timeout(300)
    await pg.mouse.down()
    await pg.mouse.up()
    await pg.wait_for_timeout(800)
    print([l for l in logs if "DBG" in l])
    print("stored after undo click:", await saved(pg))
    await b.close()

asyncio.run(main())
