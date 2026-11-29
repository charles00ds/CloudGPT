# IRON FRONT settings service

Use one `IronFrontSettings` instance in the shell and pass the same instance to the match and remapping UI. Task #9 owns that integration.

```gdscript
var settings := IronFrontSettings.new()
var load_result := settings.load_settings()
settings.reduced_motion = true
var problem := settings.set_shortcut(
	IronFrontSettings.Shortcuts.HOLD_POSITION,
	[IronFrontSettings.Shortcuts.chord(KEY_J)]
)
if problem.is_empty():
	var save_result := settings.save_settings()
```

The typed preferences are `ui_scale` (85, 100, or 115), `reduced_motion`, and `edge_scroll`. The default values are 100, false, and true. Call `restore_defaults()` for an in-memory reset and `save_settings()` to persist it.

Use `shortcut_actions()` and `Shortcuts.label(action)` to build remapping rows, `shortcut_bindings(action)` for their current chords, and `Shortcuts.describe(chord)` for display labels. `set_shortcut()` takes all chords for one action and returns an empty string on success or a displayable validation message. Chords use physical Godot key codes and exact modifier matches. For captured key events, use `Shortcuts.from_event(event)`.

Call `matches_shortcut()` with `Context.MATCH` during match input and `Context.MATCH_SELECTION` while units are selected. A and S trigger attack-move and stop with a selection and pan the camera without one. The arrow keys still pan when a selection exists. Use `Context.UI` while a menu or focused control owns the keyboard and `Context.TEXT_ENTRY` while typing. The match should clear held inputs on focus loss and handle press, release, and repeat as appropriate. Escape, Tab, and Enter are held for built-in controls. Space jumps to the latest alert in gameplay and remains available to UI controls when they have focus.

On Web, assign control groups with Shift+1–9 and recall them with 1–9. The native game uses Ctrl+1–9 for assignment. Desktop browsers use Ctrl+1–9 for tab switching, so the Web remapper rejects Ctrl, Alt, or Meta chords and browser or system function keys.

The service writes a versioned settings document to `user://iron-front-settings.json`. It accepts unversioned preference fields, retains known valid values in a partially malformed document, restores safe defaults when needed, and preserves files from newer schema versions. The Web backend depends on the browser's IndexedDB support. If storage is unavailable or saving returns an error, keep using the in-memory values for the current session.

Run the isolated tests from the repository root.

```sh
godot --headless --path . --script tests/settings/settings_test.gd
```

With the matching Godot Web templates, OpenSSL, and Playwright Chromium installed, run the browser round-trip and storage-unavailable checks.

```sh
python tests/settings/browser_settings_smoke.py
```

Set `CHROMIUM_BIN` to use a system Chromium executable. The smoke test exports an isolated scene with the production Web preset and HTML shell, serves it over loopback HTTPS, waits for the settings file to reach IndexedDB, and reloads the scene in the same browser session. A separate browser context denies IndexedDB to verify the session-only fallback.
