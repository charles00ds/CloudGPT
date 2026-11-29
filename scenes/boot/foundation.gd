extends Node3D

const Audio := preload("res://scripts/audio/session_audio.gd")
const Factions := preload("res://data/factions/match_factions.gd")
const Battlefield := preload("res://scenes/match/battlefield.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")
const ConsoleRoute := preload("res://scenes/menu/console_route.gd")
const WebControls := preload("res://scripts/ui/browser_controls.gd")

@onready var animation: AnimationPlayer = %Relay.get_node_or_null("AnimationPlayer")
@onready var action: Button = %ScanButton
@onready var status: Label = %ScanStatus
@onready var tone: AudioStreamPlayer = %Tone

const SCAN_CLIP: StringName = &"Scan"
var scan_active: bool = false


func _ready() -> void:
	%ArenaButton.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/match/arena.tscn"))
	%ConsoleButton.pressed.connect(_open_console)
	%DustlineButton.pressed.connect(_start_dustline)
	if animation == null or not animation.has_animation(SCAN_CLIP):
		action.disabled = true
		status.text = "Scanner unavailable"
		_publish_web_controls()
		push_error("Relay import must include the scanner animation.")
		return
	animation.get_animation(SCAN_CLIP).loop_mode = Animation.LOOP_LINEAR
	action.pressed.connect(_toggle_scan)
	action.grab_focus()
	tone.stream = _make_tone()
	_publish_web_controls()
	print("IRON_FRONT_FOUNDATION_READY imported_clip=", SCAN_CLIP)


func _toggle_scan() -> void:
	scan_active = not scan_active
	if scan_active:
		animation.play(SCAN_CLIP)
		action.text = "Pause scanner"
		status.text = "Scanner active"
		tone.play()
	else:
		animation.pause()
		action.text = "Activate scanner"
		status.text = "Scanner paused"
	WebControls.refresh(self, status.text)
	print("IRON_FRONT_SCAN_ACTIVE=", scan_active)


func _publish_web_controls() -> void:
	WebControls.present(self, "Relay", "Meridian field relay", status.text, [
		WebControls.button("command-console", %ConsoleButton),
		WebControls.button("scanner", action),
		WebControls.button("play-dustline", %DustlineButton),
		WebControls.button("test-arena", %ArenaButton),
	])


func _exit_tree() -> void:
	WebControls.clear(self)


func _make_tone() -> AudioStreamWAV:
	const SAMPLE_RATE: int = 22050
	const SAMPLE_COUNT: int = 1600
	var bytes := PackedByteArray()
	bytes.resize(SAMPLE_COUNT * 2)
	for index in SAMPLE_COUNT:
		var time := float(index) / SAMPLE_RATE
		var envelope := sin(PI * float(index) / SAMPLE_COUNT)
		var sample := sin(TAU * 660.0 * time) * envelope
		bytes.encode_s16(index * 2, int(sample * 4200.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = bytes
	return stream


func _open_console() -> void:
	Audio.current(get_tree()).interface_cue(&"confirm")
	ConsoleRoute.open(get_tree())


func _start_dustline() -> void:
	var tree := get_tree()
	tree.set_meta(&"skirmish_faction", Factions.MERIDIAN)
	tree.set_meta(&"skirmish_difficulty", Opponent.Difficulty.NORMAL)
	if tree.has_meta(&"skirmish_seed"):
		tree.remove_meta(&"skirmish_seed")
	tree.change_scene_to_file(Battlefield.DUSTLINE_SCENE)
