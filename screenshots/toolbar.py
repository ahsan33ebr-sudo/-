import asyncio
from PIL import Image
from params_lib import saved, open_app

OUT = "/home/user/microblock/screenshots"


def icon_darkness(path):
    im = Image.open(path).convert("L")
    res = {}
    for name, x in [("undo", 140), ("redo", 180)]:
        crop = im.crop((x - 10, 18, x + 10, 38))
        px = list(crop.getdata())
        res[name] = round(sum(px) / len(px))  # higher = lighter (disabled)
    return res


async def main():
    b, pg, errors = await open_app()
    await pg.screenshot(path=f"{OUT}/t0_fresh.png")
    print("fresh", icon_darkness(f"{OUT}/t0_fresh.png"))

    await pg.mouse.click(500, 125)
    await pg.wait_for_timeout(700)
    await pg.screenshot(path=f"{OUT}/t1_selected.png")
    print("after select", icon_darkness(f"{OUT}/t1_selected.png"), await saved(pg))

    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(400)
    await pg.keyboard.press("Control+A")
    await pg.keyboard.type("2")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(900)
    await pg.screenshot(path=f"{OUT}/t2_edited.png")
    print("after edit", icon_darkness(f"{OUT}/t2_edited.png"), await saved(pg))
    print("errors", errors)
    await b.close()


if __name__ == "__main__":
    asyncio.run(main())
