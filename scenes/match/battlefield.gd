extends RefCounted
## Match-facing data shared by setup, spawning and the battlefield overview.

const Dustline := preload("res://data/maps/dustline_basin/layout.gd")
const Frozen := preload("res://data/maps/frozen_relay/layout.gd")
const DustlineTerrain := preload("res://scenes/maps/dustline_basin/terrain.gd")
const FrozenTerrain := preload("res://scenes/maps/frozen_relay/frozen_relay.tscn")

const DUSTLINE := &"dustline"
const FROZEN := &"frozen"
const DUSTLINE_SCENE := "res://scenes/maps/dustline_basin/dustline_basin.tscn"
const FROZEN_SCENE := "res://scenes/match/frozen_skirmish.tscn"

var name: String
var bounds: Rect2i
var camera_start: Vector2i
var seed: int
var home: Vector2i
var starters: Dictionary
var deposits: Dictionary[Vector2i, int]
var blocked: Array[Vector2i]
var placement_blocked: Array[Vector2i]
var overview: Dictionary


func _init(id: StringName) -> void:
	if id == FROZEN:
		name = Frozen.NAME
		bounds = Frozen.BOUNDS
		camera_start = Frozen.CAMERA_START
		seed = Frozen.SEED
		home = Frozen.HOME
		starters = Frozen.STARTERS
		deposits = Frozen.deposits()
		blocked = Frozen.blocked_cells()
		placement_blocked = Frozen.placement_blocked_cells()
		overview = Frozen.minimap_metadata()
	else:
		name = Dustline.NAME
		bounds = Dustline.BOUNDS
		camera_start = Dustline.CAMERA_START
		seed = Dustline.SEED
		home = Dustline.HOME
		starters = Dustline.STARTERS
		deposits = Dustline.deposits()
		blocked = Dustline.blocked_cells()
		overview = {"ruins": Dustline.ridges()}


static func scene_for(name: String) -> String:
	return FROZEN_SCENE if name == Frozen.NAME else DUSTLINE_SCENE


static func terrain_for(id: StringName) -> Node3D:
	return FrozenTerrain.instantiate() if id == FROZEN else DustlineTerrain.new()


static func opposite(cell: Vector2i) -> Vector2i:
	return -cell - Vector2i.ONE


static func opposite_home(home: Vector2i) -> Vector2i:
	return -home - Vector2i(2, 2)
