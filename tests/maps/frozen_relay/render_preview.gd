extends SceneTree

const Terrain := preload("res://scenes/maps/frozen_relay/frozen_relay.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var options := OS.get_cmdline_user_args()
	if options.size() != 1 or DisplayServer.get_name() == "headless":
		push_error("Use a graphical Godot session and pass a destination with -- /path/to/preview.png.")
		quit(1)
		return

	root.size = Vector2i(1280, 720)
	root.add_child(Terrain.instantiate())
	var world := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("#23313b")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("#b7cfdd")
	settings.ambient_light_energy = 0.52
	world.environment = settings
	root.add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, -36.0, 0.0)
	sun.light_color = Color("#fff2e1")
	sun.light_energy = 0.84
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 255.0
	root.add_child(sun)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 181.0
	camera.far = 360.0
	camera.position = Vector3(45.0, 162.0, 100.0)
	root.add_child(camera)
	camera.look_at(Vector3(-0.5, 0.0, -0.5))
	camera.make_current()

	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.is_empty() or image.get_pixel(0, 0).is_equal_approx(image.get_pixel(image.get_width() / 2, image.get_height() / 2)):
		push_error("Frozen Relay preview did not render a visible battlefield.")
		quit(1)
		return

	var saved := image.save_png(options[0])
	if saved != OK:
		push_error("Could not write the Frozen Relay preview: " + error_string(saved))
		quit(1)
		return
	print("FROZEN_RELAY_RENDER_OK %dx%d %s" % [image.get_width(), image.get_height(), options[0]])
	quit()
