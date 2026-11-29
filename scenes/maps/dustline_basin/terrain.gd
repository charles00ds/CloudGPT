extends Node3D
## Static presentation for the authored ridges and routes.

const Fog := preload("res://scripts/fog/match_fog.gd")
const Layout := preload("res://data/maps/dustline_basin/layout.gd")
const BARRIER := preload("res://assets/models/frontier/props/industrial_barrier.glb")
const WRECK := preload("res://assets/models/frontier/props/relay_wreck.glb")

const TERRAIN_FOG_SHADER := """
shader_type spatial;
uniform sampler2D shroud : filter_nearest, repeat_disable;
uniform vec2 map_min;
uniform vec2 map_size;
uniform vec4 terrain_color : source_color;
varying vec2 map_position;

void vertex() {
	map_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 sector = (map_position - map_min) / map_size;
	vec4 fog = texture(shroud, sector);
	ALBEDO = mix(terrain_color.rgb, fog.rgb, fog.a);
	ROUGHNESS = 0.94;
}
"""

var _props: Dictionary[Vector2i, Node3D] = {}
var _fog_revision := -1


func setup_fog(texture: Texture2D) -> void:
	var shader := Shader.new()
	shader.code = TERRAIN_FOG_SHADER
	for child in get_children():
		if not child.has_meta(&"terrain_color"):
			continue
		var surface := ShaderMaterial.new()
		surface.shader = shader
		surface.set_shader_parameter(&"shroud", texture)
		surface.set_shader_parameter(&"map_min", Vector2(Layout.BOUNDS.position) - Vector2(0.5, 0.5))
		surface.set_shader_parameter(&"map_size", Vector2(Layout.BOUNDS.size))
		surface.set_shader_parameter(&"terrain_color", child.get_meta(&"terrain_color"))
		child.material_override = surface


func update_fog(fog: Fog, player: int) -> void:
	if _fog_revision == fog.revision:
		return
	_fog_revision = fog.revision
	for cell in _props:
		_props[cell].visible = fog.state_at(player, cell) != Fog.State.UNEXPLORED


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
	view.set_meta(&"terrain_color", color)
	view.position = Vector3(area.position.x + area.size.x * 0.5 - 0.5, elevation, area.position.y + area.size.y * 0.5 - 0.5)
	add_child(view)


func _prop(asset: PackedScene, cell: Vector2i, lift: float, reverse: bool) -> void:
	var view := asset.instantiate() as Node3D
	view.position = Vector3(cell.x, lift, cell.y)
	view.rotation.y = PI if reverse else 0.0
	add_child(view)
	_props[cell] = view
