extends RefCounted

const DEFAULT_PATH := "user://player_profile.json"
const SCHEMA_VERSION := 1

var frost_unlocked := false
var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	frost_unlocked = _read_unlock(_path) or _read_unlock(_path + ".bak")


func unlock_frost() -> bool:
	if frost_unlocked:
		return false
	var data := JSON.stringify({"schema_version": SCHEMA_VERSION, "frost_unlocked": true}) + "\n"
	var pending := "%s.%d.tmp" % [_path, OS.get_process_id()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the player profile: %s" % FileAccess.get_open_error())
		return false
	file.store_string(data)
	file.close()
	if not _read_unlock(pending):
		push_warning("Player profile could not be read back after writing.")
		return false

	var absolute := ProjectSettings.globalize_path(_path)
	var staged := ProjectSettings.globalize_path(pending)
	if DirAccess.rename_absolute(staged, absolute) != OK:
		push_warning("Could not replace the player profile.")
		return false
	frost_unlocked = true
	if DirAccess.copy_absolute(absolute, absolute + ".bak") != OK:
		push_warning("Could not back up the player profile.")
	return true


func _read_unlock(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return false
	var data: Variant = parser.data
	return (data is Dictionary and data.get("schema_version") == SCHEMA_VERSION
		and data.get("frost_unlocked") == true)
