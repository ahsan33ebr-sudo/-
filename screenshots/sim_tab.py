import asyncio
from params_lib import open_app
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(215, 78); await pg.wait_for_timeout(900)
    await pg.screenshot(path="sim_tab_1.png")
    print("errors:", errors)
    await b.close()
asyncio.run(main())
