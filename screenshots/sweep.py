import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    logs=[]; pg.on("console", lambda m: logs.append(m.text))
    await pg.mouse.click(1056, 249); await pg.wait_for_timeout(800)
    for x in range(100, 200, 8):
        before=len(logs)
        await pg.mouse.click(x, 28); await pg.wait_for_timeout(350)
        hit=[l for l in logs[before:] if 'TAP' in l]
        print(x, "TAP" if hit else "-")
    await b.close()
asyncio.run(main())
