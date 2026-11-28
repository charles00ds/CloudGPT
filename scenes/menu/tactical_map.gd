extends Control

const Palette = preload("res://scenes/ui/theme/console_theme.gd")
const AREAS: Array[Color] = [
	Color("#243b42"), Color("#375155"), Color("#526054"),
	Color("#51625a"), Color("#59736d"), Color("#82948c"),
]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101e25"))
	var view := Rect2(Vector2.ZERO, size)
	var horizon := Vector2(size.x * 0.55, size.y * 0.52)
	_draw_terrain(view)
	_draw_grid(view)
	for radius in [42.0, 73.0, 109.0, 148.0]:
		draw_arc(horizon, radius, 0, TAU, 80, Color("#0b282c"), 2, true)
		draw_arc(horizon, radius - 1, 0, TAU, 80, Color("#7cb5b0aa"), 1, true)
	_marker(horizon, Palette.CYAN, "MERIDIAN RELAY")
	_marker(Vector2(size.x * 0.78, size.y * 0.30), Palette.AMBER, "FORGE SIGNAL", true)
	_marker(Vector2(size.x * 0.27, size.y * 0.71), Palette.CYAN, "FLUX FIELD")
	var corners := [Vector2(17, 17), Vector2(size.x - 17, 17),
		Vector2(17, size.y - 17), size - Vector2(17, 17)]
	for index in corners.size():
		var corner: Vector2 = corners[index]
		var dx := 18 * (1 if index % 2 == 0 else -1)
		var dy := 18 * (1 if index < 2 else -1)
		draw_line(corner, corner + Vector2(dx, 0), Palette.MUTED, 2)
		draw_line(corner, corner + Vector2(0, dy), Palette.MUTED, 2)
	var frame := Rect2(Vector2.ZERO, size).grow(-0.5)
	draw_rect(frame, Palette.LINE, false, 1)


func _draw_terrain(view: Rect2) -> void:
	var mesh_step := 7
	var terrain := FastNoiseLite.new()
	terrain.seed = 182247
	terrain.frequency = 0.011
	terrain.fractal_octaves = 3
	for y in range(0, int(view.size.y), mesh_step):
		for x in range(0, int(view.size.x), mesh_step):
			var nx := float(x) / view.size.x * 550.0
			var ny := float(y) / view.size.y * 440.0
			var ridge := terrain.get_noise_2d(nx, ny)
			var trench := absf(nx * 0.57 - ny + sin(nx * 0.018) * 39.0 + 26.0)
			var height := ridge + clampf((trench - 21.0) / 195.0, -0.25, 0.12)
			var level := clampi(int((height + 0.5) * AREAS.size()), 0, AREAS.size() - 1)
			var shade: Color = AREAS[level]
			if trench < 18.0:
				shade = Color("#253e48").lerp(shade, trench / 26.0)
			var light := clampf(nx / 740.0 + 0.24, 0.0, 0.85)
			shade = shade.darkened(0.49 - light * 0.36)
			draw_rect(Rect2(x, y, mini(mesh_step, int(view.size.x) - x),
				mini(mesh_step, int(view.size.y) - y)), shade)


func _draw_grid(view: Rect2) -> void:
	for x in range(26, int(view.size.x), 30):
		draw_line(Vector2(x, 0), Vector2(x, view.size.y), Color("#b7d5da2c"))
	for y in range(25, int(view.size.y), 30):
		draw_line(Vector2(0, y), Vector2(view.size.x, y), Color("#b7d5da2c"))
	for y in range(4, int(view.size.y), 5):
		draw_line(Vector2(0, y), Vector2(view.size.x, y), Color("#040a1026"))


func _marker(point: Vector2, ink: Color, caption: String, square: bool = false) -> void:
	draw_circle(point, 13, Color("#09151bd8"))
	draw_arc(point, 13, 0, TAU, 32, ink, 1, true)
	if square:
		draw_rect(Rect2(point - Vector2(5, 5), Vector2(10, 10)), ink, false, 2)
	else:
		draw_polyline(PackedVector2Array([point + Vector2(0, -5), point + Vector2(5, 0),
			point + Vector2(0, 5), point + Vector2(-5, 0), point + Vector2(0, -5)]), ink, 2, true)
	var font := ThemeDB.fallback_font
	var label_offset := Vector2(-font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x - 20, 4)
	if point.x + label_offset.x < 20:
		label_offset = Vector2(20, 4)
	draw_string_outline(font, point + label_offset, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Palette.DEEP)
	draw_string(font, point + label_offset, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
