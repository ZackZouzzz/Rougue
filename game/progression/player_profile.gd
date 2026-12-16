extends RefCounted

const Lang = preload("res://game/ui/language.gd")

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const DEFAULT_PATH := "user://player_profile.json"
const SCHEMA_VERSION := 3
const Codex = Config.Chapters.Codex
var codex := Codex.new()
const Watch = preload("res://game/run/night_watch.gd")
const Weekly = preload("res://game/progression/weekly_challenge.gd")
var weekly: Weekly
var watch := {"elite_ms": 0, "best": 0, "extracted": 0, "mastered": []}

var frost_unlocked := false
var expedition_unlocked := false
const Setup = Weekly.Setup
const STAMPS := {"wasteland": "荒原灯站", "ferry": "断桥渡口", "mine": "熄风矿道", "salt": "潮汐盐场",
	"city": "长夜灯城", "lone_lamp": "矿道孤灯", "trip_mine": "矿道远征", "trip_ferry": "渡口远征",
	"cavern": "烬火幽窟",
	Setup.REVERSE: "盐场逆流", Setup.BANKS: "渡口双岸", Setup.VIGIL: "荒原守夜"}
const Mastery = preload("res://game/progression/beacon_mastery.gd")
var mastery := {}
var stamps := {}
var unlocked_heroes := Heroes.initial_heroes()
var selected_hero := Heroes.LAMPLIGHTER
var secondary_spell := Heroes.DEFAULT_SECONDARY
var selected_difficulty := Config.EASY
var _path: String


func _init(path: String = DEFAULT_PATH) -> void:
	_path = path
	weekly = Weekly.new(path)
	var primary := _read(path)
	var backup := _read(path + ".bak")
	if primary.is_empty() and backup.is_empty():
		return
	var data := primary if not primary.is_empty() else backup
	# A v1 file contains only the Frost Needle unlock. It cannot replace a
	# complete loadout, ledger and watch record from the other copy.
	if data.schema_version == 1 and backup.get("schema_version", 0) > 1:
		data = backup
	expedition_unlocked = primary.get("expedition_unlocked", false) or backup.get("expedition_unlocked", false)
	for saved in [primary, backup]:
		if saved.get("mastery") is Dictionary:
			for key in saved.mastery:
				var rank: Variant = saved.mastery[key]
				if key in Mastery.GOALS and typeof(rank) in [TYPE_FLOAT, TYPE_INT] and rank in [1, 2, 3]:
					mastery[key] = maxi(int(mastery.get(key, 0)), int(rank))
		if saved.has("watch"):
			_merge_watch(saved.watch)
		if saved.get("stamps") is Dictionary:
			for key in saved.stamps:
				var ms = saved.stamps[key]
				if key in STAMPS and typeof(ms) in [TYPE_INT, TYPE_FLOAT] and ms > 0:
					_record(key, int(ms))
	if not data.has("stamps"):
		_import_clears()
	if data.has("codex"):
		codex.restore(data.codex)
	else:
		# A v2 primary can have newer stamps but no ledger of its own.
		if backup.has("codex"):
			codex.restore(backup.codex)
		codex.migrate(stamps)
	frost_unlocked = primary.get("frost_unlocked", false) or backup.get("frost_unlocked", false)
	for saved in [primary, backup]:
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
	if primary != _data() or backup.is_empty() or backup.schema_version == 1:
		_save()


func _merge_watch(saved: Dictionary) -> void:
	# These are independent lifetime records, unlike the current loadout.
	watch.best = maxi(watch.best, saved.best)
	watch.extracted = maxi(watch.extracted, saved.extracted)
	if saved.elite_ms > 0 and (watch.elite_ms == 0 or saved.elite_ms < watch.elite_ms):
		watch.elite_ms = saved.elite_ms
	for hero in saved.mastered:
		if hero not in watch.mastered:
			watch.mastered.append(hero)


func _record(key: String, ms: int) -> bool:
	if not STAMPS.has(key) or ms <= 0 or (stamps.has(key) and int(stamps[key]) <= ms):
		return false
	stamps[key] = ms
	return true


