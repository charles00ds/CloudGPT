"""Verify the semantic controls on an actual IRON FRONT Web export."""

import argparse
import re

from playwright.sync_api import expect, sync_playwright


def tab_to(page, target, limit=16):
    """Reach the visible control from the current keyboard focus."""
    for _ in range(limit):
        if target.evaluate("(node) => node === document.activeElement"):
            return
        page.keyboard.press("Tab")
    raise AssertionError(f"Tab could not reach {target}")


def activate(page, target):
    tab_to(page, target)
    page.keyboard.press("Enter")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    args = parser.parse_args()

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=args.chromium, args=[
            "--enable-unsafe-swiftshader", "--use-angle=swiftshader",
        ])
        page = browser.new_page(
            viewport={"width": 1152, "height": 648},
            ignore_https_errors=args.self_signed,
        )
        errors = []
        page.on("pageerror", lambda error: errors.append(str(error)))
        page.on("console", lambda message: errors.append(message.text) if message.type == "error" else None)

        def expect_marker(marker, timeout=12_000):
            return page.expect_console_message(lambda event: marker in event.text, timeout=timeout)

        opener = page.get_by_role("button", name="Browser controls (F8)")
        panel = page.locator("#browser-controls")
        heading = panel.get_by_role("heading")
        close = panel.get_by_role("button", name="Return focus to game canvas")
        try:
            with expect_marker("IRON_FRONT_FOUNDATION_READY", timeout=65_000):
                assert page.goto(args.url).ok
            expect(opener).to_be_visible()
            page.keyboard.press("F8")
            expect(heading).to_have_text("Meridian field relay")
            expect(heading).to_be_focused()
            assert 'button "Command console"' in panel.aria_snapshot(), panel.aria_snapshot()
            with expect_marker("IRON_FRONT_SCAN_ACTIVE=true"):
                activate(page, panel.get_by_role("button", name="Activate scanner"))
            expect(panel.get_by_role("button", name="Pause scanner")).to_be_focused()
            expect(panel.get_by_role("status")).to_have_text("Scanner active")
            with expect_marker("IRON_FRONT_CONSOLE_SCREEN=Operations"):
                activate(page, panel.get_by_role("button", name="Command console"))
            expect(heading).to_have_text("Operations")
            expect(heading).to_be_focused()
            activate(page, panel.get_by_role("button", name="Configure skirmish"))
            expect(heading).to_have_text("Skirmish setup")
            expect(heading).to_be_focused()

            snapshot = panel.aria_snapshot()
            for label in ("Faction", "Battlefield", "Difficulty"):
                assert f'combobox "{label}"' in snapshot, snapshot
            assert 'button "Start skirmish"' in snapshot, snapshot
            for label, selection, expected_index in (
                ("Faction", "End", "1"), ("Battlefield", "End", "1"), ("Difficulty", "End", "2"),
            ):
                choice = panel.get_by_role("combobox", name=label)
                tab_to(page, choice)
                page.keyboard.press(selection)
                expect(choice).to_have_value(expected_index)
                expect(choice).to_be_focused()

            # The existing canvas focus still selects Meridian, and reopening
            # the browser panel must show this game-side change.
            page.keyboard.press("F8")
            expect(page.locator("#canvas")).to_be_focused()
            page.keyboard.press("Enter", delay=75)
            page.keyboard.press("F8")
            faction = panel.get_by_role("combobox", name="Faction")
            expect(faction).to_have_value("0")
            tab_to(page, faction)
            page.keyboard.press("End")
            expect(faction).to_have_value("1")

            seed = panel.get_by_role("textbox", name="Optional seed")
            tab_to(page, seed)
            page.keyboard.type("invalid")
            activate(page, panel.get_by_role("button", name="Start skirmish"))
            expect(panel.get_by_role("status")).to_have_text("Enter a whole number for the seed.")
            expect(seed).to_be_focused()
            page.keyboard.press("Control+a")
            page.keyboard.type("315")
            with expect_marker("IRON_FRONT_BATTLEFIELD_READY=Frozen Relay difficulty=Hard seed=315"):
                with expect_marker("IRON_FRONT_BATTLEFIELD_FACTION=forge"):
                    activate(page, panel.get_by_role("button", name="Start skirmish"))
            expect(heading).to_have_text("Frozen Relay")
            expect(heading).to_be_focused()

            with expect_marker("IRON_FRONT_MATCH_PAUSED=true"):
                activate(page, panel.get_by_role("button", name="Pause match"))
            expect(heading).to_have_text("Match paused")
            expect(heading).to_be_focused()
            with expect_marker("IRON_FRONT_MATCH_PAUSED=false"):
                activate(page, panel.get_by_role("button", name="Resume match"))
            expect(heading).to_have_text("Frozen Relay")
            activate(page, close)
            expect(page.locator("#canvas")).to_be_focused()
            expect(panel).to_be_hidden()
            with expect_marker("IRON_FRONT_MATCH_PAUSED=true"):
                page.keyboard.press("Escape")
            page.keyboard.press("F8")
            expect(heading).to_have_text("Match paused")
            activate(page, panel.get_by_role("button", name="Return to operations"))
            expect(heading).to_have_text("Leave this match?")
            activate(page, panel.get_by_role("button", name="Cancel"))
            expect(heading).to_have_text("Match paused")
            activate(page, panel.get_by_role("button", name="Return to operations"))
            with expect_marker("IRON_FRONT_CONSOLE_SCREEN=Operations"):
                activate(page, panel.get_by_role("button", name="Confirm"))
            expect(heading).to_have_text("Operations")
            activate(page, panel.get_by_role("button", name="Field training"))
            expect(heading).to_have_text("Field training")
            with expect_marker("IRON_FRONT_TRAINING_READY"):
                activate(page, panel.get_by_role("button", name="Start training"))
            expect(panel.get_by_role("status")).to_have_text(re.compile("game canvas"))
            page.set_viewport_size({"width": 320, "height": 400})
            bounds = panel.bounding_box()
            assert bounds and bounds["x"] >= 0 and bounds["x"] + bounds["width"] <= 320
            assert bounds["y"] >= 0 and bounds["y"] + bounds["height"] <= 400
            assert not errors, errors
        except Exception:
            print("Final controls snapshot:")
            print(page.locator("body").aria_snapshot())
            raise
        print(f"IRON_FRONT_BROWSER_CONTROLS=PASS in Chromium {browser.version}")
        browser.close()


if __name__ == "__main__":
    main()
