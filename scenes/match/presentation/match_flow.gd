extends CanvasLayer
## Match overlays own navigation while the arena holds its simulation.

const Audio := preload("res://scripts/audio/session_audio.gd")
const Kit := preload("res://scripts/ui/components/console_kit.gd")
const Palette := preload("res://scenes/ui/theme/console_theme.gd")
const ConsoleRoute := preload("res://scenes/menu/console_route.gd")
const WebControls := preload("res://scripts/ui/browser_controls.gd")

signal paused_changed(paused: bool)

var paused := false
var finished := false
var _pause_shell: Control
var _battlefield_title := ""


func _ready() -> void:
	layer = 3


func present_battlefield(title: String) -> void:
	_battlefield_title = title
	WebControls.present(self, "Battlefield", title,
		"Use the game canvas to select units and issue battlefield orders.", [
			WebControls.action("pause-match", "Pause match", toggle_pause),
		], false)


func _exit_tree() -> void:
	WebControls.clear(self)


func toggle_pause() -> void:
	if finished:
		return
	if paused:
		if _pause_shell.current_screen == "Settings":
			_pause_shell.show_screen("Pause")
		else:
			_resume()
		return
	paused = true
	var scene := load("res://scenes/menu/shell.tscn") as PackedScene
	_pause_shell = scene.instantiate()
	_pause_shell.match_overlay = true
	_pause_shell.resume_requested.connect(_resume)
	_pause_shell.restart_requested.connect(_restart)
	_pause_shell.exit_match_requested.connect(_return_to_menu)
	add_child(_pause_shell)
	_pause_shell.show_pause()
	paused_changed.emit(true)


func _resume() -> void:
	paused = false
	remove_child(_pause_shell)
	_pause_shell.queue_free()
	_pause_shell = null
	paused_changed.emit(false)
	present_battlefield(_battlefield_title)


func _restart() -> void:
	Audio.current(get_tree()).interface_cue(&"confirm")
	get_tree().reload_current_scene()


func _return_to_menu() -> void:
	Audio.current(get_tree()).interface_cue(&"cancel")
	ConsoleRoute.open(get_tree())


func show_results(title: String, detail: String, stats: String, training: bool) -> void:
	finished = true
	Audio.current(get_tree()).pause_battlefield(true)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.08, 0.12, 0.86)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := Kit.column(14)
	stack.theme = Palette.build()
	center.add_child(stack)
	var heading := Kit.label(title, 45, Palette.CYAN)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(heading)
	var summary := Kit.label(detail, 17)
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(summary)
	if not stats.is_empty():
		var record := Kit.label(stats, 15, Palette.MUTED)
		record.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(record)
	var primary := Kit.button("Configure skirmish" if training else "Play again", &"ConsolePrimary")
	stack.add_child(primary)
	var controls: Array[Dictionary] = [WebControls.button("match-results-primary", primary)]
	if training:
		primary.pressed.connect(func() -> void:
			Audio.current(get_tree()).interface_cue(&"confirm")
			ConsoleRoute.open(get_tree(), "Skirmish")
		)
		var retry := Kit.button("Replay training")
		stack.add_child(retry)
		retry.pressed.connect(_restart)
		controls.append(WebControls.button("replay-training", retry))
	else:
		primary.pressed.connect(_restart)
	primary.grab_focus()
	var back := Kit.button("Return to operations")
	back.pressed.connect(_return_to_menu)
	stack.add_child(back)
	controls.append(WebControls.button("results-operations", back))
	var results_detail := detail if stats.is_empty() else "%s\n%s" % [detail, stats]
	WebControls.present(self, "Results", title, results_detail, controls)
