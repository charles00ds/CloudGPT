extends RefCounted
## Player intent queued for one simulation tick. The model validates the whole command.

enum Kind { MOVE, ATTACK_MOVE, STOP, HOLD }

var player_id: int
var units: Array[int]
var kind: Kind
var target: Vector2i
var tick: int


func _init(player: int, selected: Array[int], order: Kind, goal: Vector2i, execute_tick: int) -> void:
	player_id = player
	units = selected.duplicate()
	units.sort()
	kind = order
	target = goal
	tick = execute_tick
