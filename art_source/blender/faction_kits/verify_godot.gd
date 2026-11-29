extends SceneTree
## Verify the actual Godot PackedScene imports and animation targets.

const MANIFEST := "res://assets/manifest.csv"
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var manifest := FileAccess.open(MANIFEST, FileAccess.READ)
	if manifest == null:
		push_error("Cannot open asset manifest")
		quit(1)
		return

	var asset_count := 0
	var clip_count := 0
	var surface_count := 0
	while not manifest.eof_reached():
		var columns := manifest.get_csv_line()
		var path := columns[0] if not columns.is_empty() else ""
		if not (path.begins_with("assets/models/") or path.begins_with("assets/effects/")):
			continue
		asset_count += 1
		var packed := load("res://" + path) as PackedScene
		if packed == null or columns.size() < 6 or columns[2].is_empty() or columns[3].is_empty():
			failures.append("%s: missing import or provenance" % path)
			continue

		var model := packed.instantiate() as Node3D
		root.add_child(model)
		var meshes := model.find_children("*", "MeshInstance3D", true, false)
		var bounds := AABB()
		for child in meshes:
			var mesh := child as MeshInstance3D
			var local_bounds := model.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			bounds = local_bounds if bounds.size == Vector3.ZERO else bounds.merge(local_bounds)
			surface_count += mesh.mesh.get_surface_count()
		if not model.position.is_equal_approx(Vector3.ZERO) or meshes.is_empty():
			failures.append("%s: model has no geometry or is offset" % path)
		if ("/units/" in path or "/buildings/" in path) and (
			bounds.size.y < 0.55 or bounds.size.y > 4.0 or absf(bounds.position.y) > 0.22
		):
			failures.append("%s: bounds differ from ground-pivot meter contract: %s" % [path, bounds])
		if path.ends_with("/scout_rover.glb"):
			var turret := model.find_child("*_Turret", true, false) as Node3D
			var wheel := model.find_child("*_LeftFrontWheel", true, false) as Node3D
			if turret == null or not is_equal_approx(turret.global_position.y, 0.87) or wheel == null:
				failures.append("%s: wheel/turret attachments not preserved" % path)

		var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var expected := _expected_clips(path)
		for clip in expected:
			if player == null or not player.has_animation(clip):
				failures.append("%s: missing %s" % [path, clip])
				continue
			var animation := player.get_animation(clip)
			if animation.length <= 0.0 or animation.get_track_count() < 1:
				failures.append("%s: empty %s" % [path, clip])
				continue
			if not _has_motion(player, clip):
				failures.append("%s: no animated transform in %s" % [path, clip])
			clip_count += 1
		model.free()

	if asset_count != 42:
		failures.append("Expected 42 generated models, found %d" % asset_count)
	for failure in failures:
		push_error(failure)
	print("IRON_FRONT_ASSETS assets=%d clips=%d surfaces=%d failures=%d" % [
		asset_count, clip_count, surface_count, failures.size()
	])
	quit(0 if failures.is_empty() else 1)


func _expected_clips(path: String) -> PackedStringArray:
	if "/buildings/" in path:
		return ["construction", "idle", "damage", "destruction"]
	if path.ends_with("/engineer.glb"):
		return ["idle", "move", "work", "death"]
	if path.ends_with("/rifle_squad.glb") or path.ends_with("/rocket_infantry.glb"):
		return ["idle", "move", "fire", "death"]
	if path.ends_with("/harvester.glb"):
		return ["movement", "harvest", "destruction"]
	if "/units/" in path:
		return ["movement", "turret_rotation", "fire", "destruction"]
	if path.ends_with("/smoke.glb"):
		return ["drift"]
	if "/effects/" in path and not path.ends_with("/selection_indicator.glb"):
		return ["burst"]
	return []


func _has_motion(player: AnimationPlayer, clip: String) -> bool:
	var animation := player.get_animation(clip)
	var animated_nodes: Array[Node3D] = []
	var animation_root := player.get_node(player.root_node)
	for track in animation.get_track_count():
		var track_path := animation.track_get_path(track)
		var node := animation_root.get_node_or_null(NodePath(track_path.get_concatenated_names()))
		if node is Node3D and not animated_nodes.has(node):
			animated_nodes.append(node)
	player.play(clip)
	player.seek(0.0, true)
	var initial: Array[Transform3D] = []
	for node in animated_nodes:
		initial.append(node.transform)
	for portion in [0.25, 0.50, 0.75]:
		player.seek(animation.length * portion, true)
		for index in animated_nodes.size():
			if not initial[index].is_equal_approx(animated_nodes[index].transform):
				player.stop()
				return true
	player.stop()
	return false
