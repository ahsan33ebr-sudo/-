import asyncio
from toolbar import icon_darkness
from params_lib import saved, open_app

OUT = "/home/user/microblock/screenshots"

async def snap(pg, tag):
    await pg.screenshot(path=f"{OUT}/p2_{tag}.png")
    print(tag, icon_darkness(f"{OUT}/p2_{tag}.png"), flush=True)

async def main():
    b, pg, errors = await open_app()
    await snap(pg, "0_start")
    await pg.mouse.click(500, 125)
    await pg.wait_for_timeout(600)
    await snap(pg, "1_select")
    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(500)
    await snap(pg, "2_fieldclick")
    await pg.keyboard.press("Control+A")
    await pg.wait_for_timeout(300)
    await snap(pg, "3_ctrla")
    await pg.keyboard.type("2")
    await pg.wait_for_timeout(300)
    await snap(pg, "4_typed")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(800)
    await snap(pg, "5_enter")
    print("stored", await saved(pg), errors, flush=True)
    await b.close()

asyncio.run(main())
