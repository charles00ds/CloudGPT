extends Node

const Settings = preload("res://scripts/save/settings/settings_service.gd")
const Shortcuts = Settings.Shortcuts


func _ready() -> void:
	var mode: String = JavaScriptBridge.eval("new URL(location.href).searchParams.get('settings_case')")
	var settings := Settings.new()
	var load_result := settings.load_settings()
	match mode:
		"save":
			settings.ui_scale = 115
			settings.reduced_motion = true
			var problem := settings.set_shortcut(Shortcuts.HOLD_POSITION, [Shortcuts.chord(KEY_J)])
			var saved := settings.save_settings()
			_report(mode, load_result == Settings.LoadResult.DEFAULTS_MISSING and problem.is_empty() and saved == OK)
		"reload":
			_report(mode, load_result == Settings.LoadResult.LOADED and settings.ui_scale == 115
				and settings.reduced_motion
				and settings.shortcut_bindings(Shortcuts.HOLD_POSITION) == [Shortcuts.chord(KEY_J)])
		"unavailable":
			settings.ui_scale = 85
			_report(mode, load_result == Settings.LoadResult.DEFAULTS_UNAVAILABLE
				and settings.save_settings() == ERR_UNAVAILABLE and settings.ui_scale == 85)


func _report(mode: String, passed: bool) -> void:
	print("IRON_FRONT_SETTINGS_BROWSER: %s %s" % [mode, "passed" if passed else "failed"])
