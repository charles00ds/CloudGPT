extends SceneTree

const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const Profile := preload("res://data/units/slice/combat_profile.gd")
const Catalog := preload("res://data/buildings/match_catalog.gd")
const EconomyView := preload("res://scenes/buildings/arena_economy.gd")
const Factions := preload("res://data/factions/match_factions.gd")
const Fog := preload("res://scripts/fog/match_fog.gd")
const FogTexture := preload("res://scripts/fog/fog_texture.gd")
const Command := preload("res://scripts/commands/match_command.gd")
const Outcome := preload("res://scripts/simulation/outcomes/match_outcome.gd")

var failures := 0


func _initialize() -> void:
	_rosters()
	_fog_and_siege()
	_power()
	_win(Factions.MERIDIAN, &"pulse_artillery")
	_win(Factions.FORGE, &"siege_crawler")
	if failures == 0:
		print("IRON_FRONT_ROSTERS_TECH_FOG_PASS")
	quit(failures)


func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		failures += 1


func _rosters() -> void:
	var game := Simulation.new(Rect2i(0, 0, 45, 35), [], 1)
	game.economy.start_player(1, Vector2i(1, 1), Factions.MERIDIAN)
	game.economy.start_player(2, Vector2i(40, 30), Factions.FORGE)
	var expected := {
		Factions.MERIDIAN: [&"rifle", &"rocket", &"engineer", &"harvester", &"scout_rover", &"lance_tank", &"pulse_artillery"],
		Factions.FORGE: [&"rifle", &"rocket", &"engineer", &"harvester", &"bulwark_tank", &"crusher_carrier", &"siege_crawler"],
	}
	for side: StringName in expected:
		var roster: Array[StringName] = []
		for kind: StringName in Profile.UNITS:
			if Profile.available_to(kind, side):
				roster.append(kind)
				var path := "res://assets/models/%s/units/%s.glb" % [side, Profile.UNITS[kind].model]
				_check(ResourceLoader.exists(path), "Missing production model for %s" % kind)
		_check(roster == expected[side], "Incorrect faction roster for %s" % side)
	_check(Profile.UNITS[&"scout_rover"].speed > Profile.UNITS[&"crusher_carrier"].speed, "Meridian scout is faster")
	_check(Profile.UNITS[&"bulwark_tank"].hp > Profile.UNITS[&"lance_tank"].hp, "Forge frontline armor is tougher")
	_check(Catalog.BUILDINGS[&"repair_depot"].hp == 1000, "Repair depot uses GDD balance")
	game.economy.add_ready_structure(1, &"factory", Vector2i(1, 4))
	var factory := game.economy.training_site(1, &"pulse_artillery")
	_check(game.economy.training_error(1, factory, &"pulse_artillery") == "Requires Tech laboratory", "Missing tier displayed")
	_check(game.economy.training_error(1, factory, &"bulwark_tank") == "Forge Directorate only", "Opponent unit rejected server-side")
	_check(game.economy.building_requirement(1, &"tech_lab") == "Requires Radar station", "Radar required for technology")
	game.enable_skirmish(1, 2, false, true)
	var sidebar := EconomyView.new()
	sidebar.initialize(game, 1)
	var siege: Button = sidebar._train_buttons[&"pulse_artillery"]
	_check(siege.disabled and siege.tooltip_text.contains("Tier 3"), "Disabled specialist describes its tier")
	_check(siege.tooltip_text.contains("Unavailable: Requires Tech laboratory"), "Disabled specialist displays missing tech")
	_check(not sidebar._train_buttons.has(&"siege_crawler"), "Opponent specialist is absent from the faction menu")
	sidebar.free()


