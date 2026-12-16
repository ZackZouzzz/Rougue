extends RefCounted
## Local calendar dates are converted as civil days so DST never moves the reset.
const Setup = preload("res://game/run/run_setup.gd")
const Config = Setup.Config
const Heroes = Setup.Heroes
const Lang = preload("res://game/ui/language.gd")
const MODE := "weekly"
const FIRST_MONDAY := "2026-11-09"
const WEEK_SECONDS := 604800
# Append a new [first_week, rules] when changing gameplay. Never reassign past weeks.
const ERAS := [[0, 1]]
const RULES := 1
const MAPS := [Setup.MINE, Setup.FERRY, Setup.SALT, Setup.CITY, Setup.CAVERN, Setup.WASTELAND]
const PAIRS := [
	[Heroes.NIGHTWATCH, Config.VOLT], [Heroes.THUNDERCALLER, Config.FIRE],
	[Heroes.NIGHTWATCH, Config.WIND], [Heroes.LAMPLIGHTER, Config.ICE],
	[Heroes.THUNDERCALLER, Config.WIND], [Heroes.LAMPLIGHTER, Config.WIND],
]
var prefix: String


func _init(profile_path: String) -> void:
	prefix = profile_path.get_basename() + "-weekly-"


static func week_of(date: String) -> int:
	var days := Time.get_unix_time_from_datetime_string(date) - Time.get_unix_time_from_datetime_string(FIRST_MONDAY)
	return floori(float(days) / WEEK_SECONDS)


static func today() -> int:
	return week_of(Time.get_date_string_from_system(false))


static func monday(index: int) -> String:
	return Time.get_date_string_from_unix_time(Time.get_unix_time_from_datetime_string(FIRST_MONDAY) + index * WEEK_SECONDS)


static func rules_for(index: int) -> int:
	var rules := 0
	for era in ERAS:
		if index >= era[0]:
			rules = era[1]
	return rules


static func seed_for(index: int) -> int:
	var key := "watch/%d/%s" % [rules_for(index), monday(index)]
	return key.sha256_text().left(7).hex_to_int() + 1


static func make_setup(index: int) -> Setup:
	if rules_for(index) != RULES:
		return null
	@warning_ignore("integer_division")
	var cycle := index / MAPS.size()
	var pair: Array = PAIRS[(index + cycle) % PAIRS.size()]
	var pick := Setup.player_pick(pair[0], pair[1])
	var difficulty := Config.HARD if (index + cycle) % 3 == 1 else Config.NORMAL
	var setup := Setup.new(MAPS[index % MAPS.size()], seed_for(index), {Setup.HOST_ID: pick}, difficulty)
	setup.weekly_index = index
	return setup


func path_for(index: int) -> String:
	return prefix + monday(index) + ".json"


func read_score(index: int) -> Dictionary:
	var path := path_for(index)
	if rules_for(index) != RULES:
		return {"error": "周挑战规则版本不兼容"}
	if not FileAccess.file_exists(path):
		return {"rules": RULES, "monday": monday(index), "seed": seed_for(index),
			"config": Config.fingerprint(), "attempts": 0, "wins": 0, "best_ticks": 0}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {"error": "周记录损坏，原文件已保留"}
	var data: Dictionary = json.data
	if (not data.get("config") is String or not data.get("monday") is String
			or typeof(data.get("rules")) not in [TYPE_INT, TYPE_FLOAT]
			or typeof(data.get("seed")) not in [TYPE_INT, TYPE_FLOAT]):
		return {"error": "周记录损坏，原文件已保留"}
	if (data.get("rules") != RULES or data.get("monday") != monday(index)
			or data.get("seed") != seed_for(index) or data.get("config") != Config.fingerprint()):
		return {"error": "周挑战规则版本不兼容"}
	for key in ["attempts", "wins", "best_ticks"]:
		if typeof(data.get(key)) not in [TYPE_INT, TYPE_FLOAT] or data[key] < 0 or data[key] > 2147483647 or data[key] != int(data[key]):
			return {"error": "周记录损坏，原文件已保留"}
		data[key] = int(data[key])
	if data.wins > data.attempts or (data.wins == 0) != (data.best_ticks == 0):
		return {"error": "周记录损坏，原文件已保留"}
	return data


func record(index: int, ticks: int, won: bool) -> Dictionary:
	var data := read_score(index)
	if data.has("error"):
		return data
	if ticks < 1:
		return {"error": "保存失败，请重试"}
	data.attempts += 1
	var improved: bool = won and (data.best_ticks == 0 or ticks < data.best_ticks)
	if won:
		data.wins += 1
		if improved:
			data.best_ticks = ticks
	var path := path_for(index)
	var pending := "%s.%d.tmp" % [path, OS.get_process_id()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return {"error": "保存失败，请重试", "retryable": true}
	var contents := JSON.stringify(data)
	file.store_string(contents)
	file.close()
	if FileAccess.get_file_as_string(pending) != contents or DirAccess.rename_absolute(
			ProjectSettings.globalize_path(pending), ProjectSettings.globalize_path(path)) != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pending))
		return {"error": "保存失败，请重试", "retryable": true}
	data.improved = improved
	return data


static func summary(data: Dictionary) -> String:
	if data.has("error"):
		return Lang.t(data.error)
	if data.attempts == 0:
		return Lang.t("尚未挑战  ·  只记成绩，不发放章节奖励")
	var best := Lang.t("最快通关 %.2f 秒") % (data.best_ticks / 60.0) if data.wins else Lang.t("暂无通关记录")
	return Lang.t("通关 %d / %d  ·  %s") % [data.wins, data.attempts, best]
