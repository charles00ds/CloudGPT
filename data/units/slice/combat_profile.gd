extends RefCounted
## Roster definitions shared by production, simulation and presentation.

enum Armor { INFANTRY, LIGHT, HEAVY, STRUCTURE }
enum Weapon { SMALL_ARMS, ROCKET, CANNON, SIEGE }

const MULTIPLIERS := {
	Weapon.SMALL_ARMS: [100, 65, 20, 25],
	Weapon.ROCKET: [60, 100, 120, 80],
	Weapon.CANNON: [65, 100, 100, 90],
	Weapon.SIEGE: [80, 90, 100, 140],
}
const UNITS := {
	&"rifle": {
		"name": "Rifle squad", "cost": 200, "build_seconds": 6, "producer": &"barracks", "tier": 1,
		"role": "General-purpose infantry", "model": "rifle_squad", "speed": 3.5, "sight": 8, "hp": 100,
		"armor": Armor.INFANTRY, "weapon": Weapon.SMALL_ARMS, "damage": 12, "range": 5, "seconds": 0.8,
	},
	&"rocket": {
		"name": "Rocket infantry", "cost": 350, "build_seconds": 10, "producer": &"barracks", "tier": 1,
		"role": "Anti-armor infantry", "model": "rocket_infantry", "speed": 3.0, "sight": 9, "hp": 90,
		"armor": Armor.INFANTRY, "weapon": Weapon.ROCKET, "damage": 45, "range": 7, "seconds": 2.0,
	},
	&"engineer": {
		"name": "Engineer", "cost": 400, "build_seconds": 12, "producer": &"barracks", "tier": 1,
		"role": "Repairs friendly structures", "model": "engineer", "speed": 3.0, "sight": 7, "hp": 100,
		"armor": Armor.INFANTRY,
	},
	&"harvester": {
		"name": "Harvester", "cost": 900, "build_seconds": 25, "producer": &"factory", "tier": 1,
		"role": "Collects and delivers Flux", "model": "harvester", "speed": 4.0, "sight": 7, "hp": 700,
		"armor": Armor.LIGHT,
	},
	&"scout_rover": {
		"name": "Scout rover", "faction": &"meridian", "cost": 450, "build_seconds": 12, "producer": &"factory",
		"tier": 2, "role": "Fast reconnaissance", "model": "scout_rover", "speed": 7.0, "sight": 14,
		"hp": 220, "armor": Armor.LIGHT, "weapon": Weapon.SMALL_ARMS, "damage": 18, "range": 5,
		"seconds": 0.6,
	},
	&"lance_tank": {
		"name": "Lance tank", "faction": &"meridian", "cost": 900, "build_seconds": 22, "producer": &"factory",
		"tier": 2, "role": "Mobile ranged armor", "model": "lance_tank", "speed": 5.0, "sight": 9,
		"hp": 550, "armor": Armor.HEAVY, "weapon": Weapon.CANNON, "damage": 65, "range": 7,
		"seconds": 1.5,
	},
	&"pulse_artillery": {
		"name": "Pulse artillery", "faction": &"meridian", "cost": 1400, "build_seconds": 35, "producer": &"factory",
		"requires": [&"tech_lab"], "tier": 3, "role": "Long-range structure siege", "model": "pulse_artillery", "speed": 3.0,
		"sight": 10, "hp": 350, "armor": Armor.LIGHT, "weapon": Weapon.SIEGE, "damage": 130,
		"minimum_range": 3, "range": 12, "seconds": 3.5,
	},
	&"bulwark_tank": {
		"name": "Bulwark tank", "faction": &"forge", "cost": 1100, "build_seconds": 26, "producer": &"factory",
		"tier": 2, "role": "Durable frontline armor", "model": "bulwark_tank", "speed": 3.5, "sight": 8,
		"hp": 850, "armor": Armor.HEAVY, "weapon": Weapon.CANNON, "damage": 85, "range": 6,
		"seconds": 2.0,
	},
	&"crusher_carrier": {
		"name": "Crusher carrier", "faction": &"forge", "cost": 700, "build_seconds": 18, "producer": &"factory",
		"tier": 2, "role": "Sustained anti-infantry fire", "model": "crusher_carrier", "speed": 4.0, "sight": 8,
		"hp": 450, "armor": Armor.LIGHT, "weapon": Weapon.SMALL_ARMS, "damage": 25, "range": 5,
		"seconds": 0.5,
	},
	&"siege_crawler": {
		"name": "Siege crawler", "faction": &"forge", "cost": 1600, "build_seconds": 40, "producer": &"factory",
		"requires": [&"tech_lab"], "tier": 3, "role": "Heavy structure siege", "model": "siege_crawler", "speed": 2.5,
		"sight": 9, "hp": 650, "armor": Armor.HEAVY, "weapon": Weapon.SIEGE, "damage": 180,
		"minimum_range": 3, "range": 11, "seconds": 4.5,
	},
}
const GUARD_TURRET := {"weapon": Weapon.CANNON, "damage": 45, "range": 7, "seconds": 1.5}
const REPAIR_RANGE := 1
const REPAIR_INTERVAL := 0.5
const REPAIR_HEALTH := 20
const REPAIR_HEALTH_PER_CREDIT := 2


static func damage(base: int, weapon: Weapon, armor: Armor) -> int:
	return maxi(1, roundi(float(base * MULTIPLIERS[weapon][armor]) / 100.0))


static func available_to(kind: StringName, faction: StringName) -> bool:
	return UNITS.has(kind) and UNITS[kind].get("faction", faction) == faction
