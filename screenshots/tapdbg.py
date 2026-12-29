import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    logs=[]; pg.on("console", lambda m: logs.append(m.text))
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(800)
    await pg.mouse.click(140, 28); await pg.wait_for_timeout(800)
    print("logs:", [l for l in logs if 'DBG' in l])
    print("nodes:", [n[0] for n in (await saved(pg)) or []], "errors:", errors)
    await b.close()
asyncio.run(main())
