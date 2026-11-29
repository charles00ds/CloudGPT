"""Play Dustline Basin from the relay through the result screen in a Web export."""

import argparse
from ast import literal_eval
from math import sqrt
from pathlib import Path

from playwright.sync_api import sync_playwright


VIEWPORT = {"width": 1152, "height": 648}
HOME_CAMERA = (-28, 0)


def project(cell, camera=HOME_CAMERA):
    """Project a ground cell through the starting orthographic camera."""
    x, z = (value - center for value, center in zip(cell, camera))
    horizontal = sqrt(11**2 + 13**2)
    distance = sqrt(horizontal**2 + 15**2)
    zoom = VIEWPORT["height"] / 24
    return (
        VIEWPORT["width"] / 2 + zoom * (13 * x - 11 * z) / horizontal,
        VIEWPORT["height"] / 2 + zoom * 15 * (11 * x + 13 * z) / (horizontal * distance),
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    parser.add_argument("--screenshots", type=Path)
    parser.add_argument("--result-timeout", type=int, default=360,
                        help="Seconds allowed for the tactical opponent to finish the match.")
    args = parser.parse_args()

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        page = browser.new_page(viewport=VIEWPORT, ignore_https_errors=args.self_signed)
        trace = []
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))

        def capture_console(event):
            if event.type == "error":
                errors.append(event.text)
            if event.text.startswith("IRON_FRONT_"):
                trace.append(event.text)

        page.on("console", capture_console)

        def expect(marker, timeout=15_000):
            return page.expect_console_message(lambda event: marker in event.text, timeout=timeout)

        def place(button_row, cell):
            with expect("IRON_FRONT_ARENA_ORDER=Build queued"):
                page.mouse.click(1005, button_row)
                page.mouse.move(*project(cell))
                page.mouse.click(*project(cell))

        def screenshot(name):
            if args.screenshots:
                args.screenshots.mkdir(parents=True, exist_ok=True)
                page.screenshot(path=args.screenshots / (name + ".png"))

        try:
            with expect("IRON_FRONT_FOUNDATION_READY", 60_000):
                response = page.goto(args.url)
                assert response and response.ok
            with expect("IRON_FRONT_DUSTLINE_READY"):
                page.locator("canvas").press("Tab")
                page.keyboard.press("Tab")
                page.keyboard.press("Enter")

            with expect("IRON_FRONT_ARENA_SELECTED=1"):
                page.mouse.click(*project((-29, -2)))
            with expect("IRON_FRONT_ARENA_ORDER=Harvest units=1"):
                page.mouse.click(*project((-28, -5)), button="right")

            with expect("IRON_FRONT_STRUCTURE_READY=generator", 45_000):
                place(174, (-35, -2))
            with expect("IRON_FRONT_STRUCTURE_READY=barracks", 55_000):
                place(270, (-35, -5))
                place(222, (-32, -2))

            with expect("IRON_FRONT_FLUX_DELIVERED=500", 95_000):
                with expect("IRON_FRONT_UNIT_ADDED=rifle player=1", 35_000):
                    with expect("IRON_FRONT_ARENA_ORDER=Training queued"):
                        page.mouse.click(1085, 121)
                        page.mouse.click(1005, 174)
            screenshot("dustline-economy")

            with page.expect_console_message(
                lambda event: event.text.startswith("IRON_FRONT_SKIRMISH_RESULT="), timeout=args.result_timeout * 1000
            ) as end:
                with page.expect_console_message(
                    lambda event: event.text.startswith("IRON_FRONT_ARENA_SELECTED=")
                    and not event.text.endswith("=0")
                ):
                    page.mouse.move(360, 160)
                    page.mouse.down()
                    page.mouse.move(850, 470, steps=8)
                    page.mouse.up()
                # Center the opposing sector without relying on markers hidden by fog.
                with expect("IRON_FRONT_DUSTLINE_CAMERA=") as jump:
                    page.mouse.click(137, 484)
                camera = literal_eval(jump.value.text.partition("=")[2])
                assert abs(camera[0] - 32) <= 2 and abs(camera[1] + 6) <= 2, camera
                with expect("IRON_FRONT_ARENA_ATTACK_ARMED"):
                    page.keyboard.press("KeyA", delay=75)
                with expect("IRON_FRONT_ARENA_ORDER=Attack-move"):
                    page.mouse.click(*project((29, -6), camera))

            result = end.value.text.partition("=")[2]
            assert result in {"Victory", "Defeat", "Draw"}, result
            screenshot("dustline-result")
            with expect("IRON_FRONT_DUSTLINE_READY"):
                page.keyboard.press("Enter")
            assert not errors, errors
        except Exception:
            screenshot("dustline-failure")
            print("Dustline trace:", *trace[-120:], sep="\n")
            raise
        print(f"Dustline Basin passed in Chromium {browser.version}: harvest, build, train, attack, {result.lower()} and rematch.")
        browser.close()


if __name__ == "__main__":
    main()
