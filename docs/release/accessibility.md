# Browser accessibility controls

Open **Browser controls (F8)** from a menu, or press **F8** on the game canvas. The
browser panel announces the current screen and provides native buttons, labeled
selectors, and the optional skirmish seed field. Tab through the controls and
press Enter or Space to activate a button. Use the native selector keys to
choose a faction, battlefield, or difficulty.

The panel invokes the same Godot controls as the canvas. It reflects current
choices, disabled actions, confirmations, seed validation, and results. Screen
transitions move focus to the new heading while using the panel. **Return focus
to game canvas** or **F8** restores canvas input. During live play, the launcher
appears on keyboard focus so it does not cover the battlefield.

The semantic controls cover entry, configuration, training entry, pause and
confirmation, and results. Unit selection, spatial orders, the tactical HUD,
and individual graphics, audio, or keybinding settings still use the Godot
canvas. Full screen-reader playability and coverage across browser and
assistive technology combinations remain unverified.

## Verify the exported build

Run these against the actual HTTPS Web export served as described in the
[toolchain setup](../toolchain.md). Add `--self-signed` for the local preview
certificate and `--chromium PATH` when using an installed Chromium executable.

```sh
python3 tests/ui/browser_controls.py https://localhost:8060/
python3 tests/tutorial/browser_training.py https://localhost:8060/ --semantic-results
```

The first script checks browser accessibility roles, keyboard focus, native and
browser choice synchronization, seed validation, skirmish setup, pause/resume,
and confirmation. The second plays the training mission through the canvas and
uses the semantic results controls to continue to skirmish.
