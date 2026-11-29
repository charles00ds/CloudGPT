extends Node3D
## Static terrain only. Match setup owns units, deposits and the game camera.

const Fog := preload("res://scripts/fog/match_fog.gd")
const TerrainShroud := preload("res://scripts/fog/terrain_shroud.gd")
const Layout := preload("res://data/maps/frozen_relay/layout.gd")
const BARRIER := preload("res://assets/models/frontier/props/industrial_barrier.glb")
const WRECK := preload("res://assets/models/frontier/props/relay_wreck.glb")

const ICE := Color("#a0bbc8")
const SNOW := Color("#cee0e8")
const ROAD := Color("#617d90")
const ROAD_EDGE := Color("#9db4be")
const PAD := Color("#7896a4")
const STEEL := Color("#354856")
const WALL_CAP := Color("#617581")
const RUST := Color("#bb754c")
const FLUX_MARKER := Color("#be9b52")

var _materials: Dictionary[Color, StandardMaterial3D] = {}
var _props: Dictionary[Vector2i, Node3D] = {}
var _fog_revision := -1


func setup_fog(texture: Texture2D) -> void:
	TerrainShroud.apply(self, Layout.BOUNDS, texture)


func update_fog(fog: Fog, player: int) -> void:
	if _fog_revision == fog.revision:
		return
	_fog_revision = fog.revision
	for cell in _props:
		_props[cell].visible = fog.state_at(player, cell) != Fog.State.UNEXPLORED


func _ready() -> void:
	_slab(Layout.BOUNDS, -0.14, 0.22, ICE)
	for drift in [
		Rect2i(-73, -76, 62, 9), Rect2i(-8, -76, 73, 10),
		Rect2i(-74, -47, 28, 10), Rect2i(-22, -45, 28, 8),
	]:
		_slab(drift, -0.022, 0.02, SNOW)
		_slab(Layout.opposing_footprint(drift), -0.022, 0.02, SNOW)

	for lane in Layout.APPROACH_LANES:
		_slab(lane, -0.013, 0.016, ROAD)
		_slab(Rect2(lane.position.x, lane.position.y + 0.6, lane.size.x, 0.18), 0.0, 0.01, ROAD_EDGE)
		_slab(Rect2(lane.position.x, lane.end.y - 0.8, lane.size.x, 0.18), 0.0, 0.01, ROAD_EDGE)
		for x in range(lane.position.x + 4, lane.end.x - 4, 8):
			_slab(Rect2(x, lane.get_center().y - 0.1, 3.2, 0.2), 0.0, 0.01, ROAD_EDGE)

	for home in Layout.homes():
		_pad(home.grow(3))
	for area in Layout.expansion_sites():
		_pad(area)
	for cell in Layout.deposits():
		_slab(Rect2i(cell - Vector2i.ONE, Vector2i(3, 3)), 0.009, 0.012, FLUX_MARKER)

	for index in range(Layout.WEST_RUINS.size()):
		var ruin := Layout.WEST_RUINS[index]
		_ruin(ruin, index % 3)
		_ruin(Layout.opposing_footprint(ruin), index % 3)
		var prop_cell := ruin.position + Vector2i(ruin.size.x / 2.0, ruin.size.y / 2.0)
		var fixture := WRECK if index % 3 == 0 else BARRIER
		_prop(fixture, prop_cell, 0.52, 0.0)
		_prop(fixture, Layout.opposite(prop_cell), 0.52, PI)


func _pad(area: Rect2i) -> void:
	_slab(area, 0.006, 0.012, WALL_CAP)
	_slab(area.grow(-1), 0.015, 0.008, PAD)


func _ruin(area: Rect2i, profile: int) -> void:
	_slab(area, 0.24, 0.52, STEEL)
	_slab(area.grow(-1), 0.48, 0.06, WALL_CAP)
	var inset := area.grow(-1)
	var wall_height := 1.3 + 0.46 * profile
	for x in [inset.position.x, inset.end.x - 1]:
		_slab(Rect2i(x, inset.position.y, 1, inset.size.y), 0.5 + wall_height * 0.5, wall_height, STEEL)
		_slab(Rect2i(x, inset.position.y, 1, inset.size.y), 0.54 + wall_height, 0.08, SNOW)
	for y in [inset.position.y, inset.end.y - 1]:
		var wing := Rect2i(inset.position.x + 1, y, inset.size.x / 3.0, 1)
		_slab(wing, 1.03, 1.05, WALL_CAP)
		_slab(wing, 1.58, 0.08, SNOW)
		wing.position.x = inset.end.x - wing.size.x - 1
		_slab(wing, 1.03, 1.05, WALL_CAP)
		_slab(wing, 1.58, 0.08, SNOW)
	for x in [inset.position.x + 2, inset.end.x - 4]:
		var yard := Rect2i(x, inset.get_center().y - 1, 2, 2)
		_slab(yard, 0.88, 0.76, RUST)
		_slab(yard, 1.27, 0.06, WALL_CAP)


func _slab(area: Rect2, elevation: float, height: float, color: Color) -> void:
	if not _materials.has(color):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = color
		surface.roughness = 0.91
		_materials[color] = surface
	var block := BoxMesh.new()
	block.size = Vector3(area.size.x, height, area.size.y)
	block.material = _materials[color]
	var view := MeshInstance3D.new()
	view.mesh = block
	view.set_meta(&"terrain_color", color)
	var center := area.get_center() - Vector2(0.5, 0.5)
	view.position = Vector3(center.x, elevation, center.y)
	add_child(view)


func _prop(asset: PackedScene, cell: Vector2i, lift: float, yaw: float) -> void:
	var view := asset.instantiate() as Node3D
	view.position = Vector3(cell.x, lift, cell.y)
	view.rotation.y = yaw
	add_child(view)
	_props[cell] = view
