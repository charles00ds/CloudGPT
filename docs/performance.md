# IRON FRONT browser performance and recovery

The production Web export uses Godot 4.7.2 Compatibility with a single-threaded WebAssembly build. Match settings default to Medium at 85% 3D resolution, with shadows off. Low uses 67% without shadows and High uses 100% with shadows. The settings screen also offers independent resolution and shadow controls. The interface stays at the selected UI scale regardless of the 3D setting.

Repeated battlefield units share mesh batches from the original faction GLBs. Selection transforms and fog-of-war membership remain per unit. Static-terrain visibility rays are cached with a 384-origin limit, and the fog texture rewrites only cells whose visibility changed since its last update.

The Web shell shows loading progress, offers a reload after a failed download, and explains that WebGL recovery restarts the current match. Changing tabs suspends the simulation and battlefield audio, drops held input and clears remaining simulation time so the match resumes without a catch-up burst. Manual pause continues to apply when the page becomes visible again.

## Measured results

The 1280 × 720 smoke used Google Chrome for Testing 151.0.7922.34 with SwiftShader on a Linux workspace reporting an AMD EPYC 9V74 and approximately 9.7 GiB of RAM. It had no exposed GPU. The short stress fixture uses the exported Dustline match, the actual field models, both headquarters and 200 simultaneous unit objects. Perimeter units shuttle and the normal visibility and fixed-tick systems run. AI orders are disabled to hold the unit count stable.

| Build or preset | Sample | Average FPS | Median frame | p95 frame | Peak draw calls | Peak primitives |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Before batching, native 3D | 12 s | 8.94 | 116.6 ms | 133.4 ms | 1,171 | 124,110 |
| After, Medium | 10 s | 9.45 | 100.0 ms | 133.3 ms | 259 | 76,292 |
| After, Low | 10 s | 10.79 | 100.0 ms | 116.6 ms | 259 | 76,292 |
| After, High | 10 s | 4.94 | 200.0 ms | 233.3 ms | 356 | 140,676 |

Peak draw calls fell by 78% at Medium in this fixture. The software renderer fell short of the 30 FPS target. Verification against the intended 720p integrated-GPU baseline and the 30-minute live-match soak remains a release QA requirement. A separate 12-second Medium run reported 12.9 MB of JS heap and one post-run Linux proportional-set-size snapshot of 49.5 MB for the browser, 264.1 MB for the renderer and 239.7 MB for the software GPU process. Those three roles totaled 553.3 MB in the software environment. This includes Chrome overhead and is not a complete application-memory measurement on the target device. The 512 MB target is unverified.

The production export served from a loopback HTTPS gzip server reached the first playable screen in 4.96 s and loaded the selected Dustline match at 5.81 s under Chromium's 25 Mbps and 30 ms profile (the test lifts throttling after the first playable screen). HTML, JS, WASM and PCK together occupied about 12.03 MB of gzip-encoded response bodies, compared with 41.77 MB uncompressed. The target is 35 MB compressed. Verify the actual HTTPS host serves compressed content and the correct WebAssembly MIME type before using these numbers for release.

## Reproduce

Use the pinned Godot export template and Playwright Chromium from the toolchain documentation. The first command exports the fixture from a specific commit into a disposable directory. The fixture does not ship in the production export.

```sh
bash tests/performance/export_stress.sh HEAD /tmp/iron-front-stress
python3 web/serve/preview.py /tmp/iron-front-stress --cert /path/to/cert.pem --key /path/to/key.pem
python3 tests/performance/browser_profile.py 'https://127.0.0.1:8060/?quality=1' --seconds 12
```

Use quality 0 for Low, 1 for Medium or 2 for High. Use `--seconds 1800` for an extended fixture run and separately soak a live match for release. Record the browser, device, graphics backend and whether hardware acceleration was active. The profile prints frame percentiles, draw calls, tick progression and memory readings available to the runner.

For production-load measurements, export the regular Web build, create gzip siblings for `index.html`, `index.js`, `index.wasm` and `index.pck`, then serve it with the same TLS flags and `--precompressed`. Run `tests/performance/browser_resilience.py` against that HTTPS URL with `--self-signed` for a loopback certificate. The script exercises failed-pack retry, the visibility listener through a controlled browser event, real WebGL context loss when the browser supports its extension, and recovery reload.

## Faction checks

The deterministic faction checks train and use Meridian Pulse Artillery and Forge Siege Crawler against the same two objectives. Both reached victory. The Chromium playtest launches each faction on Dustline with hostile headquarters under fog. The separate seeded browser matrix starts both maps on Easy, Normal and Hard and issues a harvest order. These are scenario checks. The sample cannot establish a win-rate balance across player skill or tactics, so this change preserves the approved roster values.
