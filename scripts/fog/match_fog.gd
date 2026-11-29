extends RefCounted
## Per-player visibility on the fixed-tick grid. Ground exploration persists.

const Economy := preload("res://scripts/economy/match_economy.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")

enum State { UNEXPLORED, EXPLORED, VISIBLE }
const COVERAGE_CACHE_LIMIT := 384
const STRUCTURE_SIGHT := {&"command_center": 12, &"radar": 16, &"guard_turret": 9}

var revision := 0
var _grid: Grid
var _sides: Dictionary[int, Dictionary] = {}
var _offsets: Dictionary[int, Array] = {}
var _coverage: Dictionary[Vector3i, Array] = {}
var _coverage_slots: Array[Vector3i] = []
var _next_slot := 0
var _render_changes: Dictionary[int, Dictionary] = {}


func _init(grid: Grid) -> void:
	_grid = grid


func track(player: int) -> void:
	_sides[player] = {"visible": {}, "explored": {}, "sources": {}}


func observe_render_changes(player: int) -> void:
	_render_changes[player] = {}


func take_render_changes(player: int) -> Dictionary:
	var changed: Dictionary = _render_changes.get(player, {})
	if not changed.is_empty():
		_render_changes[player] = {}
	return changed


func tracks(player: int) -> bool:
	return _sides.has(player)


func state_at(player: int, cell: Vector2i) -> State:
	if not tracks(player):
		return State.VISIBLE
	var side := _sides[player]
	if side.visible.has(cell):
		return State.VISIBLE
	return State.EXPLORED if side.explored.has(cell) else State.UNEXPLORED


func is_visible(player: int, cell: Vector2i) -> bool:
	return state_at(player, cell) == State.VISIBLE


func area_visible(player: int, area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if is_visible(player, Vector2i(x, y)):
				return true
	return false


func area_fully_visible(player: int, area: Rect2i) -> bool:
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if not is_visible(player, Vector2i(x, y)):
				return false
	return true


func refresh(units: Dictionary[int, Unit], economy: Economy) -> void:
	for player in _sides:
		var locations: Dictionary[int, Vector3i] = {}
		for unit in units.values():
			if unit.player_id == player:
				locations[unit.id] = Vector3i(unit.cell.x, unit.cell.y, Profile.UNITS.get(unit.kind, {}).get("sight", 8))
		var powered: bool = economy.has_power(player)
		for structure in economy.structures.values():
			if structure.player_id != player or not structure.ready:
				continue
			var center: Vector2i = structure.footprint.get_center()
			var radius: int = STRUCTURE_SIGHT.get(structure.kind, 7)
			if structure.kind == &"radar" and not powered:
				radius = 7
			locations[-structure.id] = Vector3i(center.x, center.y, radius)
		_update_sources(_sides[player], locations, _render_changes.get(player))


func _update_sources(side: Dictionary, locations: Dictionary[int, Vector3i], render_changes: Variant) -> void:
	var sources: Dictionary = side.sources
	var changed := false
	for key in sources.keys():
		var source: Dictionary = sources[key]
		if not locations.has(key) or source.location != locations[key]:
			for cell in source.coverage:
				if side.visible[cell] == 1:
					side.visible.erase(cell)
					if render_changes != null:
						render_changes[cell] = true
				else:
					side.visible[cell] -= 1
			sources.erase(key)
			changed = true
	for key in locations:
		if sources.has(key):
			continue
		var location := locations[key]
		var coverage := _coverage_for(location)
		for cell: Vector2i in coverage:
			var count: int = side.visible.get(cell, 0)
			side.visible[cell] = count + 1
			if count == 0:
				side.explored[cell] = true
				if render_changes != null:
					render_changes[cell] = true
		sources[key] = {"location": location, "coverage": coverage}
		changed = true
	if changed:
		revision += 1


func _coverage_for(location: Vector3i) -> Array:
	if _coverage.has(location):
		return _coverage[location]
	# Sight occlusion is static terrain. Shared origins can reuse their exact rays.
	var origin := Vector2i(location.x, location.y)
	var coverage: Array[Vector2i] = []
	for offset: Vector2i in _disk(location.z):
		var cell := origin + offset
		if _grid.bounds.has_point(cell) and _grid.has_line_of_sight(origin, cell):
			coverage.append(cell)
	if _coverage_slots.size() == COVERAGE_CACHE_LIMIT:
		_coverage.erase(_coverage_slots[_next_slot])
		_coverage_slots[_next_slot] = location
		_next_slot = (_next_slot + 1) % COVERAGE_CACHE_LIMIT
	else:
		_coverage_slots.append(location)
	_coverage[location] = coverage
	return coverage


func _disk(radius: int) -> Array:
	if not _offsets.has(radius):
		var disk: Array[Vector2i] = []
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if x * x + y * y <= radius * radius:
					disk.append(Vector2i(x, y))
		_offsets[radius] = disk
	return _offsets[radius]
