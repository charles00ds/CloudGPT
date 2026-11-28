extends Control

var selection_rect := Rect2()
var is_dragging: bool = false


func _draw() -> void:
	if is_dragging:
		draw_rect(selection_rect, Color(0.22, 0.82, 0.86, 0.12))
		draw_rect(selection_rect, Color(0.39, 0.94, 0.96, 0.93), false, 1.5)
