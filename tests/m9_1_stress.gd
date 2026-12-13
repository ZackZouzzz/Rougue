extends Node
## Synthetic dense encounter, separate from normal-speed playthroughs and the M5 baseline.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Branch = preload("res://game/content/frost_branch.gd")
const Config = preload("res://game/content/combat_config.gd")
const MINE = preload("res://game/run/mine_run.tscn")
const SALT = preload("res://game/run/salt_run.tscn")
var _ember := OS.get_environment("ROUGUE_EMBER_STRESS") == "1"

var _run: Run
var _frames: Array[int] = []
var _last := 0
var _peak_bolts := 0
var _peak_zones := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9413
	if _ember:
		_run = SALT.instantiate()
		_run.setup = Setup.new(Setup.SALT, 9413)
	else:
		_run = MINE.instantiate()
		_run.setup = Setup.new(Setup.MINE, 9413, {}, Config.NORMAL, Branch.HAIL)
	add_child(_run)
	if _ember:
		_run.combat.elemental.fire_branch = &"ember"
	_run._director.enabled = false
	_run.objective.guards_requested.disconnect(_run._director.add_station_guards)
	_run.health.protection_ticks = 999999
	_run.progression.level = 1000000
	for id in [&"upg_multicast", &"upg_multicast", &"upg_multicast", &"upg_split", &"upg_boomerang", &"upg_refract"]:
		_run.progression.grant_upgrade(id)
	_run.objective.advance(Vector3.ZERO, true)
	_run._player.position = Vector3.LEFT * 3.6
	get_tree().physics_frame.connect(_fill)


func _fill() -> void:
	for i in range(_run.enemy_count(), 200):
		var point := Vector3(_rng.randf_range(-1.9, 1.9), 0, _rng.randf_range(-4.0, 4.0))
		var enemy := _run._director.add_chaser(point)
		enemy.move_speed = 0.0
	var combat := _run.combat.elemental
	if _ember and _run.elapsed_ticks % 12 == 0:
		combat.cooldowns[Config.FIRE] = 0.0
	elif not _ember and _run.elapsed_ticks % 2 == 0:
		combat.cooldowns[Config.ICE] = 0.0
	_peak_bolts = maxi(_peak_bolts, _run.combat.bolts.get_child_count())
	_peak_zones = maxi(_peak_zones, combat._zones.size())


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last and _run.elapsed_ticks >= 120:
		_frames.append(now - _last)
	_last = now
	if _run.elapsed_ticks < 32 * 60:
		return
	_frames.sort()
	var report := {"p95_ms": _frames[ceili(0.95 * _frames.size()) - 1] / 1000.0,
		"frames": _frames.size(), "peak_bolts": _peak_bolts, "peak_zones": _peak_zones,
		"resolution": str(get_window().size), "casts": _run.combat.elemental.frost_casts,
		"hits": _run.combat.elemental.frost_hits, "refractions": _run.stats.refractions}
	if _ember:
		report.erase("casts")
		report.hits = _run.combat.elemental.fire_hits
		report.fields = _run.combat.elemental.ember_zones
	var output := JSON.stringify(report)
	print(output)
	var path := OS.get_environment("ROUGUE_STRESS_RESULT")
	if not path.is_empty():
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(output)
	get_tree().quit()
