extends RefCounted
## Work is measured in half-ticks, so a shortage slows production exactly 50%.

var id: int
var player_id: int
var subject: StringName
var structure_id: int
var cost: int
var work_needed: int
var work_done: int = 0
var is_construction: bool
var blocked: bool = false


func _init(order_id: int, player: int, item: StringName, location: int, paid: int, duration: int, building: bool) -> void:
	id = order_id
	player_id = player
	subject = item
	structure_id = location
	cost = paid
	work_needed = duration
	is_construction = building


func progress() -> float:
	return float(work_done) / work_needed


func advance(amount: int) -> bool:
	work_done = mini(work_done + amount, work_needed)
	return work_done == work_needed


func refund() -> int:
	@warning_ignore("integer_division")
	return cost * 4 / 5
