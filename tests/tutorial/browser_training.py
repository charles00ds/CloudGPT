"""Finish field training and return from a skirmish in the exported game."""

import argparse
from math import hypot
from pathlib import Path

from playwright.sync_api import expect as check, sync_playwright


VIEWPORT = {"width": 1152, "height": 648}


def ground(cell):
    """Project a training cell through the starting Dustline camera."""
    x, z = cell[0] + 28, cell[1]
    horizontal = hypot(11, 13)
    distance = hypot(horizontal, 15)
    scale = VIEWPORT["height"] / 24
    return (
        VIEWPORT["width"] / 2 + scale * (13 * x - 11 * z) / horizontal,
        VIEWPORT["height"] / 2 + scale * 15 * (11 * x + 13 * z) / (horizontal * distance),
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--self-signed", action="store_true")
    parser.add_argument("--screenshots", type=Path)
    parser.add_argument("--semantic-results", action="store_true")
    args = parser.parse_args()

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        page = browser.new_page(viewport=VIEWPORT, ignore_https_errors=args.self_signed)
        page.add_init_script("""
            const nativeConnect = AudioNode.prototype.connect;
            const analysers = new Map();
            AudioNode.prototype.connect = function(destination, ...args) {
                const result = nativeConnect.call(this, destination, ...args);
                if (destination instanceof AudioDestinationNode) {
                    const context = destination.context;
                    if (!analysers.has(context)) analysers.set(context, context.createAnalyser());
                    nativeConnect.call(this, analysers.get(context));
                }
                return result;
            };
            window.signalPeak = () => Math.max(0, ...Array.from(analysers.values(), analyser => {
                const data = new Float32Array(analyser.fftSize);
                analyser.getFloatTimeDomainData(data);
                return Math.max(...data.map(Math.abs));
            }));
        """)
        errors, trace = [], []
        page.on("pageerror", lambda error: errors.append(str(error)))

        def capture(event):
            if event.type == "error":
                errors.append(event.text)
            if event.text.startswith("IRON_FRONT_"):
                trace.append(event.text)

        page.on("console", capture)

        def expect(value, timeout=12_000):
            return page.expect_console_message(lambda event: value in event.text, timeout=timeout)

        def save(name):
            if args.screenshots:
                args.screenshots.mkdir(parents=True, exist_ok=True)
                page.screenshot(path=args.screenshots / (name + ".png"))

        try:
            with expect("IRON_FRONT_FOUNDATION_READY", 65_000):
                assert page.goto(args.url).ok
            assert page.evaluate("signalPeak()") == 0, "Audio played before a deliberate gesture"
            with expect("IRON_FRONT_CONSOLE_SCREEN=Operations"):
                page.mouse.click(1041, 608)  # Command console
            page.mouse.click(904, 45)  # Tutorial
            with expect("IRON_FRONT_TRAINING_READY"):
                page.keyboard.press("Enter")
            page.wait_for_function("signalPeak() > 0.002", timeout=5_000)
            save("training")

            with expect("IRON_FRONT_MATCH_PAUSED=true"):
                page.keyboard.press("Escape")
            with expect("IRON_FRONT_MATCH_PAUSED=false"):
                page.keyboard.press("Escape")

            with expect("IRON_FRONT_TRAINING_STEP=MOVE"):
                page.mouse.click(*ground((-28, 2)))
            with expect("IRON_FRONT_TRAINING_STEP=BUILD"):
                page.mouse.click(*ground((-25, 1)), button="right")
            with expect("IRON_FRONT_TRAINING_STEP=HARVEST", 45_000):
                with expect("IRON_FRONT_ARENA_ORDER=Build queued"):
                    page.mouse.click(1005, 270)  # Barracks
                    page.mouse.move(*ground((-31, 1)))
                    page.mouse.click(*ground((-31, 1)))
            with expect("IRON_FRONT_TRAINING_STEP=TRAIN", 45_000):
                page.mouse.click(*ground((-29, -2)))
                page.mouse.click(*ground((-28, -5)), button="right")
            with expect("IRON_FRONT_TRAINING_STEP=COMBAT", 35_000):
                page.mouse.click(1085, 121)  # Train
                page.mouse.click(1005, 174)  # Rifle squad
            with expect("IRON_FRONT_TRAINING_COMPLETE", 45_000):
                page.mouse.move(450, 270)
                page.mouse.down()
                page.mouse.move(670, 430, steps=8)
                page.mouse.up()
                with expect("IRON_FRONT_ARENA_ATTACK_ARMED"):
                    page.keyboard.press("KeyA", delay=75)
                page.mouse.click(*ground((-20, 1)))
            save("training-complete")

            if args.semantic_results:
                page.keyboard.press("F8")
                panel = page.locator("#browser-controls")
                check(panel.get_by_role("heading", name="Training complete")).to_be_focused()
                check(panel.get_by_role("button", name="Replay training")).to_be_visible()
                check(panel.get_by_role("button", name="Return to operations")).to_be_visible()
                page.keyboard.press("Tab")
                check(panel.get_by_role("button", name="Configure skirmish")).to_be_focused()
            with expect("IRON_FRONT_CONSOLE_SCREEN=Skirmish"):
                page.keyboard.press("Enter")  # Configure skirmish
            if args.semantic_results:
                check(panel.get_by_role("heading", name="Skirmish setup")).to_be_focused()
                page.keyboard.press("F8")
            save("skirmish-setup")
            with expect("IRON_FRONT_DUSTLINE_READY"):
                page.mouse.click(575, 544)  # Start skirmish
            with expect("IRON_FRONT_MATCH_PAUSED=true"):
                page.keyboard.press("Escape")
            save("skirmish-pause")
            if args.semantic_results:
                page.keyboard.press("F8")
                check(panel.get_by_role("heading", name="Match paused")).to_be_focused()
                panel.get_by_role("button", name="Return to operations").press("Enter")
                check(panel.get_by_role("heading", name="Leave this match?")).to_be_focused()
                with expect("IRON_FRONT_CONSOLE_SCREEN=Operations"):
                    panel.get_by_role("button", name="Confirm").press("Enter")
                check(panel.get_by_role("heading", name="Operations")).to_be_focused()
            else:
                page.mouse.click(576, 389)  # Return to operations
                with expect("IRON_FRONT_CONSOLE_SCREEN=Operations"):
                    page.mouse.click(646, 381)  # Confirm
            save("returned")
            assert not errors, errors
        except Exception:
            save("failure")
            print("Training trace:", *trace[-65:], sep="\n")
            raise
        print(f"IRON_FRONT_BROWSER_TRAINING=PASS in Chromium {browser.version}")
        browser.close()


if __name__ == "__main__":
    main()
