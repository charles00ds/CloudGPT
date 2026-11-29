extends Node3D
## Batch the static field pose of repeated imported units. Gameplay and selection
## still use the original per-unit transforms and visibility from the arena.

class MeshPart:
	var render: MultiMeshInstance3D
	var offset: Transform3D

	func _init(mesh: Mesh, part_transform: Transform3D, material: Material, parent: Node3D) -> void:
		offset = part_transform
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = mesh
		render = MultiMeshInstance3D.new()
		render.multimesh = instances
		render.material_override = material
		parent.add_child(render)


class Batch:
	var parts: Array[MeshPart] = []
	var ids: Array[int] = []
	var slots: Dictionary[int, int] = {}
	var positions: Dictionary[int, Vector3] = {}
	var capacity := 0

	func show_unit(id: int, position: Vector3) -> void:
		var slot := ids.size()
		ids.append(id)
		slots[id] = slot
		positions[id] = position
		if slot == capacity:
			capacity = maxi(16, capacity * 2)
			for part in parts:
				part.render.multimesh.instance_count = capacity
			for index in ids.size():
				_update_transform(index, positions[ids[index]])
		else:
			_update_transform(slot, position)
		_update_visible_count()

	func hide_unit(id: int) -> void:
		if not slots.has(id):
			return
		var slot := slots[id]
		var last_id: int = ids.pop_back()
		slots.erase(id)
		positions.erase(id)
		if slot < ids.size():
			ids[slot] = last_id
			slots[last_id] = slot
			_update_transform(slot, positions[last_id])
		_update_visible_count()

	func move_unit(id: int, position: Vector3) -> void:
		if slots.has(id):
			positions[id] = position
			_update_transform(slots[id], position)

	func _update_transform(slot: int, position: Vector3) -> void:
		for part in parts:
			var transform := part.offset
			transform.origin += position
			part.render.multimesh.set_instance_transform(slot, transform)

	func _update_visible_count() -> void:
		for part in parts:
			part.render.multimesh.visible_instance_count = ids.size()


var _groups: Dictionary[String, Batch] = {}
var _units: Dictionary[int, Batch] = {}


func register_unit(id: int, path: String, asset: PackedScene) -> bool:
	if not _groups.has(path):
		var group := Batch.new()
		var model := asset.instantiate() as Node3D
		model.scale = Vector3.ONE * 0.43
		_collect_meshes(model, Transform3D.IDENTITY, group)
		model.free()
		_groups[path] = group
	var batch := _groups[path]
	if batch.parts.is_empty():
		return false
	_units[id] = batch
	return true


func set_unit_visible(id: int, visible: bool, position: Vector3) -> void:
	var group: Batch = _units.get(id)
	if group == null:
		return
	if visible:
		if not group.slots.has(id):
			group.show_unit(id, position)
	else:
		group.hide_unit(id)


func move_unit(id: int, position: Vector3) -> void:
	var group: Batch = _units.get(id)
	if group != null:
		group.move_unit(id, position)


func remove_unit(id: int) -> void:
	var group: Batch = _units.get(id)
	if group != null:
		group.hide_unit(id)
		_units.erase(id)


func _collect_meshes(node: Node, transform: Transform3D, group: Batch) -> void:
	if node is Node3D:
		if not node.visible:
			return
		transform *= node.transform
	if node is MeshInstance3D and node.mesh != null:
		var mesh: Mesh = node.mesh
		for surface in mesh.get_surface_count():
			var material: Material = node.get_surface_override_material(surface)
			if material != null:
				if mesh == node.mesh:
					mesh = mesh.duplicate() as Mesh
				mesh.surface_set_material(surface, material)
		group.parts.append(MeshPart.new(mesh, transform, node.material_override, self))
	for child in node.get_children():
		_collect_meshes(child, transform, group)
