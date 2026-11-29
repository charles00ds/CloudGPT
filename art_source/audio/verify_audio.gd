extends SceneTree

const ONE_SHOTS: PackedStringArray = [
	"ui_confirm", "ui_cancel", "ui_alert", "flux_delivered", "construction_complete",
	"unit_ready", "combat_pulse", "combat_impact",
]
const AMBIENCE: PackedStringArray = ["dustline_ambience", "frozen_relay_ambience"]


func _initialize() -> void:
	for name: String in ONE_SHOTS:
		if not _verify_cue(name, false, 0.1, 0.75):
			quit(1)
			return
	for name: String in AMBIENCE:
		if not _verify_cue(name, true, 15.99, 16.01):
			quit(1)
			return
	print("IRON_FRONT_AUDIO_READY one_shots=%d ambience=%d" % [ONE_SHOTS.size(), AMBIENCE.size()])
	quit()


func _verify_cue(name: String, loop: bool, min_length: float, max_length: float) -> bool:
	var path: String = "res://assets/audio/%s.ogg" % name
	var stream: AudioStreamOggVorbis = ResourceLoader.load(path) as AudioStreamOggVorbis
	if stream == null:
		push_error("Could not load original Vorbis cue: %s" % path)
		return false
	if stream.loop != loop or not is_zero_approx(stream.loop_offset):
		push_error("Unexpected loop configuration: %s" % path)
		return false
	if stream.get_length() < min_length or stream.get_length() > max_length:
		push_error("Unexpected audio duration: %s" % path)
		return false
	return true
