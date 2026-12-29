import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(800)
    await pg.mouse.move(600, 400); await pg.wait_for_timeout(300)
    await pg.mouse.move(140, 28); await pg.wait_for_timeout(300)
    await pg.mouse.move(500, 400); await pg.wait_for_timeout(1200)
    await pg.screenshot(path="after_add_bar2.png", clip={"x":0,"y":0,"width":400,"height":60})
    await pg.mouse.click(140, 28); await pg.wait_for_timeout(1000)
    print("after undo", [n[0] for n in (await saved(pg)) or []])
    await b.close()
asyncio.run(main())
