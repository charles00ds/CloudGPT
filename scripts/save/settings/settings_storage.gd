extends RefCounted
## Godot maps user:// to browser-backed storage when the host supports persistence.

const MAX_DOCUMENT_BYTES := 64 * 1024
const SETTINGS_FILENAME := "iron-front-settings.json"

enum Result { OK, MISSING, INVALID, UNAVAILABLE }

var _path: String


func _init(path := "user://" + SETTINGS_FILENAME) -> void:
	_path = path


func read_document() -> Dictionary:
	if not _supports_persistence():
		return {"status": Result.UNAVAILABLE}
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		if not DirAccess.dir_exists_absolute(_path.get_base_dir()) or FileAccess.file_exists(_path):
			return {"status": Result.UNAVAILABLE}
		return {"status": Result.MISSING}
	if file.get_length() > MAX_DOCUMENT_BYTES:
		return {"status": Result.INVALID}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return {"status": Result.INVALID}
	return {"status": Result.OK, "document": json.data}


func write_document(document: Dictionary) -> Error:
	if not _supports_persistence():
		return ERR_UNAVAILABLE
	var temp_path := _path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(document))
	file.flush()
	var result := file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(temp_path, _path)
	if result != OK:
		DirAccess.remove_absolute(temp_path)
	return result


func _supports_persistence() -> bool:
	return not OS.has_feature("web") or OS.is_userfs_persistent()
