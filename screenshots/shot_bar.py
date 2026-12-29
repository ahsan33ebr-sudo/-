import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.screenshot(path="bar.png", clip={"x":0,"y":0,"width":1280,"height":60})
    await b.close()
asyncio.run(main())
