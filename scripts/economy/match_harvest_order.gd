extends RefCounted

var deposit: Vector2i
var refinery: int = 0
var delivery_only: bool = false
var loading_ticks: int = 0
var unloading_ticks: int = 0
var retry_at_tick: int = 0


func _init(cell: Vector2i) -> void:
	deposit = cell
