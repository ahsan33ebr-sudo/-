import asyncio
from params_lib import open_app, saved
async def edit(pg):
    await pg.mouse.click(500, 125); await pg.wait_for_timeout(600)
    await pg.mouse.click(190, 273); await pg.wait_for_timeout(500)
    await pg.keyboard.press("Control+A"); await pg.keyboard.type("2")
    await pg.keyboard.press("Enter"); await pg.wait_for_timeout(800)
async def main():
    b, pg, errors = await open_app()
    await edit(pg)
    print("after edit:", await saved(pg))
    await pg.mouse.click(900, 700); await pg.wait_for_timeout(600)   # blank canvas, drop focus
    await pg.mouse.click(140, 28); await pg.wait_for_timeout(800)
    print("after undo click (focus cleared):", await saved(pg))
    print("errors:", errors)
    await b.close()
asyncio.run(main())
