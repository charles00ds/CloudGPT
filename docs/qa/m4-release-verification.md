# IRON FRONT M4 release verification

**Release sign-off remains pending.** Both browser fixes passed an independent recheck on November 29, 2026, at integrated commit `44dacf3884f40a0e8887dee0e69ecfa4152a2b2b`.

## Integrated candidate recheck

Godot 4.7.2 imported and booted the candidate, passed the native settings suite and exported the production Web build. Loopback HTTPS served the WebAssembly binary as `application/wasm`. Chrome for Testing 151.0.7922.34 headless shell with software rendering passed these checks.

- The checked-in settings fixture exported against the production shell, saved an IndexedDB record, reloaded persisted settings, and retained session settings when storage was denied.
- The browser accessibility suite verified named controls, keyboard focus, synchronized faction and map choices, seed validation, skirmish launch, pause and resume, confirmation controls, training entry, and narrow layout.
- The semantic training check completed field training, moved through the browser results controls to skirmish, and returned to Operations. The original scanner and canvas keyboard smoke also passed.

The Linux executor exposed no GPU device nodes, and its Unix stream socket probe failed with `EPERM`, matching the earlier desktop Chrome and Edge launch restriction. A supported desktop Safari target was unavailable. The 720p integrated-GPU performance and memory targets, full desktop Chrome and Edge, and desktop Safari still require verification. The earlier software-rendered soak is recorded below.

## Verified downloadable candidate

Packaged version `v0.1.0-rc.1` from the exact integrated source commit `44dacf3884f40a0e8887dee0e69ecfa4152a2b2b` with Godot 4.7.2 and the matching single-threaded Web template. The 12,095,752-byte archive has SHA-256 `87ad528f643e1683f9c411cb4c1abbd1aa643c8629b91b8e4794daec2864b078`. The detached archive digest, ZIP integrity, extracted file digests, and embedded source metadata all verified.

The extracted archive passed the original scanner and keyboard smoke, the semantic browser control suite, and the full field training journey through results, skirmish setup and return to Operations. A full Dustline Basin match also passed harvesting, construction, training, attack, defeat and rematch. Chrome for Testing 151.0.7922.34 headless shell ran these checks against loopback HTTPS and received `application/wasm`. Preserve this exact tested ZIP. A fresh Godot export of the same source can produce different package bytes.

A further recheck of this same ZIP passed all 12 faction, battlefield, and difficulty combinations over loopback HTTPS in Chrome for Testing 151.0.7922.34 headless shell. Each case used seed 62417, confirmed the reported faction and battlefield configuration, selected a harvester, and issued a real right-click harvest order. No page or console errors were reported by the matrix.

Mozilla Firefox 147.0.3 reached the exact archive’s HTTPS page in supported headless mode but exposed no WebGL 2 context. The game displayed its unsupported-browser message and Retry loading button. A headed check could not start because the executor denied the X.Org local and Unix listener sockets. This does not change the prior-candidate desktop Firefox evidence or establish Firefox gameplay on the exact release ZIP. Desktop Chrome, Edge, and Safari gameplay and the 720p integrated-GPU baseline remain unverified.

This artifact is a QA candidate. The remaining target desktop browser and hardware measurements are pending, and no production host was published. See the [packaging guide](../release/packaging.md) for checksum and local serving commands.

## Prior candidate coverage

The exported build was tested at `88e91862cba7feaeeab94f732f814f37746186d3` on November 29, 2026. The QA host ran Linux x86-64 on an AMD EPYC 9V74 with 9 logical processors and 9.73 GiB of reported memory. The host exposed no DRM GPU device. Browser rendering used software.

## Desktop-browser coverage

| Target | Verified result |
| --- | --- |
| Google Chrome for Testing 151.0.7922.34, headless shell, Linux | Exported HTTPS build loaded with WebAssembly MIME and rendered a playable canvas. The 12-case faction, map, and difficulty matrix passed setup, unit selection, and a harvest order in every case. Browser HUD, training, fog, recovery, and a full Dustline match and rematch passed. |
| Google Chrome for Testing 158.0.8127.88, headless shell, Linux | Ran the repository Web gate with the matching pinned Godot export. Verified the WebAssembly MIME type, playable canvas, animated scanner, and scanner keyboard controls. |
| Google Chrome for Testing 151.0.7922.34, full desktop executable, Linux | Headless and headed Xorg launches exited before navigation with `process_singleton_posix.cc: socket() failed: Operation not permitted` in the cloud sandbox. Full desktop UI coverage is unavailable here. |
| Microsoft Edge 158.0.4370.45, Linux | Both headless and headed Xorg launches exited before navigation with the same POSIX singleton socket error. Edge gameplay remains unverified. |
| Mozilla Firefox 147.0.3 and 161.0, Linux | Actual Firefox rendered the exported HTTPS game with WebGL 2 under a dummy Xorg display and Mesa software GL. Keyboard input activated the scanner, launched Dustline Basin, and allowed the window to resize in the match. Stock headless Firefox on this host reported WebGL 2 unavailable. |
| Safari, macOS | No macOS or Safari device was available. |

Chrome software-rendered browser tests covered the Meridian and Forge factions on Dustline Basin and Frozen Relay at Easy, Normal, and Hard using seed `62417`. Each case validated the game-reported faction, map, and difficulty before selecting a harvester and issuing a real right-click harvest order. The separate fog smoke confirmed that the enemy headquarters was hidden at the start for either faction.

