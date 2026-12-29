import asyncio
from params_lib import open_app, saved
async def main():
    b, pg, errors = await open_app()
    await pg.mouse.click(500, 125)
    await pg.wait_for_timeout(600)
    await pg.mouse.click(190, 273)
    await pg.wait_for_timeout(500)
    await pg.keyboard.press("Control+A")
    await pg.keyboard.type("2")
    await pg.keyboard.press("Enter")
    await pg.wait_for_timeout(800)
    await pg.evaluate("document.querySelector('flt-semantics-placeholder') && document.querySelector('flt-semantics-placeholder').click()")
    await pg.wait_for_timeout(800)
    info = await pg.evaluate("""Array.from(document.querySelectorAll('flt-semantics')).filter(e=>/undo|redo|Undo|Redo|واگرد|بازگرد/i.test(e.getAttribute('aria-label')||e.textContent||'')).map(e=>[e.getAttribute('aria-label'),e.getAttribute('aria-disabled'),e.getAttribute('role'),e.tagName])""")
    print("semantics:", info)
    await b.close()
asyncio.run(main())
