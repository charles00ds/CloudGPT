extends RefCounted
## Frozen Relay's static battlefield data, in the match grid's X/Z coordinates.

const NAME := "Frozen Relay"
const BOUNDS := Rect2i(-80, -80, 160, 160)
const CAMERA_BOUNDS := BOUNDS
const CAMERA_START := Vector2i(-51, -10)
const SEED := 29117
const HOME := Vector2i(-51, -16)
const HOME_SIZE := Vector2i(2, 2)
const EARLY_FLUX := Vector2i(-42, -16)
const CENTER_FLUX := Vector2i(-5, -4)
const EARLY_AMOUNT := 4400
const EXPANSION_AMOUNT := 3600
const CENTER_AMOUNT := 6800

const STARTERS := {
	&"harvester": [Vector2i(-47, -14)],
	&"engineer": [Vector2i(-48, -16)],
	&"rifle": [Vector2i(-49, -12)],
	&"rocket": [Vector2i(-48, -12), Vector2i(-47, -11)],
}
const EXPANSION_FLUX: Array[Vector2i] = [Vector2i(-37, -39), Vector2i(-38, 40)]
const WEST_EXPANSIONS: Array[Rect2i] = [Rect2i(-46, -44, 6, 6), Rect2i(-46, 38, 6, 6)]

# All three continuous roads stay open to ground movement and reserve their
# width from construction. The outer roads lead to separate expansion pads.
const APPROACH_LANES: Array[Rect2i] = [
	Rect2i(-72, -34, 144, 10),
	Rect2i(-72, -7, 144, 14),
	Rect2i(-72, 24, 144, 10),
]
const WEST_RUINS: Array[Rect2i] = [
	Rect2i(-34, -23, 22, 11),
	Rect2i(-11, -20, 13, 9),
	Rect2i(-66, -22, 12, 11),
	Rect2i(-69, 13, 15, 9),
	Rect2i(-32, 12, 15, 10),
	Rect2i(-35, -59, 28, 13),
	Rect2i(-69, -62, 19, 14),
	Rect2i(2, -60, 20, 16),
]


static func opposite(cell: Vector2i) -> Vector2i:
	return -cell - Vector2i.ONE


static func opposing_footprint(area: Rect2i) -> Rect2i:
	return Rect2i(-area.end, area.size)


static func homes() -> Array[Rect2i]:
	var west := Rect2i(HOME, HOME_SIZE)
	return [west, opposing_footprint(west)]


static func ruins() -> Array[Rect2i]:
	return _mirrored(WEST_RUINS)


static func expansion_sites() -> Array[Rect2i]:
	return _mirrored(WEST_EXPANSIONS)


static func deposits() -> Dictionary[Vector2i, int]:
	var result: Dictionary[Vector2i, int] = {
		EARLY_FLUX: EARLY_AMOUNT, opposite(EARLY_FLUX): EARLY_AMOUNT,
		CENTER_FLUX: CENTER_AMOUNT, opposite(CENTER_FLUX): CENTER_AMOUNT,
	}
	for cell in EXPANSION_FLUX:
		result[cell] = EXPANSION_AMOUNT
		result[opposite(cell)] = EXPANSION_AMOUNT
	return result


static func blocked_cells() -> Array[Vector2i]:
	return _mask_cells(ruins())


static func placement_blocked_cells() -> Array[Vector2i]:
	var reserved := ruins()
	reserved.append_array(APPROACH_LANES)
	for cell in deposits():
		reserved.append(Rect2i(cell - Vector2i.ONE, Vector2i(3, 3)))
	return _mask_cells(reserved)


static func minimap_metadata() -> Dictionary:
	return {
		"name": NAME,
		"bounds": BOUNDS,
		"background": Color("#8da9b9"),
		"ruin_color": Color("#283c4a"),
		"lane_color": Color("#547689"),
		"lanes": APPROACH_LANES.duplicate(),
		"ruins": ruins(),
		"homes": homes(),
		"deposits": deposits(),
		"expansions": expansion_sites(),
	}


static func _mirrored(west: Array[Rect2i]) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	for footprint in west:
		result.append(footprint)
		result.append(opposing_footprint(footprint))
	return result


static func _mask_cells(footprints: Array[Rect2i]) -> Array[Vector2i]:
	var mask: Dictionary[Vector2i, bool] = {}
	for footprint in footprints:
		for y in range(footprint.position.y, footprint.end.y):
			for x in range(footprint.position.x, footprint.end.x):
				mask[Vector2i(x, y)] = true
	return mask.keys()
