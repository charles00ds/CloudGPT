"""Verify match HUD input and remapping in the exported Godot Web build."""

import argparse
from pathlib import Path

from playwright.sync_api import sync_playwright


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    parser.add_argument("--screenshot", type=Path)
    args = parser.parse_args()
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        context = browser.new_context(
            viewport={"width": 1152, "height": 648},
            ignore_https_errors=args.self_signed,
        )
        page = context.new_page()
        errors = []
        trace = []
        page.on("pageerror", lambda event: errors.append(str(event)))

        def capture(event):
            if event.type == "error":
                errors.append(event.text)
            if event.text.startswith("IRON_FRONT_"):
                trace.append(event.text)

        page.on("console", capture)

        def expect(value, timeout=10_000):
            return page.expect_console_message(lambda event: value in event.text, timeout=timeout)

        def advance():
            page.evaluate("() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))")

        def choose_skirmish():
            with expect("IRON_FRONT_HUD_READY"):
                page.locator("canvas").press("Tab")
                page.keyboard.press("Tab")
                page.keyboard.press("Enter")

        try:
            with expect("IRON_FRONT_FOUNDATION_READY", 65_000):
                response = page.goto(args.url)
                assert response and response.ok
            choose_skirmish()
            advance()
            assert page.locator("canvas").is_visible()
            with expect("IRON_FRONT_ARENA_SELECTED=1"):
                page.mouse.click(590, 282)
            with expect("IRON_FRONT_ARENA_ATTACK_ARMED"):
                page.mouse.click(276, 608)
            page.keyboard.press("Escape")

            page.mouse.click(957, 35)
            advance()
            page.mouse.click(516, 428)
            page.keyboard.press("KeyJ", delay=75)
            page.keyboard.press("Escape")
            advance()
            with expect("IRON_FRONT_ARENA_ATTACK_ARMED"):
                page.keyboard.press("KeyJ", delay=75)
            page.keyboard.press("Escape")

            with expect("IRON_FRONT_DUSTLINE_CAMERA="):
                page.mouse.click(75, 470)
            page.set_viewport_size({"width": 1366, "height": 768})
            advance()
            page.set_viewport_size({"width": 1920, "height": 1080})
            advance()
            page.set_viewport_size({"width": 1152, "height": 648})
            advance()
            with expect("IRON_FRONT_DUSTLINE_CAMERA="):
                page.mouse.click(100, 497)

            # Focus leaves the Godot canvas and returns. The remap remains usable.
            other = context.new_page()
            other.bring_to_front()
            page.bring_to_front()
            advance()
            with expect("IRON_FRONT_ARENA_ATTACK_ARMED"):
                page.keyboard.press("KeyJ", delay=75)
            assert not errors, errors
        except Exception:
            print("HUD trace:", *trace[-85:], sep="\n")
            raise
        finally:
            if args.screenshot:
                page.screenshot(path=args.screenshot)
        print(f"IRON_FRONT_BROWSER_HUD=PASS in Chromium {browser.version}")
        browser.close()


if __name__ == "__main__":
    main()
