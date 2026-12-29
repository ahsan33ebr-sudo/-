import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(800)
    print("after add:", [n[0] for n in (await saved(pg)) or []])
    await pg.mouse.click(180, 28); await pg.wait_for_timeout(800)
    print("after undo@180:", [n[0] for n in (await saved(pg)) or []])
    await pg.mouse.click(140, 28); await pg.wait_for_timeout(800)
    print("after redo@140:", [n[0] for n in (await saved(pg)) or []])
    # param edit then undo
    await pg.mouse.click(500, 125); await pg.wait_for_timeout(600)
    await pg.mouse.click(190, 273); await pg.wait_for_timeout(500)
    await pg.keyboard.press("Control+A"); await pg.keyboard.type("2"); await pg.keyboard.press("Enter"); await pg.wait_for_timeout(800)
    print("after edit:", await saved(pg))
    await pg.mouse.click(180, 28); await pg.wait_for_timeout(800)
    print("after undo@180 (edit):", await saved(pg))
    print("errors:", errors)
    await b.close()
asyncio.run(main())
