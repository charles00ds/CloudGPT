extends Node3D
## Brief traces and floating numbers are driven by resolved simulation events.

const DAMAGE_COLOR := Color("#ffc375")
const REPAIR_COLOR := Color("#8dea9d")


func show_damage(from: Vector2i, to: Vector2i, amount: int, _health: int, destroyed: bool) -> void:
	var trace := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = DAMAGE_COLOR
	trace.surface_begin(Mesh.PRIMITIVE_LINES, material)
	trace.surface_add_vertex(_at(from))
	trace.surface_add_vertex(_at(to))
	trace.surface_end()
	var beam := MeshInstance3D.new()
	beam.mesh = trace
	add_child(beam)
	get_tree().create_timer(0.11).timeout.connect(beam.queue_free)
	_number(to, "−%d%s" % [amount, "  ×" if destroyed else ""], DAMAGE_COLOR)


func show_repair(at: Vector2i, amount: int, _cost: int) -> void:
	_number(at, "+%d" % amount, REPAIR_COLOR)


func _number(cell: Vector2i, copy: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = copy
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.009
	label.font_size = 30
	label.outline_size = 5
	label.position = _at(cell) + Vector3.UP * 0.35
	add_child(label)
	var rise := create_tween().set_parallel()
	rise.tween_property(label, "position:y", label.position.y + 0.6, 0.5)
	rise.tween_property(label, "modulate:a", 0.0, 0.5)
	rise.finished.connect(label.queue_free)


func _at(cell: Vector2i) -> Vector3:
	return Vector3(cell.x, 0.65, cell.y)
