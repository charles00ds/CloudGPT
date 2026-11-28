extends RefCounted
## Cardinal navigation. Static terrain stays separate from per-tick unit occupancy.

var bounds: Rect2i
var terrain: Dictionary[Vector2i, bool] = {}
var _astar := AStarGrid2D.new()


func _init(area: Rect2i, blocked_cells: Array[Vector2i]) -> void:
	bounds = area
	_astar.region = bounds
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	_astar.update()
	for cell in blocked_cells:
		if bounds.has_point(cell):
			terrain[cell] = true
			_astar.set_point_solid(cell)


func is_walkable(cell: Vector2i) -> bool:
	return bounds.has_point(cell) and not terrain.has(cell)


func route(start: Vector2i, goal: Vector2i, occupied: Dictionary[Vector2i, int] = {}) -> Array[Vector2i]:
	if not is_walkable(start) or not is_walkable(goal):
		return []
	if start == goal:
		return [start]
	var excluded: Array[Vector2i] = []
	for cell in occupied:
		if cell != start and cell != goal and is_walkable(cell):
			_astar.set_point_solid(cell)
			excluded.append(cell)
	var path := _astar.get_id_path(start, goal)
	for cell in excluded:
		_astar.set_point_solid(cell, false)
	return path


func formation_cells(center: Vector2i, radius: int) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	for distance in range(radius + 1):
		for y in range(-distance, distance + 1):
			for x in range(-distance, distance + 1):
				if absi(x) + absi(y) != distance:
					continue
				var cell := center + Vector2i(x, y)
				if is_walkable(cell):
					candidates.append(cell)
	return candidates
