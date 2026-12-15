extends RefCounted
## Settings shared across language reloads. No changes to progression or trip data.

const MUSIC := &"MapMusic"
const EFFECTS := &"BattleEffects"
const LEVELS := [100, 75, 50, 25, 0]

var _file := ConfigFile.new()
var _path: String


func _init(profile_path: String) -> void:
	_path = profile_path.get_basename() + "-preferences.cfg"
	if _file.load(_path) != OK:
		_file.clear()
	for channel in [MUSIC, EFFECTS]:
		if AudioServer.get_bus_index(channel) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, channel)
		_apply(channel, volume(channel))


func volume(channel: StringName) -> int:
	var value: Variant = _file.get_value("audio", channel, 100)
	return value if value is int and value in LEVELS else 100


func set_volume(channel: StringName, percent: int) -> void:
	if channel not in [MUSIC, EFFECTS] or percent not in LEVELS:
		return
	_apply(channel, percent)
	_store("audio", channel, percent)


func _apply(channel: StringName, percent: int) -> void:
	var bus := AudioServer.get_bus_index(channel)
	AudioServer.set_bus_mute(bus, percent == 0)
	if percent > 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(percent / 100.0))


func reduced_motion() -> bool:
	return _file.get_value("camera", "reduce_motion", false) == true


func set_reduced_motion(enabled: bool) -> void:
	_store("camera", "reduce_motion", enabled)


func charm() -> StringName:
	var value: Variant = _file.get_value("gear", "charm", "")
	return StringName(value) if value is String else &""


func set_charm(id: StringName) -> void:
	_store("gear", "charm", String(id))


func _store(section: String, key: String, value: Variant) -> void:
	_file.set_value(section, key, value)
	if _file.save(_path) != OK:
		push_warning("Local preferences could not be saved.")
