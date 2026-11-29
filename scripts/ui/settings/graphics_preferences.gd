extends RefCounted
## Scale only the 3D render target so the HUD and text stay full resolution.

const Settings := preload("res://scripts/save/settings/settings_service.gd")
const SHADOW_LIGHTS := &"iron_front_quality_shadow_lights"


static func apply(viewport: Viewport, settings: Settings) -> void:
	viewport.scaling_3d_scale = float(settings.render_scale) / 100.0
	for light: DirectionalLight3D in viewport.get_tree().get_nodes_in_group(SHADOW_LIGHTS):
		light.shadow_enabled = settings.shadows
