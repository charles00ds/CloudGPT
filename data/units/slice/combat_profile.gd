extends RefCounted
## Fixed-tick combat tuning for the playable slice.

enum Armor { INFANTRY, LIGHT, HEAVY, STRUCTURE }
enum Weapon { SMALL_ARMS, ROCKET, CANNON, SIEGE }

const MULTIPLIERS := {
	Weapon.SMALL_ARMS: [100, 65, 20, 25],
	Weapon.ROCKET: [60, 100, 120, 80],
	Weapon.CANNON: [65, 100, 100, 90],
	Weapon.SIEGE: [80, 90, 100, 140],
}
const UNITS := {
	&"rifle": {"hp": 100, "armor": Armor.INFANTRY, "weapon": Weapon.SMALL_ARMS, "damage": 12, "range": 5, "seconds": 0.8},
	&"rocket": {"hp": 90, "armor": Armor.INFANTRY, "weapon": Weapon.ROCKET, "damage": 45, "range": 7, "seconds": 2.0},
	&"engineer": {"hp": 100, "armor": Armor.INFANTRY},
	&"harvester": {"hp": 700, "armor": Armor.LIGHT},
}
const REPAIR_RANGE := 1
const REPAIR_INTERVAL := 0.5
const REPAIR_HEALTH := 20
const REPAIR_HEALTH_PER_CREDIT := 2


static func damage(base: int, weapon: Weapon, armor: Armor) -> int:
	return maxi(1, roundi(float(base * MULTIPLIERS[weapon][armor]) / 100.0))
