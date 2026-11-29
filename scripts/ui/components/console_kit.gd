extends RefCounted

const Palette = preload("res://scenes/ui/theme/console_theme.gd")


static func label(copy: String, font_size: int = 16, color: Color = Palette.TEXT) -> Label:
	var item := Label.new()
	item.text = copy
	item.add_theme_font_size_override(&"font_size", font_size)
	item.add_theme_color_override(&"font_color", color)
	return item


static func button(copy: String, variant: StringName = &"ConsoleButton") -> Button:
	var item := Button.new()
	item.text = copy
	item.theme_type_variation = variant
	item.custom_minimum_size.y = 44
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return item


static func row(gap: int = 12) -> HBoxContainer:
	var item := HBoxContainer.new()
	item.add_theme_constant_override(&"separation", gap)
	return item


static func column(gap: int = 12) -> VBoxContainer:
	var item := VBoxContainer.new()
	item.add_theme_constant_override(&"separation", gap)
	return item


static func fill(parent: Container) -> void:
	var spacer := Control.new()
	if parent is HBoxContainer:
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)


static func body_text(copy: String, color: Color = Palette.MUTED) -> Label:
	var item := label(copy, 16, color)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return item


static func tabs(options: PackedStringArray, selected: int, changed: Callable) -> HBoxContainer:
	var group := ButtonGroup.new()
	var result := row(8)
	for index in options.size():
		var tab := button(options[index], &"ConsoleTab")
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = index == selected
		tab.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(changed.bind(index))
		result.add_child(tab)
	return result


static func meter(caption: String, amount: float, capacity: float) -> VBoxContainer:
	var result := column(6)
	var heading := row()
	heading.add_child(label(caption))
	fill(heading)
	heading.add_child(label("%d / %d" % [amount, capacity], 14, Palette.MUTED))
	result.add_child(heading)
	var progress := ProgressBar.new()
	progress.custom_minimum_size.y = 9
	progress.max_value = maxf(capacity, 1.0)
	progress.value = amount
	progress.show_percentage = false
	result.add_child(progress)
	return result


static func tooltip(title: String, details: String) -> PanelContainer:
	var result := PanelContainer.new()
	var stack := column(6)
	stack.custom_minimum_size.x = 225
	stack.add_child(label(title, 17, Palette.CYAN))
	stack.add_child(body_text(details))
	result.add_child(stack)
	return result


static func alert(message: String, detail: String, critical: bool = false) -> PanelContainer:
	var result := PanelContainer.new()
	result.add_theme_stylebox_override(&"panel", Palette.panel(Palette.ELEVATED, Palette.LINE, 10))
	var stack := column(5)
	var title := "Attention · " if critical else "Update · "
	var ink := Palette.WARNING if critical else Palette.CYAN
	stack.add_child(label(title + message, 16, ink))
	stack.add_child(body_text(detail))
	result.add_child(stack)
	return result


static func unit_card(unit_name: String, faction: String, health: int, maximum: int) -> PanelContainer:
	var result := PanelContainer.new()
	var stack := column(9)
	stack.add_child(label(faction, 13, Palette.CYAN))
	stack.add_child(label(unit_name, 22))
	stack.add_child(meter("Hull", health, maximum))
	result.add_child(stack)
	return result


static func queue_row(item_name: String, percent: float, cancel: Callable) -> HBoxContainer:
	var result := row()
	var progress := meter(item_name, percent, 100)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_child(progress)
	var cancel_button := button("Cancel")
	cancel_button.tooltip_text = "Cancel this queued order."
	cancel_button.pressed.connect(cancel)
	result.add_child(cancel_button)
	return result


static func dialog(title: String, detail: String, accept: Callable, restore: Control) -> ConfirmationDialog:
	var result := ConfirmationDialog.new()
	result.title = title
	result.dialog_text = detail
	result.ok_button_text = "Confirm"
	result.confirmed.connect(accept)
	if is_instance_valid(restore):
		result.visibility_changed.connect(func() -> void:
			if not result.visible and is_instance_valid(restore):
				restore.grab_focus.call_deferred()
		)
	result.close_requested.connect(result.queue_free)
	result.canceled.connect(result.queue_free)
	result.confirmed.connect(result.queue_free)
	return result