func choose_card(id: StringName, purchase: bool) -> bool:
	var old := codex.save_data()
	if not codex.choose(id, purchase):
		return false
	if _save():
		return true
	codex.restore(old)
	return false


func toggle_gold() -> bool:
	if codex.cleared(2) != Codex.ESSENCE.size():
		return false
	codex.gold = not codex.gold
	if _save():
		return true
	codex.gold = not codex.gold
	return false


# Stage unlocks in memory so the ledger, stamps and loadout share one profile
# commit. A nonempty receipt also covers runs with nothing new to write.
func settle_map(setup: Setup, won: bool, ticks: int, lit: bool, stats: Dictionary) -> Dictionary:
	if not setup.contract.is_empty():
		return _save_stamp(setup.contract, ticks) if won else {"stamp": ""}
	var key := String(setup.level_id)
	var cleared := won and key in Codex.ESSENCE
	var expedition := cleared and setup.difficulty_id != Config.EASY and not expedition_unlocked
	var frost := lit and not frost_unlocked
	var hero := cleared and Heroes.THUNDERCALLER not in unlocked_heroes
	if expedition:
		expedition_unlocked = true
	if frost:
		frost_unlocked = true
	if hero:
		unlocked_heroes.append(Heroes.THUNDERCALLER)
	var receipt: Dictionary
	if not stats.is_empty():
		var previous := int(mastery.get(key, 0))
		var rank := int(Codex.RANK.get(setup.difficulty_id, 0))
		var improved: bool = won and setup.campaign_encounters and rank > previous and stats.get("mastered", false) == true
		if improved:
			mastery[key] = rank
		receipt = settle(key, setup.difficulty_id, won, ticks, stats)
		if improved:
			if not receipt.is_empty():
				receipt.mastery = rank
			elif previous > 0:
				mastery[key] = previous
			else:
				mastery.erase(key)
	else:
		var stamp := "lone_lamp" if cleared and setup.lone_lamp else ""
		receipt = _save_stamp(stamp, ticks, expedition or frost or hero)
	if receipt.is_empty():
		if expedition:
			expedition_unlocked = false
		if frost:
			frost_unlocked = false
		if hero:
			unlocked_heroes.pop_back()
		return {}
	receipt.frost = frost
	receipt.hero = hero
	return receipt


func _stamp(key: String, ticks: int) -> String:
	var improved := stamps.has(key)
	if key.is_empty() or not _record(key, maxi(1, roundi(ticks * 1000.0 / Engine.physics_ticks_per_second))):
		return ""
	return Lang.t("刷新纪录 · " if improved else "新印章 · ") + Lang.t(STAMPS[key])


func settle(key: String, difficulty: StringName, won: bool, ticks: int, stats: Dictionary) -> Dictionary:
	var old := codex.save_data()
	var result := codex.earn(key, difficulty, won, ticks, stats)
	if result.is_empty():
		return {}
	var previous := stamps.duplicate()
	result.first = won and not stamps.has(key)
	result.stamp = _stamp(key, ticks) if won else ""
	if _save():
		return result
	stamps = previous
	codex.restore(old)
	return {}


func can_contract(key: String) -> bool:
	return key in Setup.CONTRACTS and stamps.has(String(Setup.CONTRACTS[key]))


func award(key: String, ticks: int) -> String:
	var receipt := _save_stamp(key, ticks)
	return Lang.t("印章保存失败") if receipt.is_empty() else receipt.stamp


func settle_expedition(route: String, ticks: int) -> Dictionary:
	var key := "trip_" + route
	if not STAMPS.has(key):
		return {}
	var already_unlocked := expedition_unlocked
	expedition_unlocked = true
	var receipt := _save_stamp(key, ticks, not already_unlocked)
	if receipt.is_empty():
		expedition_unlocked = already_unlocked
	return receipt


