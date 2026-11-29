class_name IronFrontSettings
extends RefCounted
## Owns settings in memory even when the browser cannot persist them.

const Shortcuts = preload("res://scripts/save/settings/shortcut_catalog.gd")
const Storage = preload("res://scripts/save/settings/settings_storage.gd")

const SCHEMA_VERSION := 1
const UI_SCALES := [85, 100, 115]
const RENDER_SCALES := [50, 67, 75, 85, 100]
const QUALITY_PRESETS := ["Low", "Medium", "High"]
const PRESET_SCALES := [67, 85, 100]
const DEFAULT_QUALITY := 1
const DEFAULT_VOLUMES := {&"Interface": 70, &"Effects": 80, &"Ambience": 45}

enum LoadResult { LOADED, DEFAULTS_MISSING, DEFAULTS_INVALID, DEFAULTS_UNAVAILABLE, DEFAULTS_NEWER }

var ui_scale: int = 100
var reduced_motion: bool = false
var edge_scroll: bool = true
var quality: int = DEFAULT_QUALITY
var render_scale: int = 85
var shadows: bool = false

var _storage: Storage
var _web: bool
var _bindings: Dictionary
var _volumes: Dictionary
var _newer_schema := false


func _init(storage: Storage = null, web := OS.has_feature("web")) -> void:
	_storage = storage if storage != null else Storage.new()
	_web = web
	restore_defaults()


func load_settings() -> LoadResult:
	restore_defaults()
	_newer_schema = false
	var response := _storage.read_document()
	match response["status"]:
		Storage.Result.MISSING:
			return LoadResult.DEFAULTS_MISSING
		Storage.Result.UNAVAILABLE:
			return LoadResult.DEFAULTS_UNAVAILABLE
		Storage.Result.INVALID:
			return LoadResult.DEFAULTS_INVALID
	var document: Dictionary = response["document"]
	var version: Variant = document.get("version", 0)
	if not (version is float or version is int) or version < 0 or version != floorf(float(version)):
		return LoadResult.DEFAULTS_INVALID
	if version > SCHEMA_VERSION:
		_newer_schema = true
		return LoadResult.DEFAULTS_NEWER
	if version == 0:
		_apply_preferences(document)
		return LoadResult.LOADED
	var preferences: Variant = document.get("preferences", {})
	if preferences is Dictionary:
		_apply_preferences(preferences)
	var bindings: Variant = document.get("shortcuts", {})
	if bindings is Dictionary:
		_load_bindings(bindings)
	return LoadResult.LOADED


func save_settings() -> Error:
	if _newer_schema:
		return ERR_UNAVAILABLE
	if ui_scale not in UI_SCALES or quality not in range(QUALITY_PRESETS.size()) or render_scale not in RENDER_SCALES:
		return ERR_INVALID_PARAMETER
	return _storage.write_document({
		"version": SCHEMA_VERSION,
		"preferences": {
			"ui_scale": ui_scale, "reduced_motion": reduced_motion, "edge_scroll": edge_scroll,
			"audio_volumes": _volumes, "quality": quality, "render_scale": render_scale, "shadows": shadows,
		},
		"shortcuts": _bindings,
	})


func restore_defaults() -> void:
	ui_scale = 100
	reduced_motion = false
	edge_scroll = true
	apply_quality_preset(DEFAULT_QUALITY)
	_bindings = Shortcuts.defaults(_web)
	_volumes = DEFAULT_VOLUMES.duplicate()


func apply_quality_preset(index: int) -> void:
	if index < 0 or index >= QUALITY_PRESETS.size():
		return
	quality = index
	render_scale = PRESET_SCALES[index]
	shadows = index == QUALITY_PRESETS.size() - 1


func volume(channel: StringName) -> int:
	return _volumes[channel]


func set_volume(channel: StringName, level: int) -> void:
	if DEFAULT_VOLUMES.has(channel):
		_volumes[channel] = clampi(level, 0, 100)


func shortcut_actions() -> Array[StringName]:
	var actions: Array[StringName] = []
	actions.assign(_bindings.keys())
	return actions


func shortcut_bindings(action: StringName) -> Array:
	return _bindings.get(action, []).duplicate(true)


func set_shortcut(action: StringName, bindings: Array) -> String:
	var problem := Shortcuts.validate(action, bindings, _bindings, _web)
	if not problem.is_empty():
		return problem
	_bindings[action] = _normalized_bindings(bindings)
	return ""


func matches_shortcut(action: StringName, event: InputEventKey, context: Shortcuts.Context) -> bool:
	return Shortcuts.matches(action, Shortcuts.from_event(event), _bindings, context)


func _apply_preferences(preferences: Dictionary) -> void:
	var scale: Variant = preferences.get("ui_scale")
	if (scale is int or scale is float) and scale == floorf(float(scale)) and int(scale) in UI_SCALES:
		ui_scale = int(scale)
	var motion: Variant = preferences.get("reduced_motion")
	if motion is bool:
		reduced_motion = motion
	var scroll: Variant = preferences.get("edge_scroll")
	if scroll is bool:
		edge_scroll = scroll
	var preset: Variant = preferences.get("quality")
	if (preset is int or preset is float) and preset == floorf(float(preset)):
		apply_quality_preset(int(preset))
	var resolution: Variant = preferences.get("render_scale")
	if (resolution is int or resolution is float) and resolution == floorf(float(resolution)) and int(resolution) in RENDER_SCALES:
		render_scale = int(resolution)
	var saved_shadows: Variant = preferences.get("shadows")
	if saved_shadows is bool:
		shadows = saved_shadows
	var audio: Variant = preferences.get("audio_volumes")
	if audio is Dictionary:
		for channel in DEFAULT_VOLUMES:
			var level: Variant = audio.get(String(channel))
			if (level is int or level is float) and level == floorf(float(level)) and level >= 0 and level <= 100:
				set_volume(channel, int(level))


func _load_bindings(saved: Dictionary) -> void:
	# Validate the full map first so a swap of otherwise valid shortcuts can round-trip.
	var candidate := _bindings.duplicate(true)
	for action: StringName in _bindings:
		var raw: Variant = saved.get(String(action))
		if raw is Array and not raw.is_empty():
			var normalized := _normalized_bindings(raw)
			if normalized.size() == raw.size():
				candidate[action] = normalized
	# Invalid actions fall back together. Repeat because a restored default can
	# conflict with a custom shortcut that relied on the invalid action moving.
	while true:
		var invalid: Array[StringName] = []
		for action: StringName in _bindings:
			if candidate[action] != _bindings[action] and not Shortcuts.validate(action, candidate[action], candidate, _web).is_empty():
				invalid.append(action)
		if invalid.is_empty():
			break
		for action: StringName in invalid:
			candidate[action] = _bindings[action]
	_bindings = candidate


func _normalized_bindings(bindings: Array) -> Array[Dictionary]:
	var normalized: Array[Dictionary] = []
	for value: Variant in bindings:
		var binding := Shortcuts.normalize(value)
		if not binding.is_empty():
			normalized.append(binding)
	return normalized
