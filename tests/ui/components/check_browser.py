"""Verify the exported command console, gallery, and keyboard focus in Chromium."""

import argparse
from io import BytesIO
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

DESIGN_WIDTH = 1152
DESIGN_HEIGHT = 648
VIEWPORTS = [(1280, 720), (1366, 768), (1920, 1080), (2560, 1080)]


def screen_point(width, height, x, y):
    scale = min(width / DESIGN_WIDTH, height / DESIGN_HEIGHT)
    left = (width - scale * DESIGN_WIDTH) / 2
    top = (height - scale * DESIGN_HEIGHT) / 2
    return left + x * scale, top + y * scale


def color_count(png, bounds, color, tolerance=17):
    surface = Image.open(BytesIO(png)).convert("RGB").crop(bounds)
    pixels = surface.get_flattened_data() if hasattr(surface, "get_flattened_data") else surface.getdata()
    return sum(
        all(abs(value - expected) <= tolerance for value, expected in zip(pixel, color))
        for pixel in pixels
    )


def bounds(width, height, rect):
    x1, y1 = screen_point(width, height, rect[0], rect[1])
    x2, y2 = screen_point(width, height, rect[2], rect[3])
    return round(x1), round(y1), round(x2), round(y2)


def check_page(browser, args, width, height):
    page = browser.new_page(
        viewport={"width": width, "height": height},
        ignore_https_errors=args.self_signed,
    )
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on(
        "console",
        lambda message: errors.append(message.text) if message.type == "error" else None,
    )
    with page.expect_console_message(
        lambda message: "IRON_FRONT_FOUNDATION_READY" in message.text, timeout=60_000
    ):
        response = page.goto(args.url)
        assert response and response.ok, "The web preview did not load"
    assert page.locator("canvas").is_visible(), "Game canvas is unavailable"

    page.mouse.click(*screen_point(width, height, 1041, 608))
    page.wait_for_timeout(300)
    operations = page.screenshot()
    assert color_count(
        operations, bounds(width, height, (20, 250, 420, 520)), (78, 214, 232)
    ) > 1_000, "Operations did not show its primary action"

    page.mouse.click(*screen_point(width, height, 65, 602))
    page.wait_for_timeout(300)
    gallery = page.screenshot()
    focus_zone = bounds(width, height, (19, 100, 305, 218))
    yellow = (245, 196, 81)
    assert color_count(gallery, focus_zone, yellow) > 80, "Gallery focus ring is missing"

    page.keyboard.press("Tab")
    moved_focus = page.screenshot()
    assert moved_focus != gallery and color_count(moved_focus, focus_zone, yellow) > 80, (
        "Tab did not advance visible gallery focus"
    )

    if args.screenshots:
        tag = f"{width}x{height}"
        for caption, image in [("operations", operations), ("gallery", gallery)]:
            (args.screenshots / f"{tag}-{caption}.png").write_bytes(image)

    assert not errors, f"Browser errors: {errors}"
    print(f"{width}×{height}: Operations, gallery and moving keyboard focus passed.")
    page.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    parser.add_argument("--screenshots", type=Path)
    args = parser.parse_args()
    if args.screenshots:
        args.screenshots.mkdir(parents=True, exist_ok=True)

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        try:
            for width, height in VIEWPORTS:
                check_page(browser, args, width, height)
        finally:
            browser.close()


if __name__ == "__main__":
    main()
