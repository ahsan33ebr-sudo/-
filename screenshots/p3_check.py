import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    txt = await pg.evaluate("document.body.innerText")
    await pg.screenshot(path="p3_start.png")
    print("errors:", errors)
    await b.close()
asyncio.run(main())
