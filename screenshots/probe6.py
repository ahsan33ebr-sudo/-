import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    before = await pg.evaluate("JSON.stringify(Object.keys(localStorage).map(k=>[k,localStorage.getItem(k).slice(0,40)]))")
    print("before", before)
    await pg.mouse.click(20, 28)
    await pg.wait_for_timeout(800)
    after = await pg.evaluate("JSON.stringify(Object.keys(localStorage).map(k=>[k,localStorage.getItem(k).slice(0,40)]))")
    print("after theme click", after)
    await pg.screenshot(path="theme.png", clip={"x":0,"y":0,"width":1280,"height":200})
    await b.close()
asyncio.run(main())
