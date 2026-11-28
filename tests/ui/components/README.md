# Command-console UI verification

From the relay foundation, choose **Command console** to open Operations, then
**UI gallery** to inspect the reusable controls. The original relay action
remains available from both scenes.

- Gold outline shows keyboard focus. Cyan tab chrome and button state show the
  selected category. Warnings and alerts include a written title and detail.
- The tactical-map diamond shows a friendly contact or surveyed Flux deposit.
  A square shows an opposing contact. Captions identify each contact without
  relying on faction colors.
- The theme exposes normal, hover, pressed, focused and disabled states. The
  gallery includes a tooltip, modal confirmation, alert, unit card and cancellable queue.
- Interface scale and reduced motion apply during the current console session.

## Integration hooks

Instance `res://scenes/menu/shell.tscn` and connect `start_requested(configuration)`
before enabling start with `set_match_available(true)`. The start payload contains
`faction`, `map`, `difficulty` and a nullable integer `seed`. The training flow
emits `{"tutorial": true}` once `tutorial_ready` is enabled. The consumer advances
from the loading screen when its game scene is ready.

Call `show_pause()` to display the pause screen. Connect `resume_requested`,
`restart_requested` and `exit_match_requested` to the host scene. Call
`show_results(result)` with optional `headline`, `summary`, `duration`, `units_lost`,
`resources_collected` and `buildings_destroyed` values.

## Checks

```sh
godot --headless --path . --script tests/ui/components/check_console.gd
python3 tests/ui/components/check_browser.py https://127.0.0.1:8060/ --self-signed --screenshots /tmp/iron-ui
```

Run the browser check against an exported build served using the foundation
HTTPS procedure. Chromium can be provided with `--chromium /path/to/chromium`.
The test covers Operations and the gallery at 1280×720, 1366×768, 1920×1080
and 2560×1080. The headless suite measures text contrast in the authored theme
and checks screen contracts, settings, focus and component interactions.
