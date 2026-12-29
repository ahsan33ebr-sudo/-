import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(1000)
    await pg.screenshot(path="after_add_bar.png", clip={"x":0,"y":0,"width":400,"height":60})
    await pg.mouse.click(140, 28); await pg.wait_for_timeout(1000)
    await pg.screenshot(path="after_undo_bar.png", clip={"x":0,"y":0,"width":400,"height":60})
    await b.close()
asyncio.run(main())
