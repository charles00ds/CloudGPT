extends RefCounted
## The M1 construction and production tuning used by simulation and presentation.

const BUILDINGS := {
	&"command_center": {"name": "Command center", "cost": 2500, "seconds": 60, "hp": 3000, "power": 20, "size": Vector2i(2, 2), "requires": [&"tech_lab"]},
	&"generator": {"name": "Generator", "cost": 500, "seconds": 15, "hp": 700, "power": 100, "size": Vector2i(2, 2), "requires": [&"command_center"]},
	&"refinery": {"name": "Refinery", "cost": 1500, "seconds": 35, "hp": 1500, "power": -30, "size": Vector2i(2, 2), "requires": [&"generator"]},
	&"barracks": {"name": "Barracks", "cost": 600, "seconds": 20, "hp": 900, "power": -10, "size": Vector2i(2, 2), "requires": [&"generator"]},
	&"factory": {"name": "Vehicle factory", "cost": 1800, "seconds": 40, "hp": 1800, "power": -40, "size": Vector2i(3, 2), "requires": [&"refinery"]},
	&"guard_turret": {"name": "Guard turret", "cost": 700, "seconds": 20, "hp": 800, "power": -20, "size": Vector2i(1, 1), "requires": [&"barracks"]},
	&"radar": {"name": "Radar station", "cost": 1000, "seconds": 30, "hp": 900, "power": -30, "size": Vector2i(2, 2), "requires": [&"refinery"]},
	&"tech_lab": {"name": "Tech laboratory", "cost": 1800, "seconds": 45, "hp": 1100, "power": -50, "size": Vector2i(2, 2), "requires": [&"radar", &"factory"]},
	&"repair_depot": {"name": "Repair depot", "cost": 900, "seconds": 25, "hp": 900, "power": -20, "size": Vector2i(2, 2), "requires": [&"factory"]},
}

const UNITS := {
	&"rifle": {"name": "Rifle squad", "cost": 200, "seconds": 6, "producer": &"barracks", "speed": 3.5},
	&"rocket": {"name": "Rocket infantry", "cost": 350, "seconds": 10, "producer": &"barracks", "speed": 3.0},
	&"engineer": {"name": "Engineer", "cost": 400, "seconds": 12, "producer": &"barracks", "speed": 3.0},
	&"harvester": {"name": "Harvester", "cost": 900, "seconds": 25, "producer": &"factory", "speed": 4.0},
}
