extends RefCounted
## Shared terrain shading for the live battlefield's exploration mask.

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


static func apply(terrain: Node3D, bounds: Rect2i, texture: Texture2D) -> void:
	var shader := Shader.new()
	shader.code = TERRAIN_FOG_SHADER
	var materials: Dictionary[Color, ShaderMaterial] = {}
	for child in terrain.get_children():
		if not child.has_meta(&"terrain_color"):
			continue
		var color: Color = child.get_meta(&"terrain_color")
		if not materials.has(color):
			var surface := ShaderMaterial.new()
			surface.shader = shader
			surface.set_shader_parameter(&"shroud", texture)
			surface.set_shader_parameter(&"map_min", Vector2(bounds.position) - Vector2(0.5, 0.5))
			surface.set_shader_parameter(&"map_size", Vector2(bounds.size))
			surface.set_shader_parameter(&"terrain_color", color)
			materials[color] = surface
		child.material_override = materials[color]
