class_name IronFrontAudio
extends Node
## Routes the original cue pack and starts Web audio on the first deliberate input.

const Preferences := preload("res://scripts/ui/hud/match_preferences.gd")
const Settings := preload("res://scripts/save/settings/settings_service.gd")
const INTERFACE := &"Interface"
const EFFECTS := &"Effects"
const AMBIENCE := &"Ambience"
const CUES := {
	&"confirm": preload("res://assets/audio/ui_confirm.ogg"),
	&"cancel": preload("res://assets/audio/ui_cancel.ogg"),
	&"alert": preload("res://assets/audio/ui_alert.ogg"),
	&"flux": preload("res://assets/audio/flux_delivered.ogg"),
	&"build": preload("res://assets/audio/construction_complete.ogg"),
	&"unit": preload("res://assets/audio/unit_ready.ogg"),
	&"pulse": preload("res://assets/audio/combat_pulse.ogg"),
	&"impact": preload("res://assets/audio/combat_impact.ogg"),
}
const BEDS := {
	&"dustline": preload("res://assets/audio/dustline_ambience.ogg"),
	&"frozen": preload("res://assets/audio/frozen_relay_ambience.ogg"),
}
const WORLD_VOICES := 8

var unlocked := false
var _bed := AudioStreamPlayer.new()
var _interface := AudioStreamPlayer.new()
var _effects := AudioStreamPlayer.new()
var _world: Array[AudioStreamPlayer3D] = []


static func current(tree: SceneTree) -> IronFrontAudio:
	return tree.root.get_node_or_null("SessionAudio") as IronFrontAudio


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for channel in [INTERFACE, EFFECTS, AMBIENCE]:
		if AudioServer.get_bus_index(channel) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, channel)
	_bed.bus = AMBIENCE
	add_child(_bed)
	_interface.bus = INTERFACE
	_interface.max_polyphony = 2
	add_child(_interface)
	_effects.bus = EFFECTS
	_effects.max_polyphony = 3
	add_child(_effects)
	for index in WORLD_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = EFFECTS
		voice.unit_size = 17.0
		voice.max_distance = 56.0
		add_child(voice)
		_world.append(voice)
	apply_settings(Preferences.current(get_tree()))


func _input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if unlocked or not (click or key):
		return
	unlocked = true
	_update_bed()


func apply_settings(settings: Settings) -> void:
	for channel in [INTERFACE, EFFECTS, AMBIENCE]:
		var level := settings.volume(channel)
		var index := AudioServer.get_bus_index(channel)
		AudioServer.set_bus_mute(index, level == 0)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.001, level / 100.0)))


func interface_cue(cue: StringName) -> void:
	if unlocked:
		_interface.stream = CUES[cue]
		_interface.play()


func economy_cue(cue: StringName) -> void:
	if unlocked:
		_effects.stream = CUES[cue]
		_effects.play()


func combat_cue(cue: StringName, cell: Vector2i) -> void:
	if not unlocked:
		return
	for voice in _world:
		if not voice.playing:
			voice.position = Vector3(cell.x, 0.6, cell.y)
			voice.stream = CUES[cue]
			voice.play()
			return


func set_battlefield(id: StringName) -> void:
	_bed.stop()
	_bed.stream_paused = false
	_bed.stream = BEDS.get(id)
	_update_bed()


func pause_battlefield(paused: bool) -> void:
	_bed.stream_paused = paused
	for voice in _world:
		if paused:
			voice.stop()


func _update_bed() -> void:
	if unlocked and _bed.stream != null:
		_bed.play()
