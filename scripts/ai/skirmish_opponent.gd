extends RefCounted
## Utility-driven opponent using the simulation's normal command path.

const Command := preload("res://scripts/commands/match_command.gd")
const Unit := preload("res://scripts/simulation/match_unit.gd")
const Structure := preload("res://scripts/construction/match_structure.gd")
const Economy := preload("res://scripts/economy/match_economy.gd")
const HarvestOrder := preload("res://scripts/economy/match_harvest_order.gd")
const Fog := preload("res://scripts/fog/match_fog.gd")
const Grid := preload("res://scripts/navigation/match_grid.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Catalog := preload("res://data/buildings/match_catalog.gd")
const Outcome := preload("res://scripts/simulation/outcomes/match_outcome.gd")

enum Difficulty { EASY, NORMAL, HARD }

const DIFFICULTY_NAMES := ["Easy", "Normal", "Hard"]
const DECISION_SECONDS := [2.0, 1.0, 0.5]
const ATTACK_SECONDS := [35, 22, 16]
const WAVE_SIZE := [3, 6, 10]
const SCOUT_SECONDS := [18, 13, 8]
const BUILDINGS: Array[StringName] = [
	&"generator", &"refinery", &"barracks", &"factory", &"guard_turret", &"radar", &"tech_lab",
]

var player_id: int
var enemy_id: int
var difficulty: Difficulty
var _tick_rate: int
var _decision_ticks: int
var _seed: int
var _known_deposits: Dictionary[Vector2i, bool] = {}
var _harvest_positions: Dictionary[int, Vector2i] = {}
var _blocked_deposits: Dictionary[int, Vector2i] = {}
var _harvest_progress: Dictionary[int, int] = {}
var _scout_sector := 0
var _next_scout := 0


func _init(own: int, enemy: int, tick_rate: int, level: Difficulty = Difficulty.NORMAL, seed: int = 0) -> void:
	player_id = own
	enemy_id = enemy
	difficulty = level
	_tick_rate = tick_rate
	_decision_ticks = maxi(1, roundi(tick_rate * DECISION_SECONDS[difficulty]))
	_seed = seed


static func difficulty_for(name: String) -> Difficulty:
	match name:
		"Easy": return Difficulty.EASY
		"Hard": return Difficulty.HARD
		_: return Difficulty.NORMAL


func orders(tick: int, economy: Economy, grid: Grid, units: Dictionary[int, Unit], fog: Fog) -> Array[Command]:
	var result: Array[Command] = []
	if tick % _decision_ticks != 0:
		return result

	var army: Array[Unit] = []
	var workers: Array[Unit] = []
	var visible_enemy: Array[Unit] = []
	for unit in units.values():
		if unit.player_id == player_id:
			if unit.kind == &"harvester":
				workers.append(unit)
			elif Profile.UNITS.get(unit.kind, {}).has("damage"):
				army.append(unit)
		elif unit.player_id == enemy_id and fog.is_visible(player_id, unit.cell):
			visible_enemy.append(unit)
	var home := _home(economy)
	if home == null:
		return result
	var threat := _base_threat(economy, visible_enemy)
	var armor := 0
	for enemy in visible_enemy:
		if Profile.UNITS.get(enemy.kind, {}).get("armor") == Profile.Armor.HEAVY:
			armor += 1

	_manage_harvest(tick, economy, grid, workers, fog, result)
	var credits := _construct(tick, economy, grid, fog, home, workers.size(), threat, result)
	_manage_production(tick, economy, workers.size(), armor, threat != null, credits, result)
	_command_army(tick, economy, grid, fog, home, army, threat, result)
	return result


func _home(economy: Economy) -> Structure:
	var center := economy.producer(player_id, &"command_center")
	if center != 0:
		return economy.structures[center]
	for building in economy.structures.values():
		if building.player_id == player_id and building.ready and building.kind in Outcome.OBJECTIVES:
			return building
	return null


func _construct(tick: int, economy: Economy, grid: Grid, fog: Fog, home: Structure, miners: int, threat: Unit, result: Array[Command]) -> int:
	var balance := economy.balance(player_id)
	if not economy.construction_queues.get(player_id, []).is_empty():
		return balance
	var priorities: Dictionary[StringName, int] = {
		&"generator": 100, &"refinery": 95, &"barracks": 85,
		&"factory": 82 if miners == 0 else 46, &"guard_turret": 72 if threat != null else 0,
		&"radar": 34, &"tech_lab": 30,
	}
	var options := BUILDINGS.duplicate()
	options.sort_custom(func(a: StringName, b: StringName) -> bool: return priorities[a] > priorities[b])
	for kind: StringName in options:
		var has_building := economy.producer(player_id, kind) != 0
		var additional_generator := kind == &"generator" and not economy.has_power(player_id)
		if priorities[kind] == 0 or (has_building and not additional_generator):
			continue
		if not economy.building_requirement(player_id, kind).is_empty():
			continue
		if kind in [&"radar", &"tech_lab"] and (difficulty == Difficulty.EASY or not fog.tracks(player_id)):
			continue
		if miners == 0 and economy.producer(player_id, &"factory") != 0 and not additional_generator:
			if balance - int(Catalog.BUILDINGS[kind].cost) < int(Profile.UNITS[&"harvester"].cost):
				continue
		var anchor := threat.cell if kind == &"guard_turret" else home.footprint.position
		var site := _construction_site(economy, grid, fog, kind, anchor, 12)
		if grid.bounds.has_point(site):
			result.append(Command.new(player_id, [], Command.Kind.CONSTRUCT, site, tick, kind))
			return balance - int(Catalog.BUILDINGS[kind].cost)
	if difficulty != Difficulty.EASY and miners > 0 and balance >= 2300:
		var site := _expansion_site(economy, grid, fog)
		if grid.bounds.has_point(site):
			result.append(Command.new(player_id, [], Command.Kind.CONSTRUCT, site, tick, &"refinery"))
			return balance - int(Catalog.BUILDINGS[&"refinery"].cost)
	return balance


func _construction_site(economy: Economy, grid: Grid, fog: Fog, kind: StringName, anchor: Vector2i, radius: int) -> Vector2i:
	var footprint: Vector2i = Catalog.BUILDINGS[kind].size
	for cell in grid.formation_cells(anchor, radius):
		if economy.placement_error(player_id, kind, cell).is_empty() and fog.area_fully_visible(player_id, Rect2i(cell, footprint)):
			return cell
	return grid.bounds.end


func _expansion_site(economy: Economy, grid: Grid, fog: Fog) -> Vector2i:
	var refineries: Array[Vector2i] = []
	for building in economy.structures.values():
		if building.player_id == player_id and building.kind == &"refinery":
			refineries.append(building.footprint.get_center())
	if refineries.size() != 1:
		return grid.bounds.end
	for cell in _known_deposits:
		if _known_deposits[cell] and cell.distance_squared_to(refineries[0]) > 144:
			var site := _construction_site(economy, grid, fog, &"refinery", cell, 5)
			if grid.bounds.has_point(site):
				return site
	return grid.bounds.end


func _manage_harvest(tick: int, economy: Economy, grid: Grid, workers: Array[Unit], fog: Fog, result: Array[Command]) -> void:
	for cell in economy.deposits:
		if fog.is_visible(player_id, cell):
			_known_deposits[cell] = economy.deposits[cell] > 0
	var live: Dictionary[int, bool] = {}
	for worker in workers:
		var id := worker.id
		live[id] = true
		var order := economy.harvest_orders.get(id) as HarvestOrder
		if _harvest_positions.get(id, grid.bounds.end) != worker.cell:
			_harvest_positions[id] = worker.cell
			_harvest_progress[id] = tick
			_blocked_deposits.erase(id)
		if order != null:
			if worker.flux_cargo > 0 or order.loading_ticks > 0 or order.unloading_ticks > 0:
				_harvest_progress[id] = tick
				continue
			if tick - int(_harvest_progress.get(id, tick)) <= 5 * _tick_rate:
				continue
			_blocked_deposits[id] = order.deposit
		var deposit := _nearest_deposit(worker.cell, grid, _blocked_deposits.get(id, grid.bounds.end))
		if grid.bounds.has_point(deposit):
			_harvest_progress[id] = tick
			result.append(Command.new(player_id, [id], Command.Kind.HARVEST, deposit, tick))
	for id in _harvest_positions.keys():
		if not live.has(id):
			_harvest_positions.erase(id)
			_harvest_progress.erase(id)
			_blocked_deposits.erase(id)


func _nearest_deposit(from: Vector2i, grid: Grid, recently_blocked: Vector2i) -> Vector2i:
	var best := grid.bounds.end
	var shortest := 2147483647
	for cell in _known_deposits:
		if not _known_deposits[cell] or cell == recently_blocked or cell.distance_to(from) >= shortest:
			continue
		for adjacent in grid.perimeter(Rect2i(cell, Vector2i.ONE)):
			var path := grid.route(from, adjacent)
			if not path.is_empty() and path.size() < shortest:
				best = cell
				shortest = path.size()
	return best


func _manage_production(tick: int, economy: Economy, miners: int, enemy_armor: int, threatened: bool, credits: int, result: Array[Command]) -> void:
	if miners == 0:
		_train(tick, economy, &"harvester", credits, result)
		return
	var total := economy.population(player_id)
	var infantry := &"rifle"
	if enemy_armor > 0 or total % 3 == 0:
		infantry = &"rocket"
	# Keep expansion affordable without leaving the base undefended.
	if total < WAVE_SIZE[difficulty] + miners or threatened or credits >= 2000:
		credits = _train(tick, economy, infantry, credits, result)
	if difficulty == Difficulty.EASY or credits < 900:
		return
	var preferred: StringName
	var best_score := 0
	var faction := economy.faction(player_id)
	for kind: StringName in Profile.UNITS:
		var info: Dictionary = Profile.UNITS[kind]
		if info.tier < 2 or not Profile.available_to(kind, faction) or credits < info.cost:
			continue
		var site := economy.training_site(player_id, kind)
		if not economy.training_error(player_id, site, kind).is_empty():
			continue
		var weapon: int = info.weapon
		var scouting := int(info.sight) if difficulty == Difficulty.HARD else 0
		var score: int = info.tier * 6 + scouting
		if enemy_armor > 0 and weapon == Profile.Weapon.CANNON:
			score += 16
		if threatened and weapon == Profile.Weapon.SIEGE:
			score -= 8
		if score > best_score:
			preferred = kind
			best_score = score
	if not preferred.is_empty():
		_train(tick, economy, preferred, credits, result)


func _train(tick: int, economy: Economy, kind: StringName, credits: int, result: Array[Command]) -> int:
	var cost: int = Profile.UNITS[kind].cost
	var producer := economy.training_site(player_id, kind)
	if credits >= cost and producer != 0 and economy.structures[producer].queue.is_empty() and economy.training_error(player_id, producer, kind).is_empty():
		result.append(Command.new(player_id, [], Command.Kind.TRAIN, Vector2i.ZERO, tick, kind, producer))
		return credits - cost
	return credits


func _base_threat(economy: Economy, visible_enemy: Array[Unit]) -> Unit:
	var threat: Unit
	var nearest := 256
	for building in economy.structures.values():
		if building.player_id != player_id or not building.ready:
			continue
		for unit in visible_enemy:
			var distance := unit.cell.distance_squared_to(building.footprint.get_center())
			if distance < nearest:
				threat = unit
				nearest = distance
	return threat


func _command_army(tick: int, economy: Economy, grid: Grid, fog: Fog, home: Structure, army: Array[Unit], threat: Unit, result: Array[Command]) -> void:
	if army.is_empty():
		return
	if threat != null:
		_order_attack(tick, army, threat.id, threat.cell, Command.Kind.ATTACK_UNIT, result)
		return
	var target: Structure
	for candidate in economy.structures.values():
		if candidate.player_id == enemy_id and candidate.kind in Outcome.OBJECTIVES and fog.area_visible(player_id, candidate.footprint):
			if target == null or candidate.footprint.position.distance_squared_to(home.footprint.position) < target.footprint.position.distance_squared_to(home.footprint.position):
				target = candidate
	if target != null and tick >= ATTACK_SECONDS[difficulty] * _tick_rate:
		_order_attack(tick, army.slice(0, WAVE_SIZE[difficulty]), target.id, target.footprint.position, Command.Kind.ATTACK_STRUCTURE, result)
		return
	if tick < ATTACK_SECONDS[difficulty] * _tick_rate or tick < _next_scout:
		return

	# Search the opposing half without reading any hidden objectives or units.
	var center := home.footprint.get_center()
	var far_side := grid.bounds.position + grid.bounds.end - Vector2i.ONE - center
	var offset := maxi(5, grid.bounds.size.y / 5)
	var sectors: Array[Vector2i] = [
		far_side, far_side + Vector2i(0, offset), far_side - Vector2i(0, offset),
		grid.bounds.get_center(), grid.bounds.get_center() + Vector2i(0, offset),
		grid.bounds.get_center() - Vector2i(0, offset),
	]
	var cycle := _scout_sector % sectors.size()
	var sector := 0 if cycle == 0 else 1 + posmod(_seed + cycle - 1, sectors.size() - 1)
	var rally := sectors[sector].clamp(grid.bounds.position, grid.bounds.end - Vector2i.ONE)
	var idle: Array[Unit] = []
	for member in army:
		if member.path.is_empty():
			idle.append(member)
	if idle.is_empty():
		return
	if difficulty == Difficulty.HARD:
		idle.sort_custom(func(a: Unit, b: Unit) -> bool: return Profile.UNITS[a.kind].sight > Profile.UNITS[b.kind].sight)
	_scout_sector += 1
	_next_scout = tick + SCOUT_SECONDS[difficulty] * _tick_rate
	for point in grid.formation_cells(rally, 10).slice(0, 20):
		var reachable: Array[int] = []
		for member in idle:
			if not grid.route(member.cell, point).is_empty():
				reachable.append(member.id)
				if reachable.size() >= WAVE_SIZE[difficulty]:
					break
		if not reachable.is_empty():
			result.append(Command.new(player_id, reachable, Command.Kind.ATTACK_MOVE, point, tick))
			return


func _order_attack(tick: int, members: Array[Unit], target_id: int, cell: Vector2i, kind: Command.Kind, result: Array[Command]) -> void:
	for member in members:
		if member.order != kind or member.target_id != target_id:
			result.append(Command.new(player_id, [member.id], kind, cell, tick, &"", target_id))
