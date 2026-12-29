import asyncio
from toolbar import icon_darkness
from params_lib import saved, open_app

OUT = "/home/user/microblock/screenshots"


async def snap(pg, tag):
    await pg.screenshot(path=f"{OUT}/probe_{tag}.png")
    print(tag, icon_darkness(f"{OUT}/probe_{tag}.png"))


async def main():
    b, pg, errors = await open_app()
    await snap(pg, "a_start")
    await pg.keyboard.press("Control+A")
    await pg.wait_for_timeout(500)
    await snap(pg, "b_ctrl_a")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(500)
    await snap(pg, "c_enter")
    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(500)
    await snap(pg, "d_click_field_no_select")
    await pg.keyboard.type("2")
    await pg.wait_for_timeout(500)
    await snap(pg, "e_typed")
    print("stored:", await saved(pg), "errors:", errors)
    await b.close()


asyncio.run(main())
