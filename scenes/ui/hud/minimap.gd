extends Control

const Factions := preload("res://data/factions/match_factions.gd")
const FogTexture := preload("res://scripts/fog/fog_texture.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")

signal sector_selected(cell: Vector2i)

var simulation: Simulation
var fog_texture: FogTexture
var player := 1
var map_metadata: Dictionary
var camera_cell: Vector2i
var _terrain: ImageTexture
var _seen_flux: Dictionary[Vector2i, bool] = {}


func _ready() -> void:
	custom_minimum_size = Vector2(150, 150)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	tooltip_text = "Click or use arrow keys to move the camera"
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	var bounds := simulation.grid.bounds
	var image := Image.create_empty(bounds.size.x, bounds.size.y, false, Image.FORMAT_RGB8)
	image.fill(map_metadata.get("background", Color("#515957")))
	var ruin_color: Color = map_metadata.get("ruin_color", Color("#273740"))
	for cell in simulation.grid.terrain:
		var position := cell - bounds.position
		image.set_pixel(position.x, position.y, ruin_color)
	_paint_regions(image, bounds.position, map_metadata.get("lanes", []), map_metadata.get("lane_color", Color("#92765b")))
	_paint_regions(image, bounds.position, map_metadata.get("ruins", []), ruin_color)
	_terrain = ImageTexture.create_from_image(image)


func _paint_regions(image: Image, origin: Vector2i, regions: Array, color: Color) -> void:
	var image_bounds := Rect2i(Vector2i.ZERO, image.get_size())
	for region: Rect2i in regions:
		var pixels := Rect2i(region.position - origin, region.size).intersection(image_bounds)
		if pixels.has_area():
			image.fill_rect(pixels, color)


func focus_at(cell: Vector2i) -> void:
	if camera_cell != cell:
		camera_cell = cell
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var bounds := simulation.grid.bounds
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var offset: Vector2 = (event.position - _frame().position) / _frame().size
		var cell := bounds.position + Vector2i((offset * Vector2(bounds.size)).floor())
		sector_selected.emit(cell.clamp(bounds.position, bounds.end - Vector2i.ONE))
		accept_event()
	elif event is InputEventKey and event.pressed and not event.alt_pressed and not event.ctrl_pressed and not event.meta_pressed:
		var directions := {KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN}
		if directions.has(event.keycode):
			var cell: Vector2i = camera_cell + directions[event.keycode] * 5
			sector_selected.emit(cell.clamp(bounds.position, bounds.end - Vector2i.ONE))
			accept_event()


func _draw() -> void:
	if _terrain == null:
		return
	var frame := _frame()
	draw_texture_rect(_terrain, frame, false)
	if fog_texture != null:
		draw_texture_rect(fog_texture.texture, frame, false)
	for cell in simulation.economy.deposits:
		if simulation.fog.is_visible(player, cell):
			_seen_flux[cell] = simulation.economy.deposits[cell] > 0
		if _seen_flux.get(cell, false):
			draw_circle(_point(cell), 2, Color("#f5c865"))
	for structure in simulation.economy.structures.values():
		if structure.player_id == player or simulation.fog.area_visible(player, structure.footprint):
			var at := _point(structure.footprint.position)
			draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), _color(structure.player_id))
		if structure.player_id == player and structure.rally is Vector2i:
			var flag := _point(structure.rally)
			draw_line(flag, flag + Vector2(0, -7), Color.WHITE)
			draw_colored_polygon(PackedVector2Array([flag + Vector2(0, -7), flag + Vector2(5, -5), flag + Vector2(0, -3)]), Color("#4ed6e8"))
	for unit in simulation.units.values():
		if unit.player_id == player or simulation.fog.is_visible(player, unit.cell):
			draw_circle(_point(unit.cell), 1.5, _color(unit.player_id))
	draw_circle(_point(camera_cell), 4, Color.WHITE, false, 1.2, true)
	draw_rect(frame, Color("#89dce9") if has_focus() else Color("#65828d"), false, 2 if has_focus() else 1)


func _frame() -> Rect2:
	return Rect2(Vector2.ONE, size - Vector2(2, 2))


func _point(cell: Vector2i) -> Vector2:
	var bounds := simulation.grid.bounds
	var frame := _frame()
	return frame.position + (Vector2(cell - bounds.position) + Vector2(0.5, 0.5)) / Vector2(bounds.size) * frame.size


func _color(owner: int) -> Color:
	return Factions.COLORS[simulation.economy.faction(owner)]
