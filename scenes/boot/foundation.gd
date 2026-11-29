extends Node3D

const Factions := preload("res://data/factions/match_factions.gd")
const Battlefield := preload("res://scenes/match/battlefield.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")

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
		push_error("Relay import must include the scanner animation.")
		return
	animation.get_animation(SCAN_CLIP).loop_mode = Animation.LOOP_LINEAR
	action.pressed.connect(_toggle_scan)
	action.grab_focus()
	tone.stream = _make_tone()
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
	print("IRON_FRONT_SCAN_ACTIVE=", scan_active)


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
	var tree := get_tree()
	var console := load("res://scenes/menu/shell.tscn") as PackedScene
	var shell := console.instantiate()
	shell.set_match_available(true)
	shell.start_requested.connect(_start_skirmish.bind(shell))
	tree.root.add_child(shell)
	tree.current_scene = shell
	queue_free()


static func _start_skirmish(configuration: Dictionary, shell: Node) -> void:
	var faction: StringName = Factions.NAMES.find_key(configuration["faction"])
	var tree := shell.get_tree()
	tree.set_meta(&"skirmish_faction", faction)
	tree.set_meta(&"skirmish_difficulty", Opponent.difficulty_for(configuration["difficulty"]))
	var seed: int = randi() if configuration.get("seed") == null else configuration["seed"]
	tree.set_meta(&"skirmish_seed", seed)
	tree.change_scene_to_file(Battlefield.scene_for(configuration["map"]))


func _start_dustline() -> void:
	var tree := get_tree()
	tree.set_meta(&"skirmish_faction", Factions.MERIDIAN)
	tree.set_meta(&"skirmish_difficulty", Opponent.Difficulty.NORMAL)
	if tree.has_meta(&"skirmish_seed"):
		tree.remove_meta(&"skirmish_seed")
	tree.change_scene_to_file(Battlefield.DUSTLINE_SCENE)
