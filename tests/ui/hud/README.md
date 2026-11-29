# Match HUD verification

The skirmish HUD uses the live simulation for its economy, map, selection, work queue, and rally points. A construction option arms placement; training queues a unit. The tactical map can be focused with Tab and panned with the arrow keys. A highlighted event can move the camera to its sector. Controls pauses the match while its settings are open.

Run the headless HUD test and the console, economy, simulation, skirmish, roster, and map regression suites from the project root. The HUD test uses an intentionally unavailable test storage path so the player's settings remain untouched.

```sh
godot --headless --path . --script tests/ui/hud/check_hud.gd
```

Export the Godot Web preset and serve it over HTTPS as shown in [the toolchain notes](../../../docs/toolchain.md). Then run these checks, using `--self-signed` for a loopback certificate.

```sh
python tests/ui/hud/browser_hud_smoke.py https://127.0.0.1:8060/ --self-signed
python web/smoke/dustline_match.py https://127.0.0.1:8060/ --self-signed
```

The short browser smoke covers real selection, contextual order arming, remapping, map clicks, resize, and return from another tab. The Dustline playthrough checks harvesting, construction, training, combat, and restarting. Chrome/Chromium can be selected with `--chromium`.
