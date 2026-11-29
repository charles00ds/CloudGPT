extends RefCounted
## Player intent queued for one simulation tick. The model validates the whole command.

enum Kind { MOVE, ATTACK_MOVE, STOP, HOLD, HARVEST, CONSTRUCT, TRAIN, CANCEL, UNLOAD, ATTACK_UNIT, ATTACK_STRUCTURE, REPAIR, RALLY }

var player_id: int
var units: Array[int]
var kind: Kind
var target: Vector2i
var tick: int
var definition: StringName
var entity_id: int


func _init(player: int, selected: Array[int], order: Kind, goal: Vector2i, execute_tick: int, item: StringName = &"", entity: int = 0) -> void:
	player_id = player
	units = selected.duplicate()
	units.sort()
	kind = order
	target = goal
	tick = execute_tick
	definition = item
	entity_id = entity
