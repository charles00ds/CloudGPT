extends RefCounted
## Publishes selected controls from the game's current screen to the Web shell.

static var _browser: JavaScriptObject
static var _callback: JavaScriptObject
static var _owner: WeakRef
static var _entries: Array[Dictionary] = []
static var _title := ""
static var _detail := ""
static var _screen := ""
static var _launcher_visible := true


static func button(id: String, control: Button) -> Dictionary:
	return {"id": id, "kind": "button", "control": control}


static func choice(id: String, label: String, tabs: Container) -> Dictionary:
	return {"id": id, "kind": "choice", "label": label, "control": tabs}


static func field(id: String, label: String, control: LineEdit) -> Dictionary:
	return {"id": id, "kind": "field", "label": label, "control": control}


static func action(id: String, label: String, invoke: Callable) -> Dictionary:
	return {"id": id, "kind": "action", "label": label, "invoke": invoke}


static func present(owner: Node, screen: String, title: String, detail: String,
		entries: Array[Dictionary], launcher_visible := true) -> void:
	if not OS.has_feature("web"):
		return
	if _browser == null:
		_browser = JavaScriptBridge.get_interface("IronFrontControls")
		if _browser == null:
			return
		_callback = JavaScriptBridge.create_callback(_invoke)
		_browser.connectGame(_callback)
	_owner = weakref(owner)
	_entries = entries.duplicate()
	_screen = "%s:%s" % [owner.get_instance_id(), screen]
	_title = title
	_detail = detail
	_launcher_visible = launcher_visible
	refresh(owner)


static func refresh(owner: Node, detail: Variant = null) -> void:
	if not _is_current(owner):
		return
	if detail is String:
		_detail = detail
	var controls: Array[Dictionary] = []
	for entry in _entries:
		var item := {"id": entry.id, "kind": entry.kind, "disabled": false}
		var control: Control = entry.get("control")
		if entry.kind != "action" and not is_instance_valid(control):
			continue
		match entry.kind:
			"action":
				item.label = entry.label
			"button":
				var node := control as Button
				item.label = node.text
				item.disabled = node.disabled
				if node.toggle_mode:
					item.pressed = node.button_pressed
			"choice":
				item.label = entry.label
				item.options = []
				item.value = ""
				for index in control.get_child_count():
					var option := control.get_child(index) as Button
					item.options.append({"label": option.text, "disabled": option.disabled})
					if option.button_pressed:
						item.value = str(index)
			"field":
				var field_node := control as LineEdit
				item.label = entry.label
				item.value = field_node.text
				item.disabled = not field_node.editable
		controls.append(item)
	_browser.publish(JSON.stringify({"screen": _screen, "title": _title, "detail": _detail,
		"launcherVisible": _launcher_visible, "controls": controls}))


static func clear(owner: Node) -> void:
	if not _is_current(owner):
		return
	_entries.clear()
	_owner = null
	_browser.clear()


static func focus(owner: Node, id: String) -> bool:
	return _is_current(owner) and bool(_browser.focus(id))


static func _is_current(owner: Node) -> bool:
	return _owner != null and _owner.get_ref() == owner


static func _invoke(args: Array) -> void:
	if args.size() != 2 or _owner == null:
		return
	var owner := _owner.get_ref() as Node
	if not is_instance_valid(owner) or not owner.is_inside_tree() or owner.is_queued_for_deletion():
		return
	var id := str(args[0])
	var value := str(args[1])
	for entry in _entries:
		if entry.id != id:
			continue
		var control: Control = entry.get("control")
		if entry.kind != "action" and (not is_instance_valid(control) or not control.is_visible_in_tree()):
			return
		match entry.kind:
			"action":
				var invoke: Callable = entry.invoke
				invoke.call()
			"button":
				var node := control as Button
				if not node.disabled:
					node.pressed.emit()
			"choice":
				if not value.is_valid_int():
					return
				var index := value.to_int()
				if index < 0 or index >= control.get_child_count():
					return
				var option := control.get_child(index) as Button
				if not option.disabled:
					option.button_pressed = true
					option.pressed.emit()
			"field":
				var field_node := control as LineEdit
				if field_node.editable and value.length() <= 32:
					field_node.text = value
					field_node.text_changed.emit(value)
		refresh(owner)
		return
