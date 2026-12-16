extends SceneTree
## Run with --fixed-fps 60, or externally against the exported --main-pack.
const Config = preload("res://game/content/combat_config.gd")
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Snapshot = preload("res://game/run/coop_snapshot.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS | " if ok else "FAIL | ", label)
	failures += int(not ok)


func _start(mode: StringName, peers := 1, trial := false) -> Run:
	var scene := "run" if trial else "full_run"
	var run := load("res://game/run/%s.tscn" % scene).instantiate() as Run
	var picks := {}
	for id in range(1, peers + 1):
		picks[id] = Setup.player_pick(Setup.Heroes.LAMPLIGHTER, Config.VOLT)
	run.is_hosted = peers > 1
	run.setup = Setup.new(Setup.TRIAL if trial else Setup.WASTELAND, 713, picks, mode)
	root.add_child(run)
	run.set_physics_process(false)
	run._director.enabled = false
	run.combat.auto_cast = false
	run._player.position = run.objective.station.position
	return run


func _light(run: Run, last := false) -> void:
	if last:
		for i in range(1, run.objective.stations.size()):
			run.objective.stations[i].lit = true
			run.objective.lit_count += 1
	run.objective.station.charged_ticks = run.objective.required_ticks() - 1
	run.request_lamp_toggle()
	run._physics_process(1.0 / 60.0)


func _verify() -> void:
	for mode in [Config.HARD, Config.NIGHTMARE]:
		var run := _start(mode)
		run.health.current_health = 50
		_light(run)
		_check(run.health.current_health == (68 if mode == Config.HARD else 62)
			and run.health.protection_ticks == 0, "Half HP earns a heal but no early protection")
		run.free()
		run = _start(mode)
		run.health.current_health = 35
		var ticks := 75 if mode == Config.HARD else 60
		var expected := 53 if mode == Config.HARD else 47
		_light(run, true)
		_check(run.objective.lit_count == 3 and run.boss_spawned and run.health.current_health == expected
			and run.health.protection_ticks == ticks, "Last beacon %s spawns boss and grants relief" % mode)
		run._record_light(run.objective.station)
		_check(run.health.current_health == expected, "Duplicate event cannot heal twice")
		paused = true
		run.set_physics_process(true)
		await process_frame
		await process_frame
		run.set_physics_process(false)
		paused = false
		_check(run.health.protection_ticks == ticks, "Pause freezes protection")
		for i in ticks - 1:
			run.health.advance_tick()
		run.health.take_damage(15)
		_check(run.health.current_health == expected, "Protected through final tick")
		run.health.advance_tick()
		run.health.take_damage(15)
		_check(run.health.current_health == expected - 15, "Protection expires")
		run.free()
	for mode in [Config.NORMAL, Config.EASY, Config.HARD]:
		var run := _start(mode, 1, mode == Config.HARD)
		run.health.current_health = 50
		_light(run, mode != Config.HARD)
		_check(run.health.current_health == (74 if mode == Config.NORMAL else 50) and run.health.protection_ticks == 0,
			"Regular campaign heal only, no protection outside high difficulty wasteland %s" % mode)
		run.free()
	var host := _start(Config.HARD, 4)
	var inside := host.party.members[2]
	var outside := host.party.members[3]
	var down := host.party.members[4]
	host.health.current_health = 99
	host.health.protection_ticks = 110
	inside.actor.position = host._player.position + Vector3.RIGHT
	outside.actor.position = host._player.position + Vector3.RIGHT * 5
	down.actor.position = host._player.position
	inside.health.current_health = 45
	outside.health.current_health = 45
	down.health.current_health = 0
	_light(host, true)
	_check(host.health.current_health == 99 and host.health.protection_ticks == 109, "Above half keeps longer protection without healing")
	_check(inside.health.current_health == 55 and inside.health.protection_ticks == 75, "Guest inside the circle benefits")
	_check(outside.health.current_health == 45 and outside.health.protection_ticks == 0, "Outside guest excluded")
	_check(down.health.current_health == 0 and down.health.protection_ticks == 0, "Downed guest stays down")
	var packet := Snapshot.capture(host, 2)
	_check(packet.health[0] == 55 and packet.players[1][9] == 75, "Snapshot carries guest life and protection")
	host.free()
	await process_frame
	OS.delay_msec(120)
	print("M10.2.3 smoke finished with %d failure(s)." % failures)
	quit(failures)
