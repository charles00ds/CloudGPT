"""Exercise the command arena in an exported Godot build at its base viewport."""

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
        arrivals = []
        page.on("pageerror", lambda error: errors.append(str(error)))

        def on_console(message):
            if message.type == "error":
                errors.append(message.text)
            if message.text.startswith("IRON_FRONT_ARENA_ARRIVED="):
                arrivals.append(message.text.split(" cell=", 1)[1])

        page.on("console", on_console)

        def expect(message, timeout=15_000):
            return page.expect_console_message(lambda event: message in event.text, timeout=timeout)

        with expect("IRON_FRONT_FOUNDATION_READY", 60_000):
            assert page.goto(args.url).ok
        with expect("IRON_FRONT_ARENA_READY"):
            # The scanner starts focused; the arena is the next keyboard action.
            page.locator("canvas").press("Tab")
            page.keyboard.press("Enter")
        with expect("IRON_FRONT_ARENA_SELECTED=1"):
            page.mouse.click(386, 264)
        with expect("IRON_FRONT_ARENA_SELECTED=2"):
            page.keyboard.down("Shift")
            page.mouse.click(411, 280)
            page.keyboard.up("Shift")
        with expect("IRON_FRONT_ARENA_SELECTED=4"):
            page.mouse.move(330, 250)
            page.mouse.down()
            page.mouse.move(475, 405, steps=8)
            page.mouse.up()
        with expect("IRON_FRONT_ARENA_GROUP_SAVED=1 units=4"):
            page.keyboard.press("Shift+Digit1")
        with expect("IRON_FRONT_ARENA_SELECTED=0"):
            page.mouse.click(700, 185)
        with expect("IRON_FRONT_ARENA_SELECTED=4"):
            page.keyboard.press("1")
        with expect("IRON_FRONT_ARENA_ORDER=Move units=4"):
            page.mouse.click(710, 351, button="right")

        deadline = 12_000
        while len(arrivals) < 4 and deadline > 0:
            page.wait_for_timeout(100)
            deadline -= 100
        assert len(arrivals) == 4 and len(set(arrivals)) == 4, arrivals

        with expect("IRON_FRONT_ARENA_ATTACK_ARMED"):
            page.keyboard.press("KeyA", delay=75)
        with expect("IRON_FRONT_ARENA_ORDER=Attack-move units=4"):
            page.mouse.click(460, 410)
        with expect("IRON_FRONT_ARENA_ORDER=Stop units=4"):
            page.keyboard.press("s")
        with expect("IRON_FRONT_ARENA_ORDER=Hold units=4"):
            page.keyboard.press("h")
        battlefield = {"x": 110, "y": 110, "width": 925, "height": 435}
        before_zoom = page.screenshot(clip=battlefield)
        page.mouse.move(720, 380)
        page.mouse.wheel(0, -120)
        for _ in range(10):
            after_zoom = page.screenshot(clip=battlefield)
            if after_zoom != before_zoom:
                break
        else:
            raise AssertionError("Wheel zoom did not change the battlefield view")
        page.keyboard.down("ArrowRight")
        try:
            for _ in range(10):
                if page.screenshot(clip=battlefield) != after_zoom:
                    break
            else:
                raise AssertionError("Arrow camera pan did not change the battlefield view")
        finally:
            page.keyboard.up("ArrowRight")

        assert not errors, f"Browser errors: {errors}"
        print(f"Arena smoke passed in Chromium {browser.version}: selection, group recall, movement and orders.")
        browser.close()


if __name__ == "__main__":
    main()
