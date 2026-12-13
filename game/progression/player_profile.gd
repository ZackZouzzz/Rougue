extends RefCounted

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const DEFAULT_PATH := "user://player_profile.json"
const SCHEMA_VERSION := 2

var frost_unlocked := false
var expedition_unlocked := false
const STAMPS := {"wasteland": "荒原灯站", "ferry": "断桥渡口", "mine": "熄风矿道", "salt": "潮汐盐场",
	"city": "长夜灯城", "lone_lamp": "矿道孤灯", "trip_mine": "矿道远征", "trip_ferry": "渡口远征",
	"cavern": "烬火幽窟"}
var stamps := {}
var unlocked_heroes := Heroes.initial_heroes()
var selected_hero := Heroes.LAMPLIGHTER
var secondary_spell := Heroes.DEFAULT_SECONDARY
var selected_difficulty := Config.EASY
var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	var primary := _read(path)
	var backup := _read(path + ".bak")
	if primary.is_empty() and backup.is_empty():
		return
	var data := primary if not primary.is_empty() else backup
	expedition_unlocked = data.get("expedition_unlocked", false) == true or backup.get("expedition_unlocked", false) == true
	for saved in [data, backup]:
		if saved.get("stamps") is Dictionary:
			for key in saved.stamps:
				var ms = saved.stamps[key]
				if key in STAMPS and typeof(ms) in [TYPE_INT, TYPE_FLOAT] and ms > 0:
					_record(key, int(ms))
	if not data.has("stamps"):
		_import_clears()
	frost_unlocked = bool(data.frost_unlocked) or bool(backup.get("frost_unlocked", false))
	for saved in [data, backup]:
		for saved_id in saved.get("unlocked_heroes", []):
			var id := StringName(saved_id)
			if Heroes.DEFINITIONS.has(id) and id not in unlocked_heroes:
				unlocked_heroes.append(id)
	var hero := StringName(data.get("selected_hero", Heroes.LAMPLIGHTER))
	selected_hero = hero if hero in unlocked_heroes else Heroes.LAMPLIGHTER
	var secondary := StringName(data.get("secondary_spell", Heroes.DEFAULT_SECONDARY))
	secondary_spell = secondary if Heroes.allows_secondary(selected_hero, secondary, frost_unlocked) else &""
	var difficulty: Variant = data.get("selected_difficulty")
	if difficulty is String and Config.DIFFICULTY_NAMES.has(StringName(difficulty)):
		selected_difficulty = StringName(difficulty)
	if primary.is_empty() or primary != _data() or backup.is_empty():
		_save()


func _record(key: String, ms: int) -> bool:
	if not STAMPS.has(key) or ms <= 0 or (stamps.has(key) and int(stamps[key]) <= ms):
		return false
	stamps[key] = ms
	return true


func award(key: String, ticks: int) -> String:
	var old := stamps.duplicate()
	if not _record(key, maxi(1, roundi(ticks * 1000.0 / Engine.physics_ticks_per_second))):
		return ""
	if not _save():
		stamps = old
		return "印章保存失败"
	return ("刷新纪录 · " if old.has(key) else "新印章 · ") + STAMPS[key]


func _import_clears() -> void:
	var folder := "user://playtest_runs" if _path == DEFAULT_PATH else _path.get_basename() + "-runs"
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "json":
			continue
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(folder.path_join(file))) != OK:
			continue
		var row = parser.data
		if not row is Dictionary or row.get("outcome") != "WON" or row.get("difficulty_id") not in ["normal", "hard", "nightmare"]:
			continue
		if row.get("level_id") not in ["wasteland", "ferry", "mine", "salt", "city"]:
			continue
		var key := String(row.level_id)
		var elapsed = row.get("elapsed_seconds", 0)
		if typeof(elapsed) not in [TYPE_FLOAT, TYPE_INT]:
			continue
		if row.get("mode") == "expedition":
			var d = row.get("expedition")
			if key != "city" or not d is Dictionary or d.get("route") not in ["mine", "ferry"] or not d.get("history") is Array:
				continue
			key = "trip_" + d.route
			for leg in d.history:
				if leg is Dictionary and leg.get("ticks") is float:
					elapsed += leg.ticks / 60.0
		elif row.get("mode") == "lone_lamp":
			key = "lone_lamp"
		expedition_unlocked = true
		_record(key, roundi(elapsed * 1000.0))


func unlock_expedition() -> void:
	if not expedition_unlocked:
		expedition_unlocked = true
		_save()


func unlock_frost() -> bool:
	if frost_unlocked:
		return false
	frost_unlocked = true
	if not _save():
		frost_unlocked = false
		return false
	return true


func unlock_hero(hero: StringName) -> bool:
	if hero in unlocked_heroes or not Heroes.DEFINITIONS.has(hero):
		return false
	unlocked_heroes.append(hero)
	if not _save():
		unlocked_heroes.pop_back()
		return false
	return true


func select_loadout(hero: StringName, secondary: StringName) -> void:
	if hero not in unlocked_heroes or not Heroes.allows_secondary(hero, secondary, frost_unlocked):
		return
	if selected_hero == hero and secondary_spell == secondary:
		return
	var previous_hero := selected_hero
	var previous_secondary := secondary_spell
	selected_hero = hero
	secondary_spell = secondary
	if not _save():
		selected_hero = previous_hero
		secondary_spell = previous_secondary


func select_difficulty(difficulty: StringName) -> void:
	if difficulty == selected_difficulty or not Config.DIFFICULTY_NAMES.has(difficulty):
		return
	var previous := selected_difficulty
	selected_difficulty = difficulty
	if not _save():
		selected_difficulty = previous


func _data() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "frost_unlocked": frost_unlocked,
		"expedition_unlocked": expedition_unlocked, "stamps": stamps,
		"unlocked_heroes": Array(unlocked_heroes).map(func(id: StringName) -> String: return String(id)),
		"selected_hero": String(selected_hero), "secondary_spell": String(secondary_spell),
		"selected_difficulty": String(selected_difficulty)}


func _save() -> bool:
	var data := JSON.stringify(_data()) + "\n"
	if not _write_atomic(_path, data):
		push_warning("Could not save the player profile.")
		return false
	if not _write_atomic(_path + ".bak", data):
		push_warning("Could not back up the player profile.")
	return true


func _write_atomic(target: String, data: String) -> bool:
	var pending := "%s.%d.tmp" % [target, OS.get_process_id()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(data)
	file.close()
	if _read(pending) != _data():
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(pending),
		ProjectSettings.globalize_path(target)) == OK


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not parser.data is Dictionary:
		return {}
	var data: Dictionary = parser.data
	if typeof(data.get("frost_unlocked")) != TYPE_BOOL:
		return {}
	var version: Variant = data.get("schema_version")
	if typeof(version) not in [TYPE_FLOAT, TYPE_INT] or (version != 1 and version != SCHEMA_VERSION):
		return {}
	data.schema_version = int(version)
	if data.get("stamps") is Dictionary:
		for key in data.stamps:
			if data.stamps[key] is float:
				data.stamps[key] = int(data.stamps[key])
	match data.schema_version:
		1:
			return data
		SCHEMA_VERSION:
			if (data.get("selected_hero") is String and data.get("secondary_spell") is String
					and data.get("unlocked_heroes") is Array):
				for id in data.unlocked_heroes:
					if not id is String:
						return {}
				return data
	return {}
