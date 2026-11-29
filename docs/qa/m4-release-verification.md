# IRON FRONT M4 release verification

**Status:** Release sign-off is pending. The exported build was tested at `88e91862cba7feaeeab94f732f814f37746186d3` on November 29, 2026. The QA host ran Linux x86-64 on an AMD EPYC 9V74 with 9 logical processors and 9.73 GiB of reported memory. The host exposed no DRM GPU device. Browser rendering used software.

## Desktop-browser coverage

| Target | Verified result |
| --- | --- |
| Google Chrome for Testing 151.0.7922.34, headless shell, Linux | Exported HTTPS build loaded with WebAssembly MIME and rendered a playable canvas. The 12-case faction, map, and difficulty matrix passed setup, unit selection, and a harvest order in every case. Browser HUD, training, fog, recovery, and a full Dustline match and rematch passed. |
| Google Chrome for Testing 158.0.8127.88, headless shell, Linux | Ran the repository Web gate with the matching pinned Godot export. Verified the WebAssembly MIME type, playable canvas, animated scanner, and scanner keyboard controls. |
| Google Chrome for Testing 151.0.7922.34, full desktop executable, Linux | The process exited before navigation with `process_singleton_posix.cc: socket() failed: Operation not permitted` in the cloud sandbox. Full desktop UI coverage is unavailable here. |
| Microsoft Edge 158.0.4370.45, Linux | The process exited before navigation with the same POSIX singleton socket error. Edge gameplay remains unverified. |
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

With the pinned Godot templates installed, running `python tests/settings/browser_settings_smoke.py` on the tested commit exits while exporting the fixture with `Could not read HTML shell: "res://web/runtime/shell.html"`. The fixture copies `export_presets.cfg` but omits the custom shell requested by that preset. A temporary diagnostic copy that also copied `web/runtime/shell.html` passed real IndexedDB save/reload and the session fallback with storage denied. The checked-in entry point still needs that fixture repair.

## Extended runs and remaining gates

The 30-minute browser stress fixture and a separate production Dustline session were started on the software-only host. This checkpoint records shorter functional checks while the extended runs complete. Measure the 720p 200-unit target with an integrated GPU and verify the 30 FPS and 512 MB targets on that hardware. Desktop Edge and Safari still need a target device.

## Reproduce

Install the pinned Godot 4.7.2 Web templates and Playwright described in [the toolchain guide](../toolchain.md). Run `bash web/ci/check-web.sh` with `CHROMIUM_BIN` pointing at the browser executable, then serve the exact production export with the HTTPS preview. The focused browser suites are `tests/maps/integration/browser_skirmish.py`, `tests/factions/browser_roster_smoke.py`, `tests/ui/hud/browser_hud_smoke.py`, `tests/tutorial/browser_training.py`, `tests/performance/browser_resilience.py`, and `web/smoke/dustline_match.py`. Pass the HTTPS preview URL and `--self-signed` to each. The 12-case matrix extends the six stock map/difficulty cases by selecting Forge as the alternate faction on the first setup option and requiring the corresponding `IRON_FRONT_BATTLEFIELD_FACTION` marker.

The pinned fixture and frame-time commands are in [the performance guide](../performance.md). Use `--seconds 1800` for the fixture soak.
