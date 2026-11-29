"""Measure the exported 200-unit fixture over HTTPS in an actual Chromium page."""

import argparse
import json
from pathlib import Path
from statistics import median
from time import perf_counter

from playwright.sync_api import sync_playwright

FRAME_SAMPLE = """
duration => new Promise(resolve => {
    const frames = [];
    let start, previous;
    function frame(now) {
        start ??= now;
        if (previous !== undefined) frames.push(now - previous);
        previous = now;
        if (now - start < duration) requestAnimationFrame(frame);
        else resolve(frames);
    }
    requestAnimationFrame(frame);
})
"""


def percentile(values, fraction):
    return sorted(values)[min(len(values) - 1, round((len(values) - 1) * fraction))]


def browser_memory_snapshot(browser):
    session = browser.new_browser_cdp_session()
    processes = session.send("SystemInfo.getProcessInfo")["processInfo"]
    result = {}
    for process in processes:
        pid, role = process["id"], process["type"]
        if role not in {"browser", "renderer", "GPU"}:
            continue
        try:
            memory = Path(f"/proc/{pid}/smaps_rollup").read_text()
            pss = next(int(line.split()[1]) for line in memory.splitlines() if line.startswith("Pss:"))
        except (OSError, StopIteration):
            result[role] = None
            continue
        if role not in result or result[role] is not None:
            result[role] = result.get(role, 0) + pss * 1024
    session.detach()
    return result


def metrics(browser, page, arguments):
    session = page.context.new_cdp_session(page)
    session.send("Network.enable")
    session.send("Network.setCacheDisabled", {"cacheDisabled": True})
    if arguments.mbps:
        session.send("Network.emulateNetworkConditions", {
            "offline": False, "latency": 30,
            "downloadThroughput": arguments.mbps * 1_000_000 / 8,
            "uploadThroughput": arguments.mbps * 1_000_000 / 8,
        })
    console = []
    errors = []
    page.on("console", lambda event: console.append(event.text))
    page.on("pageerror", lambda event: errors.append(str(event)))

    started = perf_counter()
    with page.expect_console_message(lambda e: "IRON_FRONT_STRESS_READY" in e.text, timeout=120_000) as ready:
        response = page.goto(arguments.url, wait_until="domcontentloaded")
        assert response and response.ok, f"Navigation failed: {response}"
    assert "units=200" in ready.value.text, ready.value.text
    load_seconds = perf_counter() - started
    session.send("Network.emulateNetworkConditions", {
        "offline": False, "latency": 0, "downloadThroughput": -1, "uploadThroughput": -1,
    })
    page.wait_for_timeout(2_000)
    elapsed = perf_counter()
    frames = page.evaluate(FRAME_SAMPLE, arguments.seconds * 1_000)
    duration = perf_counter() - elapsed
    entity_samples = [
        json.loads(line.split("IRON_FRONT_STRESS_SAMPLE ", 1)[1])
        for line in console if "IRON_FRONT_STRESS_SAMPLE " in line
    ]
    assert frames and len(entity_samples) >= 2, "Stress fixture did not produce frame/tick samples."
    assert {sample["units"] for sample in entity_samples} == {200}, entity_samples
    assert not errors, errors
    assert not [line for line in console if "SCRIPT ERROR" in line], console[-12:]
    resources = page.evaluate("""() => performance.getEntriesByType('resource').map(entry => ({
        asset: new URL(entry.name).pathname.split('/').pop(),
        encoded_bytes: entry.encodedBodySize,
        decoded_bytes: entry.decodedBodySize
    })).filter(entry => entry.encoded_bytes > 0)""")
    session.send("Performance.enable")
    runtime_metrics = {item["name"]: item["value"] for item in session.send("Performance.getMetrics")["metrics"]}
    return {
        "ready_seconds": round(load_seconds, 3),
        "frame_count": len(frames), "wall_sample_seconds": round(duration, 3),
        "median_frame_ms": round(median(frames), 2),
        "p95_frame_ms": round(percentile(frames, .95), 2),
        "p99_frame_ms": round(percentile(frames, .99), 2),
        "sample_fps": round(len(frames) * 1000 / sum(frames), 2),
        "game_tick_sample_first": entity_samples[0]["tick"],
        "game_tick_sample_last": entity_samples[-1]["tick"],
        "peak_draw_calls": max(sample["draw_calls"] for sample in entity_samples),
        "peak_primitives": max(sample["primitives"] for sample in entity_samples),
        "median_godot_process_ms": round(median(sample["process_ms"] for sample in entity_samples), 2),
        "browser_role_pss_bytes": browser_memory_snapshot(browser),
        "peak_godot_static_bytes": max(sample["static_memory_bytes"] for sample in entity_samples),
        "js_heap_used_bytes": int(runtime_metrics["JSHeapUsedSize"]),
        "resources": resources,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("--chromium")
    parser.add_argument("--seconds", type=int, default=12)
    parser.add_argument("--mbps", type=float, default=25)
    args = parser.parse_args()
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            executable_path=args.chromium,
            args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"],
        )
        page = browser.new_page(viewport={"width": 1280, "height": 720}, ignore_https_errors=True)
        page.set_default_timeout(30_000)
        result = metrics(browser, page, args)
        print(json.dumps({"browser": browser.version, **result}, indent=2))
        browser.close()


if __name__ == "__main__":
    main()
