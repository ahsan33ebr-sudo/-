import asyncio
from params_lib import saved, open_app


async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(500, 125)
    await pg.wait_for_timeout(600)
    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(400)
    await pg.keyboard.press("Control+A")
    await pg.keyboard.type("2")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(800)
    print("edited:", await saved(pg))
    await pg.screenshot(path="/home/user/microblock/screenshots/u1_before_undo.png")
    await pg.mouse.click(140, 28)
    await pg.wait_for_timeout(1000)
    print("after undo click:", await saved(pg))
    await pg.screenshot(path="/home/user/microblock/screenshots/u2_after_undo.png")
    print("errors:", errors)
    await b.close()


asyncio.run(main())
