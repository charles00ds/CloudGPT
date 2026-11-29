extends SceneTree

const Arena := preload("res://scenes/match/arena.gd")
const Layout := preload("res://data/maps/dustline_basin/layout.gd")
const Dustline := preload("res://scenes/maps/dustline_basin/dustline_basin.tscn")

var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var scene := Dustline.instantiate() as Arena
	root.add_child(scene)
	var simulation := scene.simulation
	var grid := simulation.grid
	var economy := simulation.economy
	_check(grid.bounds == Rect2i(-64, -64, 128, 128), "Full 128×128 navigable map")
	_check(economy.structures.size() == 2 and simulation.units.size() == 10, "Both starting rosters and command centers")
	for unit in simulation.units.values():
		if unit.player_id == 1:
			var rival = simulation.units[unit.id + 1]
			_check(rival.kind == unit.kind and rival.cell == Layout.opposite(unit.cell), "Mirrored unit spawn")
	for obstacle in grid.terrain:
		_check(grid.terrain.has(Layout.opposite(obstacle)), "Symmetrical terrain mask")
	for cell in economy.deposits:
		_check(economy.deposits[cell] == economy.deposits.get(Layout.opposite(cell), 0), "Equal mirrored Flux")
		for id in [1, 2]:
			_check(_approach_length(grid, simulation.units[id].cell, cell) > 0, "Flux is reachable from both sides")
	var early := _approach_length(grid, simulation.units[1].cell, Layout.EARLY_FLUX)
	_check(early == _approach_length(grid, simulation.units[2].cell, Layout.opposite(Layout.EARLY_FLUX)), "Equal early mining distance")
	for y in [-29, 28]:
		var path := grid.route(Vector2i(-47, y), Vector2i(46, y))
		_check(path.size() == 94, "Independent navigable flank")
	_check(economy.placement_error(1, &"generator", Vector2i(-35, -2)).is_empty(), "Open starting construction site")
	_check(not economy.placement_error(1, &"generator", Layout.EARLY_FLUX).is_empty(), "Flux excludes building footprints")
	_check(not economy.placement_error(1, &"generator", Layout.BOUNDS.end).is_empty(), "Off-map building is denied")
	_check(simulation.grid.bounds.has_point(Layout.CAMERA_START), "Home camera lies within map bounds")
	if failures == 0:
		print("IRON_FRONT_DUSTLINE_LAYOUT=PASS")
	quit(int(failures != 0))


func _approach_length(grid: RefCounted, origin: Vector2i, cell: Vector2i) -> int:
	var best := 0
	for adjacent in grid.perimeter(Rect2i(cell, Vector2i.ONE)):
		var length: int = grid.route(origin, adjacent).size()
		if length > 0 and (best == 0 or length < best):
			best = length
	return best


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("Dustline layout: " + message)
