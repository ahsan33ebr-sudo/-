import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(500, 125); await pg.wait_for_timeout(800)
    print("after add:", [n[0] for n in (await saved(pg)) or []])
    for x in (128, 136, 140, 146, 152):
        await pg.mouse.click(x, 28); await pg.wait_for_timeout(700)
        s = [n[0] for n in (await saved(pg)) or []]
        print("click x", x, "->", s)
        if not s:
            break
    print("errors:", errors)
    await b.close()
asyncio.run(main())
