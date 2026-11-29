extends RefCounted

var id: int
var player_id: int
var kind: StringName
var footprint: Rect2i
var hp: int
var action_tick := 0
var ready: bool
var queue: Array[int] = []
var rally: Variant = null


func _init(entity_id: int, player: int, definition: StringName, area: Rect2i, health: int, complete: bool) -> void:
	id = entity_id
	player_id = player
	kind = definition
	footprint = area
	hp = health
	ready = complete
