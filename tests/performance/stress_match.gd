extends Node
## This fixture is copied into a temporary export. Production never ships it.

const Arena := preload("res://scenes/match/arena.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Preferences := preload("res://scripts/ui/hud/match_preferences.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const BATTLEFIELD := preload("res://scenes/maps/dustline_basin/dustline_basin.tscn")
const KINDS := [&"rifle", &"rocket", &"harvester", &"engineer"]
const UNITS_PER_SIDE := 100
const SHUTTLE_STEPS := 4

var _arena: Arena
var _next_sample := 0
var _shuttles: Dictionary[int, Vector2i] = {}


func _ready() -> void:
	var preferences := Preferences.current(get_tree())
	var preset := 1
	if OS.has_feature("web"):
		preset = int(JavaScriptBridge.eval("Number(new URLSearchParams(location.search).get('quality') ?? 1)", true))
	if preferences.has_method("apply_quality_preset"):
		preferences.call("apply_quality_preset", preset)
	_arena = BATTLEFIELD.instantiate() as Arena
	add_child(_arena)
	_arena.simulation._computer = null
	_arena._center_on_cell(Vector2i(0, -2))
	_arena.camera.size = 34.0
	for side in [1, 2]:
		_add_army(side)
	var game := _arena.simulation
	game.fog.refresh(game.units, game.economy)
	_next_sample = Time.get_ticks_msec() + 1000
	print("IRON_FRONT_STRESS_READY units=", game.units.size(), " structures=", game.economy.structures.size())


func _add_army(side: int) -> void:
	var game := _arena.simulation
	var count := 0
	for unit: Unit in game.units.values():
		if unit.player_id == side:
			count += 1
	var lane_start := -14 if side == 1 else 4
	for row in range(10):
		for column in range(10):
			if count >= UNITS_PER_SIDE:
				return
			var cell := Vector2i(lane_start + column, -5 + row)
			var id: int = side * 1000 + 10 * row + column
			if game.add_unit(id, side, cell, KINDS[count % KINDS.size()]):
				var unit: Unit = game.units[id]
				unit.order = Command.Kind.MOVE
				if row == 0 or row == 9:
					_shuttles[id] = Vector2i(0, -1 if row == 0 else 1)
				count += 1
	assert(count == UNITS_PER_SIDE, "Stress fixture must fill each faction's population cap.")


func _process(_delta: float) -> void:
	for id in _shuttles:
		var unit: Unit = _arena.simulation.units.get(id)
		if unit != null and unit.path.is_empty():
			var direction := _shuttles[id]
			if not _arena.simulation.grid.is_walkable(unit.cell + direction * SHUTTLE_STEPS):
				direction = -direction
				_shuttles[id] = direction
			var goal := unit.cell + direction * SHUTTLE_STEPS
			for i in range(1, SHUTTLE_STEPS + 1):
				unit.path.append(unit.cell + direction * i)
			unit.goal = goal
	var now := Time.get_ticks_msec()
	if now < _next_sample:
		return
	_next_sample = now + 1000
	print("IRON_FRONT_STRESS_SAMPLE ", JSON.stringify({
		"tick": _arena.simulation.tick,
		"units": _arena.simulation.units.size(),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000,
		"static_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
	}))
