extends RefCounted
## Construction tuning and the shared unit catalog.

const Profile := preload("res://data/units/slice/combat_profile.gd")

const BUILDINGS := {
	&"command_center": {"name": "Command center", "cost": 2500, "seconds": 60, "hp": 3000, "power": 20, "size": Vector2i(2, 2), "requires": [&"tech_lab"]},
	&"generator": {"name": "Generator", "cost": 500, "seconds": 15, "hp": 700, "power": 100, "size": Vector2i(2, 2), "requires": [&"command_center"]},
	&"refinery": {"name": "Refinery", "cost": 1500, "seconds": 35, "hp": 1500, "power": -30, "size": Vector2i(2, 2), "requires": [&"generator"]},
	&"barracks": {"name": "Barracks", "cost": 600, "seconds": 20, "hp": 900, "power": -10, "size": Vector2i(2, 2), "requires": [&"generator"]},
	&"factory": {"name": "Vehicle factory", "cost": 1800, "seconds": 40, "hp": 1800, "power": -40, "size": Vector2i(3, 2), "requires": [&"refinery"]},
	&"guard_turret": {"name": "Guard turret", "cost": 700, "seconds": 20, "hp": 800, "power": -20, "size": Vector2i(1, 1), "requires": [&"barracks"]},
	&"radar": {"name": "Radar station", "cost": 1000, "seconds": 30, "hp": 900, "power": -30, "size": Vector2i(2, 2), "requires": [&"refinery"]},
	&"tech_lab": {"name": "Tech laboratory", "cost": 1800, "seconds": 45, "hp": 1100, "power": -50, "size": Vector2i(2, 2), "requires": [&"radar", &"factory"]},
	&"repair_depot": {"name": "Repair depot", "cost": 900, "seconds": 25, "hp": 1000, "power": -20, "size": Vector2i(2, 2), "requires": [&"factory"]},
}

const UNITS := Profile.UNITS
const BUILD_ORDER: Array[StringName] = [
	&"generator", &"refinery", &"barracks", &"factory", &"guard_turret",
	&"radar", &"tech_lab", &"repair_depot", &"command_center"
]

static func building_model(kind: StringName) -> String:
	match kind:
		&"factory": return "vehicle_factory"
		&"radar": return "radar_station"
		&"tech_lab": return "tech_laboratory"
		_: return String(kind)
