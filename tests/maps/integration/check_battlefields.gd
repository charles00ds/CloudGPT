extends SceneTree

const Battlefield := preload("res://scenes/match/battlefield.gd")
const Factions := preload("res://data/factions/match_factions.gd")
const Opponent := preload("res://scripts/ai/skirmish_opponent.gd")
const Frozen := preload("res://data/maps/frozen_relay/layout.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id in [Battlefield.DUSTLINE, Battlefield.FROZEN]:
		var map := Battlefield.new(id)
		for difficulty in [Opponent.Difficulty.EASY, Opponent.Difficulty.NORMAL, Opponent.Difficulty.HARD]:
			set_meta(&"skirmish_difficulty", difficulty)
			set_meta(&"skirmish_faction", Factions.FORGE)
			set_meta(&"skirmish_seed", 62417)
			var packed := load(Battlefield.scene_for(map.name)) as PackedScene
			var arena := packed.instantiate()
			root.add_child(arena)
			var simulation: RefCounted = arena.simulation
			var economy: RefCounted = simulation.economy
			_check(arena.battlefield_id == id and simulation.grid.bounds == map.bounds, "The selected map sets the live grid.")
			_check(simulation.seed == 62417 and arena.difficulty == difficulty and simulation._computer.difficulty == difficulty,
				"Seed and difficulty reach the live simulation.")
			_check(economy.faction(1) == Factions.FORGE and economy.faction(2) == Factions.MERIDIAN,
				"Factions reach both bases.")
			var enemy_home := Battlefield.opposite_home(map.home)
			_check(not simulation.fog.is_visible(1, enemy_home), "The initial opposing base is shrouded.")
			for owner in [1, 2]:
				var harvester: RefCounted
				for unit in simulation.units.values():
					if unit.player_id == owner and unit.kind == &"harvester":
						harvester = unit
				_check(harvester != null, "Both sides deploy a harvester.")
				if harvester != null:
					for cell in map.deposits:
						var reachable := false
						for adjacent in simulation.grid.perimeter(Rect2i(cell, Vector2i.ONE)):
							if not simulation.grid.route(harvester.cell, adjacent).is_empty():
								reachable = true
								break
						_check(reachable, "Every field has a reachable approach from each start.")
			if id == Battlefield.FROZEN:
				var road := Vector2i(Frozen.HOME.x, Frozen.APPROACH_LANES[1].position.y)
				_check(simulation.grid.is_walkable(road), "Frozen's approaches remain open to units.")
				_check(not economy.placement_error(1, &"generator", road).is_empty(), "Roads reject construction.")
			arena.free()
	if failures == 0:
		print("IRON_FRONT_BATTLEFIELDS_TESTS_PASSED")
	quit(failures)


func _check(condition: bool, failure: String) -> void:
	if not condition:
		failures += 1
		push_error(failure)
