"""Play the first gather, build and train loop in the exported browser arena."""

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
        traces = []
        page.on("pageerror", lambda error: errors.append(str(error)))

        def on_console(event):
            if event.type == "error":
                errors.append(event.text)
            if event.text.startswith("IRON_FRONT_"):
                traces.append(event.text)

        page.on("console", on_console)

        def expect(message, timeout=15_000):
            return page.expect_console_message(lambda event: message in event.text, timeout=timeout)

        def place(button_y, cell_x, cell_y):
            with expect("IRON_FRONT_ARENA_ORDER=Build queued"):
                page.mouse.click(1005, button_y)
                page.mouse.move(cell_x, cell_y)
                page.mouse.click(cell_x, cell_y)

        try:
            with expect("IRON_FRONT_FOUNDATION_READY", 60_000):
                assert page.goto(args.url).ok
            with expect("IRON_FRONT_ARENA_READY"):
                page.locator("canvas").press("Tab")
                page.keyboard.press("Enter")
            place(173, 399, 197)
            with expect("IRON_FRONT_ARENA_ORDER=Order cancelled"):
                page.mouse.click(1082, 467)
            with expect("IRON_FRONT_STRUCTURE_READY=generator", 45_000):
                place(173, 399, 197)
                with expect("IRON_FRONT_ARENA_SELECTED=1"):
                    page.mouse.click(416, 145)
                with expect("IRON_FRONT_ARENA_ORDER=Harvest units=1"):
                    page.mouse.click(458, 116, button="right")
            with expect("IRON_FRONT_FLUX_DELIVERED=500", 95_000):
                with expect("IRON_FRONT_STRUCTURE_READY=barracks", 95_000):
                    place(207, 511, 176)
                    place(241, 298, 309)
            assert "IRON_FRONT_STRUCTURE_READY=refinery" in traces
            with expect("IRON_FRONT_UNIT_ADDED=rifle", 35_000):
                with expect("IRON_FRONT_ARENA_ORDER=Training queued"):
                    page.mouse.click(1005, 335)
            assert not errors, f"Browser errors: {errors}"
        except Exception:
            print("Arena trace:", *traces, sep="\n")
            raise
        print(f"Economy smoke passed in Chromium {browser.version}: placement, cancellation, Flux delivery and trained unit.")
        browser.close()


if __name__ == "__main__":
    main()
