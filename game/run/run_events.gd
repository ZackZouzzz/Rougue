extends RefCounted
## Single-player encounters use combat ticks, independent of the upgrade and spawn RNGs.
const Config = preload("res://game/content/combat_config.gd")
const Lang = preload("res://game/ui/language.gd")
const WINDOW := 35
const TITLES := {"market": "暗灯商队", "camp": "旅人补给", "trial": "守夜委托"}
const NAMES := {
	"fire": "失控燃烧", "volt": "雷电过载", "ice": "极寒之血", "wind": "狂风契约", "glass": "玻璃灯芯",
	"heal": "热汤", "roll": "命运签", "hunt": "驱散暗影", "dodge": "无伤守夜",
}
const NORMAL := [[45, "camp"], [180, "trial"]]
const HARD := [[30, "market"], [95, "trial"], [160, "camp"], [245, "market"], [370, "trial"], [510, "camp"]]
const NIGHT := [[18, "market"], [95, "trial"], [160, "camp"], [245, "market"], [370, "trial"], [455, "market"], [550, "camp"]]
var schedule := []
var nightmare := false
var ticket := 0
var kind := ""
var options: Array[String] = []
var expires := 0
var contracts: Array[String] = []
var task := ""
var deadline := 0
var start_kills := 0
var start_hits := 0
var materials := 0
var history: Array[Dictionary] = []
var notice := ""
var notice_end := 0
var _rng := RandomNumberGenerator.new()
var _hz := Engine.physics_ticks_per_second


func configure(difficulty: StringName, run_seed: int) -> void:
	nightmare = difficulty == Config.NIGHTMARE
	schedule = NIGHT if nightmare else (HARD if difficulty == Config.HARD else NORMAL)
	_rng.seed = hash([run_seed, &"night_events"])


func _deal(run) -> void:
	options.clear()
	if kind == "camp":
		options.assign(["heal", "roll"])
	elif kind == "trial":
		options.assign(["hunt", "dodge"])
	else:
		var elements: Array[String] = []
		var common: Array[String] = []
		var stacks: Dictionary = run.progression.upgrade_stacks
		if stacks.has(&"fire_embers") and "fire" not in contracts:
			elements.append("fire")
		if stacks.has(&"ice_freeze") and "ice" not in contracts:
			elements.append("ice")
		if run.progression.spell_level(Config.VOLT) > 0 and "volt" not in contracts:
			elements.append("volt")
		for id in ["wind", "glass"]:
			if id not in contracts:
				common.append(id)
		# Prioritize one relevant elemental trade without crowding out general builds.
		if not elements.is_empty():
			options.append(elements.pop_at(_rng.randi_range(0, elements.size() - 1)))
		while options.size() < 2 and not common.is_empty():
			options.append(common.pop_at(_rng.randi_range(0, common.size() - 1)))
		if options.size() < 2 and not elements.is_empty():
			options.append(elements[0])


func advance(run) -> void:
	if schedule.is_empty():
		return
	var now: int = run.elapsed_ticks
	if task != "":
		_check_task(run)
	if kind != "" and now >= expires:
		_close(run, "expired")
	while ticket < schedule.size() and now >= int(schedule[ticket][0]) * _hz:
		var slot: Array = schedule[ticket]
		ticket += 1
		expires = (int(slot[0]) + WINDOW) * _hz
		if now >= expires or run.boss_spawned:
			continue
		kind = slot[1]
		_deal(run)
		if options.is_empty():
			kind = ""
	if run.boss_spawned and kind != "":
		_close(run, "boss")


func _close(run, choice: String) -> void:
	history.append({"at": run.elapsed_ticks, "event": kind, "options": options.duplicate(), "choice": choice})
	kind = ""
	options.clear()


func _notify(run, text: String) -> void:
	notice = text
	notice_end = run.elapsed_ticks + 3 * _hz


func hunt_target() -> int:
	return 24 if nightmare else 16


func seconds(id: String) -> int:
	return 25 if id == "hunt" else (20 if nightmare else 15)


func reward() -> int:
	return 2 if nightmare else 1


func _check_task(run) -> void:
	var success := false
	if task == "dodge":
		if run.health.hits_taken == start_hits and run.elapsed_ticks < deadline:
			return
		success = run.health.hits_taken == start_hits
	else:
		success = run.defeated_count - start_kills >= hunt_target()
		if not success and run.elapsed_ticks < deadline:
			return
	history.append({"at": run.elapsed_ticks, "task": task, "success": success})
	task = ""
	if success:
		run.progression.grant_relics(1)
		materials += reward()
		_notify(run, Lang.t("委托达成 · 材料 +%d") % reward())
	else:
		_notify(run, Lang.t("委托结束 · 未达成"))


func hp_after(id: String, hp: int) -> int:
	var cost := 0
	if id == "glass":
		cost = 35 if nightmare else 30
	if id == "wind":
		cost = 20 if nightmare else 15
	return maxi(1, roundi(hp * (100 - cost) / 100.0))


func allowed(run, choice: String) -> bool:
	if choice == "heal":
		return run.health.current_health < run.health.max_health
	return true


func choose(run, expected: int, choice: String) -> bool:
	if (kind.is_empty() or expected != ticket or run.elapsed_ticks >= expires
			or run.progression.offer_id != 0 or run.outcome != run.Outcome.ACTIVE):
		return false
	if choice == "skip":
		_close(run, choice)
		return true
	if choice not in options or not allowed(run, choice):
		return false
	var mode := kind
	_close(run, choice)
	if mode == "market":
		contracts.append(choice)
		_sign(run, choice)
	elif mode == "trial":
		task = choice
		deadline = run.elapsed_ticks + seconds(choice) * _hz
		start_kills = run.defeated_count
		start_hits = run.health.hits_taken
		return true
	elif choice == "heal":
		run.health.restore_health(30)
	elif choice == "roll":
		run.progression.rerolls += 1
	_notify(run, Lang.t(NAMES[choice]))
	return true


func _sign(run, id: String) -> void:
	var magic = run.combat.elemental
	match id:
		"fire":
			run.fire_trail.field_scale = 2.3 if nightmare else 2.0
			magic.fire_direct_scale = 0.70 if nightmare else 0.75
		"volt":
			magic.pulse_period = 0.4 if nightmare else 0.5
			magic.pulse_range = 0.65 if nightmare else 0.70
			magic.shorten_pulse()
		"ice":
			magic.skills.freeze_scale = 2.0 if nightmare else 1.8
			run._player.move_speed *= 0.93 if nightmare else 0.95
		"wind":
			run._player.move_speed *= 1.35 if nightmare else 1.25
		"glass":
			run.combat.spell_scale = 1.8 if nightmare else 1.6
	if id in ["wind", "glass"]:
		var life = run.health
		life.max_health = hp_after(id, life.max_health)
		life.current_health = mini(life.current_health, life.max_health)
		life.health_changed.emit(life.current_health, life.max_health)


func summary() -> String:
	var labels := PackedStringArray()
	for id in contracts:
		labels.append(Lang.t(NAMES[id]))
	if materials > 0:
		labels.append(Lang.t("委托材料 +%d") % materials)
	return "  ·  ".join(labels)
