extends Control

signal sector_selected(cell: Vector2i)

const FogTexture := preload("res://scripts/fog/fog_texture.gd")
const Factions := preload("res://data/factions/match_factions.gd")
const Layout := preload("res://data/maps/dustline_basin/layout.gd")
const Simulation := preload("res://scripts/simulation/match_simulation.gd")
const FRAME := Rect2(9, 28, 144, 144)
const FLUX := Color("#eed476")

var simulation: Simulation
var fog_texture: FogTexture
var camera_cell: Vector2i
var _last_refresh := -1
var _ridges := Layout.ridges()
var _known_flux: Dictionary[Vector2i, bool] = {}


func _ready() -> void:
	custom_minimum_size = Vector2(162, 181)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Click the map to move the camera"


func _process(_delta: float) -> void:
	if simulation != null and simulation.tick / 5 != _last_refresh:
		@warning_ignore("integer_division")
		_last_refresh = simulation.tick / 5
		queue_redraw()


func focus_at(cell: Vector2i) -> void:
	if cell == camera_cell:
		return
	camera_cell = cell
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and FRAME.has_point(event.position):
		var fraction: Vector2 = (event.position - FRAME.position) / FRAME.size
		sector_selected.emit(Layout.BOUNDS.position + Vector2i(fraction * Vector2(Layout.BOUNDS.size)))
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#122033"))
	draw_string(ThemeDB.fallback_font, Vector2(10, 18), Layout.NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#e7f2f5"))
	draw_rect(FRAME, Color("#6a5344"))
	for ridge in _ridges:
		draw_rect(Rect2(_point(Vector2(ridge.position)), Vector2(ridge.size) * FRAME.size / Vector2(Layout.BOUNDS.size)), Color("#252e38"))
	if fog_texture != null:
		draw_texture_rect(fog_texture.texture, FRAME, false)
	if simulation != null:
		for cell in simulation.economy.deposits:
			if simulation.fog.is_visible(1, cell):
				_known_flux[cell] = simulation.economy.deposits[cell] > 0
			if _known_flux.get(cell, false):
				draw_circle(_point(Vector2(cell)), 2.6, FLUX)
		for structure in simulation.economy.structures.values():
			if structure.player_id != 1 and not simulation.fog.area_visible(1, structure.footprint):
				continue
			var footprint := Rect2(Vector2(structure.footprint.position), Vector2(structure.footprint.size))
			draw_rect(Rect2(_point(footprint.get_center()) - Vector2(2, 2), Vector2(4, 4)), Factions.COLORS[simulation.economy.faction(structure.player_id)])
		for unit in simulation.units.values():
			if unit.player_id == 1 or simulation.fog.is_visible(1, unit.cell):
				var center := _point(Vector2(unit.cell))
				var color: Color = Factions.COLORS[simulation.economy.faction(unit.player_id)]
				if unit.player_id == 1:
					draw_circle(center, 1.5, color)
				else:
					draw_colored_polygon(PackedVector2Array([
						center + Vector2(0, -2), center + Vector2(2, 0),
						center + Vector2(0, 2), center + Vector2(-2, 0),
					]), color)
	draw_circle(_point(Vector2(camera_cell)), 5.5, Color.WHITE, false, 1.5, true)
	draw_rect(FRAME, Color("#a69477"), false, 1.0)


func _point(cell: Vector2) -> Vector2:
	return FRAME.position + (cell - Vector2(Layout.BOUNDS.position) + Vector2(0.5, 0.5)) * FRAME.size / Vector2(Layout.BOUNDS.size)
