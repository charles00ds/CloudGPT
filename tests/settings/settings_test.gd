extends SceneTree

const Settings = preload("res://scripts/save/settings/settings_service.gd")
const Shortcuts = Settings.Shortcuts
const Storage = Settings.Storage

var _failures := 0
var _path := "user://settings-test-%d.json" % OS.get_process_id()


func _initialize() -> void:
	DirAccess.remove_absolute(_path)
	_test_round_trip()
	_test_legacy_and_invalid_documents()
	_test_graphics_presets()
	_test_shortcuts()
	_test_unavailable_storage()
	DirAccess.remove_absolute(_path)
	if _failures == 0:
		print("IRON_FRONT_SETTINGS_TESTS_PASSED")
	quit(1 if _failures else 0)


func _test_round_trip() -> void:
	var settings := _settings()
	_check(settings.load_settings() == Settings.LoadResult.DEFAULTS_MISSING, "Missing file uses defaults")
	settings.ui_scale = 115
	settings.reduced_motion = true
	settings.edge_scroll = false
	settings.apply_quality_preset(2)
	settings.render_scale = 75
	settings.shadows = false
	_check(settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_J)]).is_empty(), "Remap Hold position")
	_check(settings.save_settings() == OK, "Save settings")
	var loaded := _settings()
	_check(loaded.load_settings() == Settings.LoadResult.LOADED, "Load saved file")
	_check(loaded.ui_scale == 115 and loaded.reduced_motion and not loaded.edge_scroll, "Preferences survive a round-trip")
	_check(loaded.quality == 2 and loaded.render_scale == 75 and not loaded.shadows, "Manual graphics overrides survive reload")
	_check(loaded.shortcut_bindings(Shortcuts.HOLD_POSITION) == [Shortcuts.chord(KEY_J)], "Remap survives a round-trip")
	loaded.restore_defaults()
	_check(loaded.ui_scale == 100 and not loaded.reduced_motion and loaded.edge_scroll, "Restore preference defaults")
	_check(loaded.shortcut_bindings(Shortcuts.HOLD_POSITION) == [Shortcuts.chord(KEY_H)], "Restore shortcut defaults")
	_check(loaded.save_settings() == OK, "Save defaults over existing settings")
	_check(settings.load_settings() == Settings.LoadResult.LOADED and settings.ui_scale == 100, "Existing save is replaced")


func _test_legacy_and_invalid_documents() -> void:
	var settings := _settings()
	_write('{"ui_scale":85,"reduced_motion":true}')
	_check(settings.load_settings() == Settings.LoadResult.LOADED, "Read the legacy unversioned preferences")
	_check(settings.ui_scale == 85 and settings.reduced_motion and settings.edge_scroll, "Legacy data leaves new fields at defaults")
	_write('{"version":')
	_check(settings.load_settings() == Settings.LoadResult.DEFAULTS_INVALID, "Malformed JSON falls back to defaults")
	_check(settings.ui_scale == 100 and not settings.reduced_motion, "Invalid document discards previously loaded values")
	_write('{"version":99,"preferences":{"ui_scale":85}}')
	_check(settings.load_settings() == Settings.LoadResult.DEFAULTS_NEWER, "Recognize the newer schema")
	_check(settings.save_settings() == ERR_UNAVAILABLE, "Preserve a document from a newer version")
	_check(FileAccess.get_file_as_string(_path).contains('"version":99'), "Future settings remain untouched")
	_write('{"version":"1"}')
	_check(settings.load_settings() == Settings.LoadResult.DEFAULTS_INVALID, "Schema version must be numeric")
	_write(JSON.stringify({
		"version": 1,
		"preferences": {"ui_scale": 95, "reduced_motion": true, "edge_scroll": "false"},
		"shortcuts": {
			Shortcuts.HOLD_POSITION: [Shortcuts.chord(KEY_J)],
			Shortcuts.STOP: [Shortcuts.chord(KEY_J)],
			Shortcuts.ATTACK_MOVE: [{"keycode": KEY_K + 0.5}],
			Shortcuts.PAN_RIGHT: [Shortcuts.chord(KEY_U)],
			Shortcuts.CENTER_BASE: [Shortcuts.chord(KEY_LEFT, false, false, true)],
		},
	}))
	_check(settings.load_settings() == Settings.LoadResult.LOADED, "Recover valid settings from a partially invalid document")
	_check(settings.ui_scale == 100 and settings.reduced_motion and settings.edge_scroll, "Use safe defaults for values with invalid types or ranges")
	_check(settings.shortcut_bindings(Shortcuts.HOLD_POSITION) == [Shortcuts.chord(KEY_H)], "Restore both sides of a stored shortcut collision")
	_check(settings.shortcut_bindings(Shortcuts.STOP) == [Shortcuts.chord(KEY_S)], "Restore the other side of a stored shortcut collision")
	_check(settings.shortcut_bindings(Shortcuts.CENTER_BASE) == [Shortcuts.chord(KEY_HOME)], "Discard persisted browser shortcuts")
	_check(settings.shortcut_bindings(Shortcuts.PAN_RIGHT) == [Shortcuts.chord(KEY_U)], "Keep independent valid changes")
	_check(settings.shortcut_bindings(Shortcuts.ATTACK_MOVE) == [Shortcuts.chord(KEY_A)], "Discard fractional key codes")


