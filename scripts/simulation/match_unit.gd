extends RefCounted

var id: int
var player_id: int
var cell: Vector2i
var previous_cell: Vector2i
var goal: Vector2i
var path: Array[Vector2i] = []
var order: int
var kind: StringName
var step_ticks: int
var hp: int
var target_id: int = 0
var action_tick: int = 0
var pursuit_tick: int = 0
var flux_cargo: int = 0
var ready_tick: int = 0
var step_tick: int = 0
var blocked_ticks: int = 0


func _init(unit_id: int, player: int, start: Vector2i, definition: StringName, move_ticks: int) -> void:
	id = unit_id
	player_id = player
	cell = start
	previous_cell = start
	goal = start
	kind = definition
	step_ticks = move_ticks
