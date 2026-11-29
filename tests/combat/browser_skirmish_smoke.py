"""Run an integration skirmish to its result in a Web export."""

import argparse

from playwright.sync_api import sync_playwright


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    args = parser.parse_args()

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        page = browser.new_page(
            viewport={"width": 1152, "height": 648},
            ignore_https_errors=args.self_signed,
        )
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda event: errors.append(event.text) if event.type == "error" else None)

        def expect(message, timeout=15_000):
            return page.expect_console_message(lambda event: message in event.text, timeout=timeout)

        with expect("IRON_FRONT_FOUNDATION_READY", 60_000):
            assert page.goto(args.url).ok
        with expect("IRON_FRONT_ARENA_READY"):
            page.locator("canvas").press("Tab")
            page.keyboard.press("Enter")
        with expect("IRON_FRONT_SKIRMISH_READY"):
            page.mouse.click(935, 24)
        with expect("IRON_FRONT_ARENA_SELECTED=4"):
            page.mouse.move(330, 250)
            page.mouse.down()
            page.mouse.move(475, 405, steps=8)
            page.mouse.up()
        with expect("IRON_FRONT_ARENA_ORDER=Attack structure units=4"):
            page.mouse.click(850, 309, button="right")
        with expect("IRON_FRONT_SKIRMISH_RESULT=Defeat", 160_000):
            with expect("IRON_FRONT_ARENA_ORDER=Move units=4"):
                # Withdraw the army so the opponent can eliminate command.
                page.mouse.click(112, 285, button="right")
        with expect("IRON_FRONT_SKIRMISH_READY"):
            page.keyboard.press("Enter")
        assert not errors, f"Browser errors: {errors}"
        print(f"Skirmish passed in Chromium {browser.version}: direct attack, AI victory, and rematch.")
        browser.close()


if __name__ == "__main__":
    main()
