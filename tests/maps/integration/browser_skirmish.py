"""Start both maps and all difficulty levels through the exported command console."""

import argparse
from math import hypot

from playwright.sync_api import sync_playwright

VIEWPORT = {"width": 1152, "height": 648}
BATTLEFIELDS = {
    "Dustline Basin": {
        "choice": 2, "camera": (-28, 0), "harvester": (-29, -2), "flux": (-28, -5),
    },
    "Frozen Relay": {
        "choice": 3, "camera": (-51, -10), "harvester": (-47, -14), "flux": (-42, -16),
    },
}
DIFFICULTIES = {"Easy": 4, "Normal": 5, "Hard": 6}


def project(cell, camera):
    x, z = (value - center for value, center in zip(cell, camera))
    horizontal = hypot(11, 13)
    distance = hypot(horizontal, 15)
    scale = VIEWPORT["height"] / 24
    return (
        VIEWPORT["width"] / 2 + scale * (13 * x - 11 * z) / horizontal,
        VIEWPORT["height"] / 2 + scale * 15 * (11 * x + 13 * z) / (horizontal * distance),
    )


def check_match(browser, url, self_signed, name, difficulty):
    with browser.new_context(viewport=VIEWPORT, ignore_https_errors=self_signed) as context:
        page = context.new_page()
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda event: errors.append(event.text) if event.type == "error" else None)

        def expect(marker, timeout=15_000):
            return page.expect_console_message(lambda event: marker in event.text, timeout=timeout)

        with expect("IRON_FRONT_FOUNDATION_READY", 60_000):
            response = page.goto(url)
            assert response and response.ok
        page.mouse.click(1041, 608)
        page.wait_for_timeout(300)
        page.keyboard.press("Enter")
        page.wait_for_timeout(300)
        battlefield = BATTLEFIELDS[name]
        for index in range(1, 8):
            page.keyboard.press("Tab")
            if index in [battlefield["choice"], DIFFICULTIES[difficulty]]:
                page.keyboard.press("Enter")
        page.keyboard.type("62417")
        page.keyboard.press("Tab")
        marker = f"IRON_FRONT_BATTLEFIELD_READY={name} difficulty={difficulty} seed=62417"
        with expect(marker):
            page.keyboard.press("Enter")
        harvester = project(battlefield["harvester"], battlefield["camera"])
        with expect("IRON_FRONT_ARENA_SELECTED=1"):
            page.mouse.click(*harvester)
        flux = project(battlefield["flux"], battlefield["camera"])
        with expect("IRON_FRONT_ARENA_ORDER=Harvest units=1"):
            page.mouse.click(*flux, button="right")
        assert not errors, errors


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
        for name in BATTLEFIELDS:
            for difficulty in DIFFICULTIES:
                check_match(browser, args.url, args.self_signed, name, difficulty)
                print(f"{name}, {difficulty}: setup, selection and harvesting passed in Chromium {browser.version}.")
        browser.close()


if __name__ == "__main__":
    main()
