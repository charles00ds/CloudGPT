extends RefCounted

const Settings := preload("res://scripts/save/settings/settings_service.gd")
const SESSION := &"iron_front_settings"


static func current(tree: SceneTree) -> Settings:
	var settings: Settings = null
	if tree.has_meta(SESSION):
		settings = tree.get_meta(SESSION)
	else:
		settings = Settings.new()
		settings.load_settings()
		tree.set_meta(SESSION, settings)
	return settings
