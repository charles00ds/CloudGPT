# IRON FRONT desktop release QA

Use one [evidence record](desktop-result.template.json) for each installed browser and device combination. Record the product and exact build shown by its **About** screen. In particular, verify Google Chrome, Microsoft Edge, Mozilla Firefox and macOS Safari on their actual desktop executables. A Chromium headless shell or Linux WebKit run can diagnose a problem, but cannot establish Chrome, Edge or Safari desktop coverage.

## Serve the exact candidate

Keep `IRON_FRONT_v0.1.0-rc.1_Web_QA.zip` untouched. Its SHA-256 is `87ad528f643e1683f9c411cb4c1abbd1aa643c8629b91b8e4794daec2864b078`. Its `release.json` must identify `v0.1.0-rc.1` and source `44dacf3884f40a0e8887dee0e69ecfa4152a2b2b`. The release packager may produce different bytes on a fresh Godot export.

On macOS or Linux, run these commands from the repository root, replacing the archive path as needed:

```sh
qa_zip=/absolute/path/to/IRON_FRONT_v0.1.0-rc.1_Web_QA.zip
desktop_qa=$(mktemp -d)
printf '%s  %s\n' 87ad528f643e1683f9c411cb4c1abbd1aa643c8629b91b8e4794daec2864b078 "$qa_zip" | shasum -a 256 -c -
python3 -m zipfile -e "$qa_zip" "$desktop_qa/candidate"
(cd "$desktop_qa/candidate" && shasum -a 256 -c SHA256SUMS)
python3 web/serve/preview.py "$desktop_qa/candidate" --port 8060 --cert /path/to/localhost.crt --key /path/to/localhost.key
```

On Windows, use `Get-FileHash -Algorithm SHA256 -LiteralPath $archive` in PowerShell for the ZIP and each entry in the extracted `SHA256SUMS`. Use `py -3 -m zipfile -e` and `py -3 web/serve/preview.py` in place of the Python commands above. Use a certificate trusted by the target browser for `127.0.0.1`, and keep its private key outside the exported directory. The [packaging guide](../release/packaging.md#verify-the-package) shows loopback certificate generation. Open `https://127.0.0.1:8060/` in the actual target browser.

## Check the game

- Confirm a playable canvas, scanner animation and real input. In the Network panel, confirm `index.wasm` succeeds with `Content-Type: application/wasm`. Note browser or script errors, including unsupported WebGL and failed resource loads.
- Complete field training, continue through results, start a skirmish, and return to Operations. Use the keyboard for the primary browser controls, including faction, map, difficulty, pause and resume. Check visible focus, canvas focus restoration, and a narrow browser viewport. See the [accessibility guide](../release/accessibility.md).
- Use skirmish seed `62417` for the repeatable matrix. Test Meridian and Forge on Dustline Basin and Frozen Relay at Easy, Normal and Hard. Record each tested combination, confirm the reported map/difficulty/faction, select a harvester and issue a right-click harvest order. Exercise a full Dustline match through construction, training, combat, result and rematch.
- Check refunds, power and tech prerequisites, starting fog, navigation, AI recovery and match results. Include focus/tab switching, fullscreen, audio, reload persistence and storage denial when available, and retry after a failed load. Record any scope you could not cover instead of inferring a pass from another browser.

Use `pass`, `fail`, `skipped` or `unrun` for each check. For `gameplay.skirmishes`, record one object per combination with `faction`, `battlefield`, `difficulty`, `seed`, `result` and `notes`.

## Collect the 720p integrated-GPU baseline

Use a confirmed integrated GPU and a **1280 × 720 game viewport** with browser zoom at 100%. Record the actual browser version, OS, CPU and GPU model, device-pixel ratio, game quality and resolution scale. Use `integrated`, `discrete`, `software` or `unknown` for `gpu_mode` and record the GPU confirmation source. Chromium-based browsers can expose the active renderer and acceleration in `chrome://gpu` or `edge://gpu`. On macOS, corroborate the WebGL renderer and selected GPU with the browser Web Inspector and system graphics information. A missing or masked renderer is unknown, and a renderer with no software warning still does not prove that the integrated GPU was selected. Do not force a software backend for this baseline.

The 200-unit stress fixture is a **separate export** of the same source. It is not shipped in the candidate ZIP. From a checkout containing the pinned source and the QA scripts, run:

```sh
bash tests/performance/export_stress.sh 44dacf3884f40a0e8887dee0e69ecfa4152a2b2b "$desktop_qa/stress"
python3 web/serve/preview.py "$desktop_qa/stress" --port 8061 --cert /path/to/localhost.crt --key /path/to/localhost.key
```

The fixture exporter runs with Bash, Git, and the pinned Godot editor and Web template. If the target desktop does not have that toolchain, export the separate fixture on a build host, copy its complete output directory, and serve it from the target. Keep it on a different port from the candidate. Use `https://127.0.0.1:8061/?quality=1` for the Medium preset. Confirm `IRON_FRONT_STRESS_READY units=200` and save the first and last `IRON_FRONT_STRESS_SAMPLE` console records, including their unit count and tick.

On the running fixture page, paste [the frame sampler](../../tests/performance/desktop_frame_sample.js) into the browser developer console and run `captureIronFrontDesktopFrames("stress", 1800)`. Keep the tab visible, the viewport unchanged and the game running. Save the emitted object in the record’s `stress.frame_sample` field. On the actual candidate, start a normal skirmish and repeat with `captureIronFrontDesktopFrames("candidate", 1800)` for a separate live-match soak. Enter `1` instead of `1800` only for a setup check. The sampler reports browser animation-frame timing. Stay in the active match or record its outcome and any restarts. Use the built-in console in installed Safari as well as Chrome, Edge and Firefox. WebDriver or Playwright Safari results are not assumed by this procedure.

Record memory using an available OS or browser diagnostic, with bytes, included processes, timing and metric. If accessible, capture the browser, renderer and GPU process memory on a clean browser session, and distinguish device or browser process metrics from JS heap and Godot allocator totals. A JS heap reading alone cannot verify the 512 MB budget. Compare the real fixture measurements against the 30 FPS and 512 MB targets, and include the 30-minute live match result. Use `null` for unavailable measurements. Keep evidence separate for candidate gameplay, fixture performance and verified production hosting.

Save each completed JSON record and its supporting logs with the outstanding desktop and integrated-GPU verification in AgentHub task #23. Credentials, machine serial numbers and user data do not belong in QA evidence.
