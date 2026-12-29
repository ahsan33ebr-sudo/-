import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(215, 78); await pg.wait_for_timeout(900)
    await pg.mouse.click(325, 131); await pg.wait_for_timeout(2000)
    await pg.screenshot(path="sim_run.png")
    await pg.mouse.click(325, 131); await pg.wait_for_timeout(300)   # pause
    print("errors:", errors)
    await b.close()
asyncio.run(main())
