extends RefCounted

var selected: Array[int] = []
var groups: Dictionary[int, Array] = {}


func set_units(ids: Array[int], toggle: bool) -> void:
	if not toggle:
		selected.assign(ids)
		return
	for id in ids:
		if selected.has(id):
			selected.erase(id)
		else:
			selected.append(id)


func assign_group(slot: int) -> void:
	groups[slot] = selected.duplicate()


func recall_group(slot: int) -> void:
	if groups.has(slot):
		selected.assign(groups[slot])


func erase_unit(id: int) -> void:
	selected.erase(id)
	for group in groups.values():
		group.erase(id)
