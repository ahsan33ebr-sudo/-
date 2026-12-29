import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.screenshot(path="start.png")
    await b.close()
asyncio.run(main())
