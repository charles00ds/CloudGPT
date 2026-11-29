extends RefCounted
## Coordinates, resource quantities and terrain shared by the battlefield and overview.

const NAME := "Dustline Basin"
const BOUNDS := Rect2i(-64, -64, 128, 128)
const SEED := 18081
const HOME := Vector2i(-34, 4)
const CAMERA_START := Vector2i(-28, 0)
const EARLY_FLUX := Vector2i(-28, -5)
const FLANK_FLUX := Vector2i(-40, -13)
const CENTER_FLUX := Vector2i(-3, -2)
const EARLY_AMOUNT := 4000
const FLANK_AMOUNT := 3000
const CENTER_AMOUNT := 6500

# The opposing half is a 180-degree rotation about the shared middle of the grid.
const WEST_RIDGES: Array[Rect2i] = [
	Rect2i(-24, -15, 20, 4), Rect2i(-3, -15, 13, 4),
	Rect2i(-18, 11, 8, 4), Rect2i(-47, -25, 10, 5),
	Rect2i(-54, 10, 9, 7), Rect2i(-58, -48, 28, 9),
	Rect2i(-22, -47, 23, 8), Rect2i(13, -48, 36, 11),
]
const STARTERS := {
	&"harvester": [Vector2i(-29, -2)],
	&"rocket": [Vector2i(-29, 5), Vector2i(-27, 6)],
	&"rifle": [Vector2i(-27, 4)],
	&"engineer": [Vector2i(-32, 2)],
}


static func opposite(cell: Vector2i) -> Vector2i:
	return -cell - Vector2i.ONE


static func opposing_footprint(area: Rect2i) -> Rect2i:
	return Rect2i(-area.end, area.size)


static func ridges() -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	for ridge in WEST_RIDGES:
		result.append(ridge)
		result.append(opposing_footprint(ridge))
	return result


static func blocked_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for ridge in ridges():
		for y in range(ridge.position.y, ridge.end.y):
			for x in range(ridge.position.x, ridge.end.x):
				result.append(Vector2i(x, y))
	return result


static func deposits() -> Dictionary[Vector2i, int]:
	return {
		EARLY_FLUX: EARLY_AMOUNT, opposite(EARLY_FLUX): EARLY_AMOUNT,
		FLANK_FLUX: FLANK_AMOUNT, opposite(FLANK_FLUX): FLANK_AMOUNT,
		CENTER_FLUX: CENTER_AMOUNT, opposite(CENTER_FLUX): CENTER_AMOUNT,
	}
