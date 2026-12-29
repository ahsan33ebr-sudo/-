import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(500, 125)
    await pg.wait_for_timeout(600)
    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(500)
    await pg.keyboard.press("Control+A")
    await pg.keyboard.type("2")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(1000)
    await pg.screenshot(path="after_edit.png", clip={"x":0,"y":0,"width":1280,"height":60})
    await b.close()
asyncio.run(main())