func _save_stamp(key: String, ticks: int, changed := false) -> Dictionary:
	var old := stamps.duplicate()
	var stamp := _stamp(key, ticks)
	if (changed or not stamp.is_empty()) and not _save():
		stamps = old
		return {}
	return {"stamp": stamp}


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
		if row.get("mode") in Watch.MODES or row.get("mode") == Weekly.MODE:
			continue
		if row.get("level_id") not in ["wasteland", "ferry", "mine", "salt", "city", "cavern"]:
			continue
		var key := String(row.level_id)
		var elapsed = row.get("elapsed_seconds", 0)
		if typeof(elapsed) not in [TYPE_FLOAT, TYPE_INT]:
			continue
		if row.get("mode") == "contract":
			var id = row.get("contract")
			if id is String and id in Setup.CONTRACTS and String(Setup.CONTRACTS[id]) == key:
				_record(id, roundi(elapsed * 1000.0))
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
		if not _save():
			expedition_unlocked = false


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


func can_watch(mode: String) -> bool:
	match mode:
		Watch.ELITE:
			return codex.cleared(1) >= 1
		Watch.MASTERY:
			return codex.cleared(1) == Codex.ESSENCE.size()
		Watch.ENDLESS:
			return codex.cleared(3) == Codex.ESSENCE.size()
	return false


func record_watch(mode: String, hero: StringName, waves: int, ticks: int, won: bool) -> bool:
	if not can_watch(mode) or hero not in unlocked_heroes or waves < 0:
		return false
	var previous := watch.duplicate(true)
	if mode == Watch.ENDLESS:
		watch.best = maxi(watch.best, waves)
		if won and waves % 3 == 0:
			watch.extracted = maxi(watch.extracted, waves)
	elif won and waves == 3:
		if mode == Watch.MASTERY and String(hero) not in watch.mastered:
			watch.mastered.append(String(hero))
		elif mode == Watch.ELITE:
			var ms := maxi(1, roundi(ticks * 1000.0 / Engine.physics_ticks_per_second))
			if watch.elite_ms == 0 or ms < watch.elite_ms:
				watch.elite_ms = ms
	if watch == previous or _save():
		return true
	watch = previous
	return false


func _valid_watch(data: Variant) -> bool:
	if not data is Dictionary or not data.get("mastered") is Array:
		return false
	for key in ["elite_ms", "best", "extracted"]:
		var value: Variant = data.get(key)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or value < 0 or value != int(value):
			return false
		data[key] = int(value)
	for key in data.mastered:
		if not key is String or not Heroes.DEFINITIONS.has(StringName(key)) or data.mastered.count(key) != 1:
			return false
	return data.extracted <= data.best and data.extracted % 3 == 0


func _data() -> Dictionary:
	var data := {"schema_version": SCHEMA_VERSION, "frost_unlocked": frost_unlocked, "codex": codex.save_data(), "watch": watch,
		"expedition_unlocked": expedition_unlocked, "stamps": stamps,
		"unlocked_heroes": Array(unlocked_heroes).map(func(id: StringName) -> String: return String(id)),
		"selected_hero": String(selected_hero), "secondary_spell": String(secondary_spell),
		"selected_difficulty": String(selected_difficulty)}
	# An untouched v3 profile should remain byte-identical after an upgrade.
	if not mastery.is_empty():
		data.mastery = mastery.duplicate()
	return data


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
	if typeof(version) not in [TYPE_FLOAT, TYPE_INT] or (version != 1 and version != 2 and version != SCHEMA_VERSION):
		return {}
	data.schema_version = int(version)
	if data.schema_version == 1:
		return {"schema_version": 1, "frost_unlocked": data.frost_unlocked}
	if not data.get("expedition_unlocked", false) is bool:
		return {}
	if data.has("watch") and not _valid_watch(data.watch):
		return {}
	if data.get("mastery") is Dictionary:
		for key in data.mastery:
			var rank: Variant = data.mastery[key]
			if rank is float and rank == int(rank):
				data.mastery[key] = int(rank)
	if data.get("stamps") is Dictionary:
		for key in data.stamps:
			if data.stamps[key] is float:
				data.stamps[key] = int(data.stamps[key])
	if data.schema_version == SCHEMA_VERSION:
		var ledger := Codex.new()
		if not ledger.restore(data.get("codex")):
			return {}
		data.codex = ledger.save_data()
	else:
		data.erase("codex")
	if not (data.get("selected_hero") is String and data.get("secondary_spell") is String
			and data.get("unlocked_heroes") is Array):
		return {}
	for id in data.unlocked_heroes:
		if not id is String:
			return {}
	return data
