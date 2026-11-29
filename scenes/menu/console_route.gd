extends RefCounted

const Factions := preload("res://data/factions/match_factions.gd")
const Battlefield := preload("res://scenes/match/battlefield.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")
const TRAINING_SCENE := "res://scenes/tutorial/training.tscn"


static func open(tree: SceneTree, screen := "Operations") -> void:
	var scene := load("res://scenes/menu/shell.tscn") as PackedScene
	var shell := scene.instantiate()
	shell.set_match_available(true)
	shell.tutorial_ready = true
	shell.start_requested.connect(_start_match.bind(tree))
	var previous := tree.current_scene
	tree.root.add_child(shell)
	tree.current_scene = shell
	if screen != "Operations":
		shell.show_screen(screen)
	if previous != null:
		previous.queue_free()
	print("IRON_FRONT_CONSOLE_SCREEN=", screen)


static func _start_match(configuration: Dictionary, tree: SceneTree) -> void:
	if configuration.get("tutorial", false):
		tree.change_scene_to_file(TRAINING_SCENE)
		return
	var faction: StringName = Factions.NAMES.find_key(configuration["faction"])
	tree.set_meta(&"skirmish_faction", faction)
	tree.set_meta(&"skirmish_difficulty", Opponent.difficulty_for(configuration["difficulty"]))
	var seed: int = randi() if configuration.get("seed") == null else configuration["seed"]
	tree.set_meta(&"skirmish_seed", seed)
	tree.change_scene_to_file(Battlefield.scene_for(configuration["map"]))
