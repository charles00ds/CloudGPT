"""Verify the production export's progress, retry and browser suspension paths."""

import argparse
from time import perf_counter

from playwright.sync_api import sync_playwright


def start(page, url):
    with page.expect_console_message(lambda event: "IRON_FRONT_FOUNDATION_READY" in event.text, timeout=90_000):
        response = page.goto(url, wait_until="domcontentloaded")
        assert response and response.ok


def verify_production(browser, url, self_signed):
    options = {"viewport": {"width": 1152, "height": 648}, "ignore_https_errors": self_signed}
    with browser.new_context(**options) as context:
        page = context.new_page()
        cdp = context.new_cdp_session(page)
        cdp.send("Network.enable")
        cdp.send("Network.setCacheDisabled", {"cacheDisabled": True})
        cdp.send("Network.emulateNetworkConditions", {
            "offline": False, "latency": 30,
            "downloadThroughput": 25_000_000 / 8, "uploadThroughput": 25_000_000 / 8,
        })
        before = perf_counter()
        start(page, url)
        first_playable = perf_counter() - before
        page.locator("#loading").wait_for(state="hidden")
        resources = page.evaluate("""() => performance.getEntriesByType("resource")
            .filter(entry => entry.encodedBodySize).map(entry => ({
                file: new URL(entry.name).pathname.split("/").pop(),
                encoded: entry.encodedBodySize, decoded: entry.decodedBodySize
            }))""")
        cdp.send("Network.emulateNetworkConditions", {
            "offline": False, "latency": 0, "downloadThroughput": -1, "uploadThroughput": -1,
        })
        # Opening the real Dustline battlefield also attaches the visibility listener.
        with page.expect_console_message(lambda e: "IRON_FRONT_DUSTLINE_READY" in e.text, timeout=20_000):
            page.locator("canvas").press("Tab")
            page.keyboard.press("Tab")
            page.keyboard.press("Enter")
        battlefield_ready = perf_counter() - before
        # A headless browser often does not set hidden on tab switching. Drive the
        # real browser event listener deterministically, without editing game state.
        for hidden in (True, False):
            with page.expect_console_message(lambda e: f"IRON_FRONT_TAB_HIDDEN={str(hidden).lower()}" in e.text):
                page.evaluate("""hidden => {
                    Object.defineProperty(document, 'hidden', {configurable: true, value: hidden});
                    document.dispatchEvent(new Event('visibilitychange'));
                }""", hidden)
        mode = page.evaluate("""() => {
            const canvas = document.querySelector('#canvas');
            const gl = canvas.getContext('webgl2');
            const extension = gl && gl.getExtension('WEBGL_lose_context');
            if (extension) {
                extension.loseContext();
                return 'WEBGL_lose_context';
            }
            canvas.dispatchEvent(new Event('webglcontextlost', {cancelable: true}));
            return 'dispatched context-loss event';
        }""")
        page.get_by_role("button", name="Reload game").wait_for()
        assert "current match will restart" in page.locator("#message").inner_text()
        with page.expect_console_message(lambda e: "IRON_FRONT_FOUNDATION_READY" in e.text, timeout=90_000):
            page.get_by_role("button", name="Reload game").click()
        page.locator("#loading").wait_for(state="hidden")
        print(f"First playable at 25 Mbps: {first_playable:.2f} s; Dustline ready: {battlefield_ready:.2f} s.")
        print(f"Resources: {resources}")
        print(f"Visibility listener and {mode} recovery/reload passed.")

    with browser.new_context(**options) as context:
        page = context.new_page()
        broken_asset = "**/index.pck"
        page.route(broken_asset, lambda route: route.abort("failed"))
        page.goto(url, wait_until="domcontentloaded")
        page.get_by_role("button", name="Retry loading").wait_for(timeout=90_000)
        assert "check your connection" in page.locator("#message").inner_text().lower()
        page.unroute(broken_asset)
        with page.expect_console_message(lambda e: "IRON_FRONT_FOUNDATION_READY" in e.text, timeout=90_000):
            page.get_by_role("button", name="Retry loading").click()
        page.locator("#loading").wait_for(state="hidden")
        print("Blocked initial pack download and successful keyboard-accessible retry passed.")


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
        verify_production(browser, args.url, args.self_signed)
        browser.close()


if __name__ == "__main__":
    main()
