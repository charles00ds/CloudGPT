extends RefCounted

const Fog := preload("res://scripts/fog/match_fog.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const COLORS := [Color("#050b13"), Color(0.035, 0.07, 0.12, 0.58), Color.TRANSPARENT]

var texture: ImageTexture
var _simulation: Simulation
var _player: int
var _image: Image
var _revision := -1


func _init(simulation: Simulation, player: int) -> void:
	_simulation = simulation
	_player = player
	var bounds := simulation.grid.bounds
	_image = Image.create(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGBA8)
	_image.fill(COLORS[Fog.State.UNEXPLORED])
	texture = ImageTexture.create_from_image(_image)

	refresh()


func refresh() -> void:
	if _simulation.fog.revision == _revision:
		return
	_revision = _simulation.fog.revision
	var bounds := _simulation.grid.bounds
	for y in range(bounds.size.y):
		for x in range(bounds.size.x):
			var cell := bounds.position + Vector2i(x, y)
			_image.set_pixel(x, y, COLORS[_simulation.fog.state_at(_player, cell)])
	texture.update(_image)
