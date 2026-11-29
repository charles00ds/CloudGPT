extends Node3D
## Brief traces and floating numbers are driven by resolved simulation events.

const DAMAGE_COLOR := Color("#ffc375")
const REPAIR_COLOR := Color("#8dea9d")
const FLASH := preload("res://assets/effects/muzzle_flash.glb")
const IMPACT := preload("res://assets/effects/impact.glb")
const EXPLOSION := preload("res://assets/effects/explosion.glb")
const SMOKE := preload("res://assets/effects/smoke.glb")
const MAX_EFFECTS := 16

var _active_effects := 0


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
	var lifetime := create_tween()
	lifetime.tween_interval(0.11)
	lifetime.finished.connect(beam.queue_free)
	_effect(FLASH, from, 0.18)
	_effect(EXPLOSION if destroyed else IMPACT, to, 0.6 if destroyed else 0.32)
	if destroyed:
		_effect(SMOKE, to, 0.7)
	_number(to, "−%d%s" % [amount, "  ×" if destroyed else ""], DAMAGE_COLOR)


func show_repair(at: Vector2i, amount: int, _cost: int) -> void:
	_number(at, "+%d" % amount, REPAIR_COLOR)


func _effect(asset: PackedScene, cell: Vector2i, duration: float) -> void:
	if _active_effects >= MAX_EFFECTS:
		return
	_active_effects += 1
	var effect := asset.instantiate() as Node3D
	effect.position = _at(cell)
	add_child(effect)
	var animation := effect.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if animation != null:
		for clip in animation.get_animation_list():
			if clip != &"RESET":
				animation.play(clip)
				break
	var lifetime := create_tween()
	lifetime.tween_interval(duration)
	lifetime.finished.connect(func() -> void:
		effect.queue_free()
		_active_effects -= 1
	)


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
