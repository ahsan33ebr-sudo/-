import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    n0 = [n[0] for n in (await saved(pg)) or []]
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(800)
    n1 = [n[0] for n in (await saved(pg)) or []]
    print("before", n0, "after add", n1)
    await pg.mouse.click(140, 28); await pg.wait_for_timeout(800)
    print("after undo click", [n[0] for n in (await saved(pg)) or []])
    print("errors:", errors)
    await b.close()
asyncio.run(main())
