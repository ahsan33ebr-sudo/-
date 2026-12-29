import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(60, 28); await pg.wait_for_timeout(800)
    print("after lang click:", await pg.evaluate("JSON.stringify(Object.keys(localStorage).map(k=>[k,localStorage.getItem(k).slice(0,30)]))"))
    await pg.screenshot(path="lang.png", clip={"x":0,"y":0,"width":400,"height":60})
    await b.close()
asyncio.run(main())
