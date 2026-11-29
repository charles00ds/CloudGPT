extends RefCounted
## Keyboard-only actions. Mouse gestures and built-in UI navigation remain separate.
## Chords use physical keys so position-based bindings work across keyboard layouts.

const PAN_UP := &"pan_up"
const PAN_LEFT := &"pan_left"
const PAN_DOWN := &"pan_down"
const PAN_RIGHT := &"pan_right"
const ATTACK_MOVE := &"attack_move"
const STOP := &"stop"
const HOLD_POSITION := &"hold_position"
const JUMP_TO_ALERT := &"jump_to_alert"
const CENTER_BASE := &"center_base"

enum Context { MATCH, MATCH_SELECTION, UI, TEXT_ENTRY }

const ACTION_LABELS := {
	PAN_UP: "Pan up",
	PAN_LEFT: "Pan left",
	PAN_DOWN: "Pan down",
	PAN_RIGHT: "Pan right",
	ATTACK_MOVE: "Attack-move",
	STOP: "Stop",
	HOLD_POSITION: "Hold position",
	JUMP_TO_ALERT: "Jump to latest alert",
	CENTER_BASE: "Center camera on base",
}

# Escape, Tab, Enter and platform navigation keys stay available to the UI.
# Unmodified Space and arrows are legal only when gameplay owns the keyboard.
const REMAPPABLE_SPECIAL_KEYS := [
	KEY_SPACE, KEY_LEFT, KEY_UP, KEY_RIGHT, KEY_DOWN,
	KEY_HOME, KEY_END, KEY_PAGEUP, KEY_PAGEDOWN, KEY_INSERT, KEY_DELETE,
	KEY_MINUS, KEY_EQUAL, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_BACKSLASH,
	KEY_SEMICOLON, KEY_APOSTROPHE, KEY_COMMA, KEY_PERIOD, KEY_SLASH, KEY_QUOTELEFT,
]


static func chord(keycode: Key, shift := false, ctrl := false, alt := false, meta := false) -> Dictionary:
	return {"keycode": keycode, "shift": shift, "ctrl": ctrl, "alt": alt, "meta": meta}


static func defaults(web: bool) -> Dictionary:
	var bindings := {
		PAN_UP: [chord(KEY_UP), chord(KEY_W)],
		PAN_LEFT: [chord(KEY_LEFT), chord(KEY_A)],
		PAN_DOWN: [chord(KEY_DOWN), chord(KEY_S)],
		PAN_RIGHT: [chord(KEY_RIGHT), chord(KEY_D)],
		ATTACK_MOVE: [chord(KEY_A)],
		STOP: [chord(KEY_S)],
		HOLD_POSITION: [chord(KEY_H)],
		JUMP_TO_ALERT: [chord(KEY_SPACE)],
		CENTER_BASE: [chord(KEY_HOME)],
	}
	for slot in range(1, 10):
		bindings[recall_group(slot)] = [chord(KEY_0 + slot)]
		# Ctrl+number switches tabs on desktop browsers.
		bindings[assign_group(slot)] = [chord(KEY_0 + slot, web, not web)]
	return bindings


static func recall_group(slot: int) -> StringName:
	return StringName("recall_group_%d" % slot)


static func assign_group(slot: int) -> StringName:
	return StringName("assign_group_%d" % slot)


static func label(action: StringName) -> String:
	if ACTION_LABELS.has(action):
		return ACTION_LABELS[action]
	for slot in range(1, 10):
		if action == recall_group(slot):
			return "Recall group %d" % slot
		if action == assign_group(slot):
			return "Assign group %d" % slot
	return String(action)


static func normalize(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var keycode: Variant = raw.get("keycode")
	if not (keycode is int or keycode is float):
		return {}
	if keycode < KEY_SPACE or keycode > KEY_UNKNOWN or keycode != floorf(float(keycode)):
		return {}
	for modifier in ["shift", "ctrl", "alt", "meta"]:
		if not raw.get(modifier, false) is bool:
			return {}
	return chord(
		int(keycode), raw.get("shift", false), raw.get("ctrl", false),
		raw.get("alt", false), raw.get("meta", false)
	)


static func from_event(event: InputEventKey) -> Dictionary:
	var keycode := event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	return chord(keycode, event.shift_pressed, event.ctrl_pressed, event.alt_pressed, event.meta_pressed)


static func describe(binding: Dictionary) -> String:
	var keys := PackedStringArray()
	for modifier in ["ctrl", "alt", "shift", "meta"]:
		if binding[modifier]:
			keys.append(modifier.capitalize())
	keys.append(OS.get_keycode_string(binding["keycode"]))
	return "+".join(keys)


static func validate(action: StringName, raw: Array, bindings: Dictionary, web: bool) -> String:
	if not bindings.has(action):
		return "Unknown shortcut action."
	if raw.is_empty():
		return "%s needs at least one shortcut." % label(action)
	var seen: Array[Dictionary] = []
	for value: Variant in raw:
		var binding := normalize(value)
		if binding.is_empty():
			return "%s has an invalid key or modifier." % label(action)
		var keycode: Key = binding["keycode"]
		if web and (binding["meta"] or binding["ctrl"] or binding["alt"]):
			return "%s is reserved for browser or system shortcuts." % describe(binding)
		if not (keycode in REMAPPABLE_SPECIAL_KEYS or _is_letter_or_digit(keycode)):
			return "%s is reserved for menu navigation, system shortcuts, or browser controls." % describe(binding)
		if binding in seen:
			return "%s is listed twice for %s." % [describe(binding), label(action)]
		seen.append(binding)
		for other: StringName in bindings:
			if other != action and binding in bindings[other] and not _intentional_overlap(action, other, binding):
				return "%s is already used by %s." % [describe(binding), label(other)]
	return ""


static func matches(action: StringName, binding: Dictionary, bindings: Dictionary, context: Context) -> bool:
	if context != Context.MATCH and context != Context.MATCH_SELECTION:
		return false
	if context == Context.MATCH:
		if action in [ATTACK_MOVE, STOP, HOLD_POSITION]:
			return false
	elif (action == PAN_LEFT and binding == chord(KEY_A) and binding in bindings[ATTACK_MOVE]
			or action == PAN_DOWN and binding == chord(KEY_S) and binding in bindings[STOP]):
		return false
	return bindings.has(action) and binding in bindings[action]


static func _is_letter_or_digit(keycode: Key) -> bool:
	return (keycode >= KEY_A and keycode <= KEY_Z) or (keycode >= KEY_0 and keycode <= KEY_9)


static func _intentional_overlap(first: StringName, second: StringName, binding: Dictionary) -> bool:
	var pair := [first, second]
	return (binding == chord(KEY_A) and PAN_LEFT in pair and ATTACK_MOVE in pair
		or binding == chord(KEY_S) and PAN_DOWN in pair and STOP in pair)
