"""Check the exported foundation in a desktop Chromium browser."""

import argparse

from playwright.sync_api import sync_playwright


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    parser.add_argument("--screenshot")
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
        page.on(
            "console",
            lambda message: errors.append(message.text)
            if message.type == "error"
            else None,
        )
        with page.expect_console_message(
            lambda message: "IRON_FRONT_FOUNDATION_READY imported_clip=" in message.text,
            timeout=60_000,
        ):
            with page.expect_response(lambda response: response.url.endswith("/index.wasm")) as wasm:
                response = page.goto(args.url)
            assert response and response.ok, "The preview did not load"
            assert wasm.value.headers["content-type"].split(";")[0] == "application/wasm"

        canvas = page.locator("canvas")
        assert canvas.is_visible(), "Game canvas is not visible"
        scene = {"x": 320, "y": 110, "width": 512, "height": 415}
        before = page.screenshot(clip=scene)
        if args.screenshot:
            page.screenshot(path=args.screenshot)
        with page.expect_console_message(lambda message: "IRON_FRONT_SCAN_ACTIVE=true" in message.text):
            canvas.press("Enter")
        for _ in range(10):
            if page.screenshot(clip=scene) != before:
                break
        else:
            raise AssertionError("The scanner did not animate in the 3D scene")
        with page.expect_console_message(lambda message: "IRON_FRONT_SCAN_ACTIVE=false" in message.text):
            canvas.press("Enter")

        assert not errors, f"Browser errors: {errors}"
        print(f"Web smoke passed in Chromium {browser.version}: WebAssembly MIME, canvas, imported animation and keyboard input.")
        browser.close()


if __name__ == "__main__":
    main()
