extends SceneTree

const Layout := preload("res://data/maps/frozen_relay/layout.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Terrain := preload("res://scenes/maps/frozen_relay/frozen_relay.tscn")
const DIRECTIONS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var grid := Grid.new(Layout.BOUNDS, Layout.blocked_cells())
	var placement := {}
	for cell in Layout.placement_blocked_cells():
		placement[cell] = true

	_check(Layout.BOUNDS.size == Vector2i(160, 160), "battlefield size")
	_check(Layout.CAMERA_BOUNDS == Layout.BOUNDS, "camera bounds span the battlefield")
	_check(grid.is_walkable(Layout.CAMERA_START), "camera starts over playable ground")
	_check(Layout.homes().size() == 2 and Layout.expansion_sites().size() == 4, "two homes and four expansion pads")
	for home in Layout.homes():
		_check_buildable(grid, placement, home)
	for area in Layout.expansion_sites():
		_check_buildable(grid, placement, area)
	for kind in Layout.STARTERS:
		for cell in Layout.STARTERS[kind]:
			_check(grid.is_walkable(cell) and grid.is_walkable(Layout.opposite(cell)), "paired starting unit %s" % cell)

	var flux := Layout.deposits()
	_check(flux.size() == 8, "two starting, four expansion, and two contested fields")
	for cell in flux:
		_check(grid.is_walkable(cell) and placement.has(cell), "walkable, reserved Flux cell %s" % cell)
		_check(flux[cell] > 0 and flux.get(Layout.opposite(cell)) == flux[cell], "paired Flux amount at %s" % cell)

	var harvester: Vector2i = Layout.STARTERS[&"harvester"][0]
	var west_early := grid.route(harvester, Layout.EARLY_FLUX)
	var east_early := grid.route(Layout.opposite(harvester), Layout.opposite(Layout.EARLY_FLUX))
	_check(not west_early.is_empty() and west_early.size() == east_early.size() and west_early.size() <= 14,
		"equal, short routes to starting Flux")
	var west_center := grid.route(harvester, Layout.CENTER_FLUX)
	var east_center := grid.route(Layout.opposite(harvester), Layout.opposite(Layout.CENTER_FLUX))
	_check(not west_center.is_empty() and west_center.size() == east_center.size(), "equal reach to contested Flux")

	for lane in Layout.APPROACH_LANES:
		_check(lane.size.y >= 10, "wide approach lane %s" % lane)
		for y in range(lane.position.y, lane.end.y):
			var start := Vector2i(lane.position.x, y)
			var end := Vector2i(lane.end.x - 1, y)
			var path := grid.route(start, end)
			_check(path.size() == lane.size.x, "clear width across approach at row %d" % y)
			_check(placement.has(start) and placement.has(end), "construction reserves approach at row %d" % y)

	for ruin in Layout.ruins():
		var y := ruin.get_center().y
		var west := Vector2i(ruin.position.x - 1, y)
		var east := Vector2i(ruin.end.x, y)
		var detour := grid.route(west, east)
		_check(not grid.is_walkable(ruin.get_center()) and placement.has(ruin.get_center()),
			"ruin blocks movement and placement %s" % ruin)
		_check(detour.size() > east.x - west.x + 1, "ground units detour around ruin %s" % ruin)

	var reachable := _reachable(grid, harvester)
	_check(reachable == Layout.BOUNDS.get_area() - Layout.blocked_cells().size(),
		"all walkable cells share one connected ground network")
	_check(not grid.is_walkable(Layout.BOUNDS.end), "ground navigation stops at the map boundary")

	var overview := Layout.minimap_metadata()
	_check(overview.bounds == Layout.BOUNDS and overview.ruins == Layout.ruins()
		and overview.lanes == Layout.APPROACH_LANES and overview.deposits == flux,
		"minimap uses the same coordinates as the world")
	var scene := Terrain.instantiate() as Node3D
	root.add_child(scene)
	_check(scene.get_child_count() > Layout.ruins().size(), "terrain can instantiate its geometry")
	scene.queue_free()
	if _failures == 0:
		print("FROZEN_RELAY_LAYOUT_OK reachable=%d starting_path=%d contested_path=%d" % [
			reachable, west_early.size() - 1, west_center.size() - 1])
	quit(1 if _failures else 0)


func _check_buildable(grid: Grid, placement: Dictionary, area: Rect2i) -> void:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var cell := Vector2i(x, y)
			_check(grid.is_walkable(cell) and not placement.has(cell), "accessible build pad cell %s" % cell)


func _reachable(grid: Grid, start: Vector2i) -> int:
	var seen: Dictionary[Vector2i, bool] = {start: true}
	var queue: Array[Vector2i] = [start]
	var index := 0
	while index < queue.size():
		for direction in DIRECTIONS:
			var neighbor := queue[index] + direction
			if grid.is_walkable(neighbor) and not seen.has(neighbor):
				seen[neighbor] = true
				queue.append(neighbor)
		index += 1
	return seen.size()


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		push_error("Frozen Relay: " + description)
