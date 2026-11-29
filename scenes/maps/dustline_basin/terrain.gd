extends Node3D
## Static presentation for the authored ridges and routes.

const Layout := preload("res://data/maps/dustline_basin/layout.gd")
const BARRIER := preload("res://assets/models/frontier/props/industrial_barrier.glb")
const WRECK := preload("res://assets/models/frontier/props/relay_wreck.glb")


func _ready() -> void:
	_slab(Layout.BOUNDS, -0.12, 0.2, Color("#78604e"))
	_slab(Rect2i(-64, -8, 128, 16), -0.016, 0.02, Color("#987b5e"))
	_slab(Rect2i(-60, -32, 120, 6), -0.015, 0.02, Color("#92765b"))
	_slab(Rect2i(-60, 26, 120, 6), -0.015, 0.02, Color("#92765b"))
	for ridge in Layout.ridges():
		_slab(ridge, 0.36, 0.72, Color("#514638"))
		var top := ridge.grow(-1)
		_slab(top, 0.86, 0.48, Color("#675645"))
	for target in [Layout.HOME, Layout.opposing_footprint(Rect2i(Layout.HOME, Vector2i(2, 2))).position]:
		_slab(Rect2i(target - Vector2i(3, 3), Vector2i(8, 8)), -0.003, 0.015, Color("#a18762"))
	for point in [Vector2i(-19, -13), Vector2i(0, -13), Vector2i(18, -43)]:
		_prop(BARRIER, point, 0.73, false)
		_prop(BARRIER, Layout.opposite(point), 0.73, true)
	for point in [Vector2i(-45, -23), Vector2i(-13, 12)]:
		_prop(WRECK, point, 0.73, false)
		_prop(WRECK, Layout.opposite(point), 0.73, true)


func _slab(area: Rect2i, elevation: float, height: float, color: Color) -> void:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = 0.94
	var block := BoxMesh.new()
	block.size = Vector3(area.size.x, height, area.size.y)
	block.material = surface
	var view := MeshInstance3D.new()
	view.mesh = block
	view.position = Vector3(area.position.x + area.size.x * 0.5 - 0.5, elevation, area.position.y + area.size.y * 0.5 - 0.5)
	add_child(view)


func _prop(asset: PackedScene, cell: Vector2i, lift: float, reverse: bool) -> void:
	var view := asset.instantiate() as Node3D
	view.position = Vector3(cell.x, lift, cell.y)
	view.rotation.y = PI if reverse else 0.0
	add_child(view)