func _test_graphics_presets() -> void:
	var settings := _settings()
	_check(settings.quality == 1 and settings.render_scale == 85 and not settings.shadows, "Default quality is Medium without shadows")
	settings.apply_quality_preset(0)
	_check(settings.render_scale == 67 and not settings.shadows, "Low reduces the 3D target")
	settings.apply_quality_preset(2)
	_check(settings.render_scale == 100 and settings.shadows, "High restores resolution and enables shadows")
	settings.apply_quality_preset(-1)
	_check(settings.quality == 2, "Invalid preset is ignored")


func _test_shortcuts() -> void:
	var settings := _settings()
	_check(settings.shortcut_actions().size() == 27, "List remappable keyboard actions including all groups")
	for action in settings.shortcut_actions():
		_check(settings.set_shortcut(action, settings.shortcut_bindings(action)).is_empty(), "Web default is valid for " + Shortcuts.label(action))
	var attack := _key(KEY_A)
	_check(settings.matches_shortcut(Shortcuts.PAN_LEFT, attack, Shortcuts.Context.MATCH), "A pans without a selection")
	_check(not settings.matches_shortcut(Shortcuts.ATTACK_MOVE, attack, Shortcuts.Context.MATCH), "Attack move has no target units")
	_check(settings.matches_shortcut(Shortcuts.ATTACK_MOVE, attack, Shortcuts.Context.MATCH_SELECTION), "A attacks with a selection")
	_check(not settings.matches_shortcut(Shortcuts.PAN_LEFT, attack, Shortcuts.Context.MATCH_SELECTION), "Attack takes priority with a selection")
	_check(settings.matches_shortcut(Shortcuts.PAN_LEFT, _key(KEY_LEFT), Shortcuts.Context.MATCH_SELECTION), "Left arrow still pans with a selection")
	_check(not settings.matches_shortcut(Shortcuts.PAN_LEFT, _key(KEY_LEFT), Shortcuts.Context.UI), "Arrow remains available for menu focus")
	_check(not settings.matches_shortcut(Shortcuts.JUMP_TO_ALERT, _key(KEY_SPACE), Shortcuts.Context.TEXT_ENTRY), "Space remains available for typing")
	_check(settings.matches_shortcut(Shortcuts.PAN_DOWN, _key(KEY_S), Shortcuts.Context.MATCH), "S pans without a selection")
	_check(settings.matches_shortcut(Shortcuts.STOP, _key(KEY_S), Shortcuts.Context.MATCH_SELECTION), "S stops selected units")
	_check(not settings.matches_shortcut(Shortcuts.PAN_DOWN, _key(KEY_S), Shortcuts.Context.MATCH_SELECTION), "Stop takes priority with a selection")
	_check(settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_A)]).contains("Pan left"), "Conflict names the competing action")
	_check(settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_T, false, true)]).contains("browser"), "Block browser shortcuts")
	_check(settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_TAB)]).contains("navigation"), "Preserve Tab focus traversal")
	_check(not settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_ESCAPE)]).is_empty(), "Preserve Escape")
	_check(not settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_F11)]).is_empty(), "Preserve browser fullscreen")
	_check(not settings.set_shortcut(Shortcuts.HOLD_POSITION, []).is_empty(), "Reject an empty binding")
	_check(not settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_H), Shortcuts.chord(KEY_H)]).is_empty(), "Reject duplicate chords")
	_check(settings.shortcut_bindings(Shortcuts.assign_group(1)) == [Shortcuts.chord(KEY_1, true)], "Web assignment avoids browser tab switching")
	var native := Settings.new(Storage.new(_path), false)
	_check(native.shortcut_bindings(Shortcuts.assign_group(1)) == [Shortcuts.chord(KEY_1, false, true)], "Native assignment preserves Ctrl+1")
	var copy := settings.shortcut_bindings(Shortcuts.HOLD_POSITION)
	copy[0]["keycode"] = KEY_J
	_check(settings.shortcut_bindings(Shortcuts.HOLD_POSITION) == [Shortcuts.chord(KEY_H)], "Changes to a returned binding cannot bypass validation")


func _test_unavailable_storage() -> void:
	var file_as_parent := _path + "/settings.json"
	var settings := Settings.new(Storage.new(file_as_parent), true)
	_check(settings.load_settings() == Settings.LoadResult.DEFAULTS_UNAVAILABLE, "Unavailable storage still boots with defaults")
	settings.ui_scale = 85
	var problem := settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_J)])
	_check(problem.is_empty() and settings.save_settings() != OK, "Save reports unavailable storage")
	_check(settings.ui_scale == 85 and settings.shortcut_bindings(Shortcuts.HOLD_POSITION) == [Shortcuts.chord(KEY_J)], "Failed save keeps the current session's choices")


func _settings() -> Settings:
	return Settings.new(Storage.new(_path), true)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	return event


func _write(contents: String) -> void:
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()


func _check(condition: bool, detail: String) -> void:
	if not condition:
		_failures += 1
		push_error(detail)