func _fog_and_siege() -> void:
	var ridge: Array[Vector2i] = [Vector2i(8, 4), Vector2i(8, 5), Vector2i(8, 6), Vector2i(8, 7)]
	var game := Simulation.new(Rect2i(0, 0, 40, 28), ridge, 1)
	game.economy.start_player(1, Vector2i(1, 1), Factions.MERIDIAN)
	game.economy.start_player(2, Vector2i(35, 22), Factions.FORGE)
	game.add_unit(1, 1, Vector2i(6, 6), &"pulse_artillery")
	game.add_unit(2, 2, Vector2i(11, 6), &"harvester")
	game.add_unit(3, 2, Vector2i(6, 8), &"harvester")
	game.enable_skirmish(1, 2, false, true)
	_check(game.fog.is_visible(1, Vector2i(8, 6)), "Terrain endpoint is visible")
	_check(not game.grid.has_line_of_sight(Vector2i(6, 6), Vector2i(11, 6)), "Terrain blocks line of sight")
	_check(game.fog.state_at(1, Vector2i(11, 6)) == Fog.State.UNEXPLORED, "Terrain shrouds targets")
	_check(game.fog.is_visible(2, Vector2i(11, 6)), "Fog state is separate per side")
	var texture := FogTexture.new(game, 1)
	var scout_cell := Vector2i(23, 8)
	_check(texture._image.get_pixelv(scout_cell).a > 0.99, "New fog texture starts unexplored behind sight")
	var unseen := Command.new(1, [1], Command.Kind.ATTACK_UNIT, Vector2i(11, 6), 1, &"", 2)
	_check(game.combat.issue(unseen) == "Target is outside friendly sight", "Hidden units cannot be targeted by ID")
	game.advance()
	_check(game.units[2].hp == 700 and game.units[3].hp == 700, "Artillery cannot attack through terrain or inside minimum range")
	game.add_unit(4, 1, Vector2i(15, 8), &"scout_rover")
	game.advance()
	_check(game.fog.is_visible(1, scout_cell), "Scout reveals the area")
	texture.refresh()
	_check(texture._image.get_pixelv(scout_cell).a < 0.01, "Texture updates new visibility")
	game.units.erase(4)
	game.occupied.erase(Vector2i(15, 8))
	game.advance()
	_check(game.fog.state_at(1, scout_cell) == Fog.State.EXPLORED, "Exploration persists when a scout leaves")
	texture.refresh()
	var explored_alpha := texture._image.get_pixelv(scout_cell).a
	_check(explored_alpha > 0.50 and explored_alpha < 0.65, "Texture re-shrouds only an explored cell")
	_check(game.fog.state_at(1, Vector2i(33, 9)) == Fog.State.UNEXPLORED, "Never observed terrain stays shrouded")


func _power() -> void:
	var game := Simulation.new(Rect2i(0, 0, 30, 24), [], 1)
	game.economy.start_player(1, Vector2i(1, 1))
	game.economy.start_player(2, Vector2i(27, 21), Factions.FORGE)
	game.economy.add_ready_structure(1, &"barracks", Vector2i(1, 4))
	game.economy.add_ready_structure(1, &"guard_turret", Vector2i(5, 5))
	game.add_unit(1, 2, Vector2i(8, 5), &"harvester")
	game.enable_skirmish(1, 2, false, true)
	var barracks := game.economy.training_site(1, &"rifle")
	game.enqueue(Command.new(1, [], Command.Kind.TRAIN, Vector2i.ZERO, 1, &"rifle", barracks))
	game.advance()
	var job: RefCounted = game.economy.jobs.values()[0]
	_check(job.work_done == 1 and game.units[1].hp == 700, "Low power halves production and disables the defense")
	game.economy.add_ready_structure(1, &"generator", Vector2i(1, 7))
	game.advance()
	_check(job.work_done == 3 and game.units[1].hp < 700, "Restored power resumes normal production and defense")


func _win(side: StringName, siege: StringName) -> void:
	var game := Simulation.new(Rect2i(0, 0, 32, 24), [], 100)
	game.economy.start_player(1, Vector2i(1, 1), side)
	game.economy.start_player(2, Vector2i(20, 10), Factions.opponent(side))
	game.economy.add_ready_structure(1, &"generator", Vector2i(1, 4))
	game.economy.add_ready_structure(1, &"generator", Vector2i(1, 7))
	game.economy.add_ready_structure(1, &"factory", Vector2i(4, 4))
	game.economy.add_ready_structure(1, &"tech_lab", Vector2i(4, 8))
	game.economy.add_ready_structure(2, &"barracks", Vector2i(20, 14))
	game.add_unit(1, 1, Vector2i(15, 9), &"rifle")
	game.enable_skirmish(1, 2, false, true)
	var factory := game.economy.training_site(1, siege)
	_check(game.economy.training_error(1, factory, siege).is_empty(), "Completed tech unlocks faction siege")
	game.enqueue(Command.new(1, [], Command.Kind.TRAIN, Vector2i.ZERO, 1, siege, factory))
	for ticks in range(1, 5801):
		game.advance()
		if not game.units.has(2):
			continue
		if game.outcome != Outcome.State.ACTIVE:
			break
		var attacker := game.units[2]
		if attacker.order in [Command.Kind.ATTACK_UNIT, Command.Kind.ATTACK_STRUCTURE]:
			continue
		for target in game.economy.structures.values():
			if target.player_id == 2 and game.fog.area_visible(1, target.footprint):
				game.enqueue(Command.new(1, [attacker.id], Command.Kind.ATTACK_STRUCTURE, target.footprint.position, game.tick + 1, &"", target.id))
				break
	_check(game.outcome == Outcome.State.VICTORY, "%s can train siege and win a two-objective skirmish" % side)
	if game.outcome == Outcome.State.VICTORY:
		print("IRON_FRONT_FACTION_VICTORY=", side)