## Rules, controls, and recovery

- Godot 4.7.2 imported and booted the project, exported the Web release, and passed all 12 native regression scripts. The suites covered fixed-step commands and navigation, economy and atomic refunds, tech prerequisites, reduced-power production and defenses, fog and roster differences, both faction victories, defeat and simultaneous draw, map connectivity, AI harvest rerouting and replacement, settings, focus, HUD, and training.
- Chromium verified the remappable HUD, keyboard input after an intervening tab lost focus, resize, and a complete six-objective tutorial with audio after input. The browser Fullscreen API entered and exited from a trusted canvas click. Keyboard scanner input worked while fullscreen, and the canvas tracked 950 × 540, 1152 × 648, and 1920 × 1080 viewport changes. On the actual production export, changing attack-move to J persisted through an IndexedDB reload. Denying IndexedDB still allowed the game to launch and use a new shortcut for the session.
- The canvas has the accessible name “IRON FRONT game.” After the game starts, Chromium's `Accessibility.getFullAXTree` exposes the canvas and its fallback message about unsupported browsers, while omitting the in-game control labels. Keyboard and visual checks passed, but this run did not establish screen-reader access to canvas controls.
- The default console theme’s text on its elevated surface measured 13.25:1, muted text on its surface 8.80:1, primary action text 10.94:1, and the focus accent against the elevated surface 9.21:1. These are source color pairs and do not replace a full accessibility audit.
- HTTPS browser recovery passed a real WebGL context loss and reload, tab visibility callbacks, and an initial blocked resource followed by a keyboard-accessible retry. The loopback server sent `application/wasm` and gzip. The build’s four primary files totaled 12,030,603 bytes compressed (41,768,887 bytes uncompressed).
- The slow-network recovery test first reached a playable screen in 5.63 seconds at 25 Mbps and 30 ms simulated latency. Dustline was ready at 7.14 seconds elapsed after the test lifted throttling on the playable screen. Production-host timing and response headers remain deployment checks.

## Reproducible settings smoke defect

With the pinned Godot templates installed, running `python tests/settings/browser_settings_smoke.py` on the tested commit exits while exporting the fixture with `Could not read HTML shell: "res://web/runtime/shell.html"`. The fixture copies `export_presets.cfg` but omits the custom shell requested by that preset. A temporary diagnostic copy that also copied `web/runtime/shell.html` passed real IndexedDB save/reload and the session fallback with storage denied. The checked-in entry point remained broken at that commit.

## Extended runs and remaining gates

Both extended checks used Chromium 151.0.7922.34 at 1280 × 720 with SwiftShader. The fixture kept 200 unit objects and two structures in the exported Dustline scene at Medium and disabled AI orders to keep the count steady. The production pass left AI enabled and had no scripted player input apart from starting the match and restarting after a result. The fixture and production session overlapped, so the frame times describe this software QA environment.

| Run | Duration | Frames | Average FPS | Median | p95 | p99 | Browser, renderer, and software GPU PSS |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 200-unit stress fixture | 1800.56 s | 7,982 | 4.43 | 233.30 ms | 350.00 ms | 433.40 ms | 495.5 MB at the final sample |
| Production Dustline against the AI | 1800.14 s | 21,652 | 12.03 | 83.30 ms | 133.40 ms | 183.30 ms | 501.9–622.3 MB across 30 roughly minute-spaced samples, median 535.4 MB, final 587.0 MB |

The stress fixture held all 200 units, advanced from tick 5 to 20,763, and peaked at 259 draw calls. The player returned to a playable Dustline match after 7 observed result screens over the production session. Both completed without browser page errors or application script errors in the harnesses.

Release sign-off still needs 720p target-hardware measurements for the 200-unit scene against the 30 FPS and 512 MB budgets, plus desktop Chrome, Edge, and Safari coverage where unavailable here. The software-rendered FPS and process PSS do not verify the integrated-GPU targets.

## Reproduce

AgentHub task #23 tracks the remaining target-device evidence. Use the [desktop release procedure](desktop-release-run.md) and its JSON result record. It keeps exact candidate gameplay separate from the same-source 200-unit stress export, and records the browser, graphics mode and measured viewport with each sample.

Install the pinned Godot 4.7.2 Web templates and Playwright described in [the toolchain guide](../toolchain.md). Run `bash web/ci/check-web.sh` with `CHROMIUM_BIN` pointing at the browser executable, then serve the exact production export with the HTTPS preview. The focused browser suites are `tests/maps/integration/browser_skirmish.py`, `tests/factions/browser_roster_smoke.py`, `tests/ui/hud/browser_hud_smoke.py`, `tests/tutorial/browser_training.py`, `tests/performance/browser_resilience.py`, and `web/smoke/dustline_match.py`. Pass the HTTPS preview URL and `--self-signed` to each. The 12-case matrix extends the six stock map/difficulty cases by selecting Forge as the alternate faction on the first setup option and requiring the corresponding `IRON_FRONT_BATTLEFIELD_FACTION` marker.

The pinned fixture and frame-time commands are in [the performance guide](../performance.md). Use `--seconds 1800` for the fixture soak.
