"""Launch the exported Dustline skirmish as each faction through the command console."""

import argparse
from io import BytesIO
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

VIEWPORT = {"width": 1152, "height": 648}


def start_skirmish(browser, url, self_signed, faction):
    with browser.new_context(viewport=VIEWPORT, ignore_https_errors=self_signed) as context:
        page = context.new_page()
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda event: errors.append(event.text) if event.type == "error" else None)
        with page.expect_console_message(lambda event: "IRON_FRONT_FOUNDATION_READY" in event.text, timeout=60000):
            response = page.goto(url)
            assert response and response.ok
        page.mouse.click(1041, 608)
        page.wait_for_timeout(300)
        page.keyboard.press("Enter")
        page.wait_for_timeout(300)
        if faction == "forge":
            page.keyboard.press("Tab")
            page.keyboard.press("Enter")
        for _ in range(4 if faction == "forge" else 5):
            page.keyboard.press("Tab")
        with page.expect_console_message(lambda event: f"IRON_FRONT_DUSTLINE_FACTION={faction}" in event.text, timeout=15000):
            page.keyboard.press("Enter")
        page.wait_for_timeout(500)
        assert not errors, errors
        screenshot = page.screenshot()
        image = Image.open(BytesIO(screenshot)).convert("RGB")
        # The center of the opposing HQ sector is under opaque shroud at the start.
        assert max(image.getpixel((127, 494))) < 45, "Minimap leaked the unexplored enemy HQ"
        return screenshot


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    parser.add_argument("--screenshots", type=Path)
    args = parser.parse_args()
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        try:
            images = {side: start_skirmish(browser, args.url, args.self_signed, side) for side in ("meridian", "forge")}
        finally:
            browser.close()
    assert images["meridian"] != images["forge"], "Both factions rendered the same scene"
    if args.screenshots:
        args.screenshots.mkdir(parents=True, exist_ok=True)
        for side, image in images.items():
            (args.screenshots / f"{side}-dustline.png").write_bytes(image)
    print("Both factions launched from the exported command console with enemy HQ under fog.")


if __name__ == "__main__":
    main()
