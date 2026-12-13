extends SceneTree
## Also runs on exported assets via --main-pack and an external --script.
const Config = preload("res://game/content/combat_config.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Run = preload("res://game/run/run.gd")
const Combat = preload("res://game/combat/spell_combat.gd")
const Snapshot = preload("res://game/run/coop_snapshot.gd")
const Shield = preload("res://game/world/bridge_shield.gd")
const Chaser = preload("res://game/world/chaser.gd")
const STEP := 1.0 / 60.0
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	print("PASS | " if ok else "FAIL | ", message)
	failures += int(not ok)


func _start(level := Setup.WASTELAND, hosted := false) -> Run:
	var scene := "mine_run" if level == Setup.MINE else "full_run"
	var run := load("res://game/run/%s.tscn" % scene).instantiate() as Run
	var pick := Setup.player_pick(Setup.Heroes.THUNDERCALLER, &"")
	run.setup = Setup.new(level, 42042, {1: pick, 2: pick} if hosted else {1: pick})
	run.is_hosted = hosted
	root.add_child(run)
	run.set_physics_process(false)
	run._director.enabled = false
	run.combat.auto_cast = false
	for actor in run._director.get_children():
		actor.free()
	run._player.position = Vector3.ZERO
	return run


func _target(run: Run, point: Vector3, hp := 100) -> Chaser:
	var enemy := run._director.add_chaser(point)
	enemy.health = hp
	enemy.move_speed = 0
	return enemy


func _cast(run: Run, combat: Combat, origin := Vector3.ZERO) -> bool:
	combat.elemental.advance(0.0, origin, run._director.get_children(), false, combat._query)
	return combat.elemental.cast(Config.spell(Config.VOLT))


func _step(run: Run, count: int, point := Vector3.ZERO) -> void:
	for i in count:
		run.combat.advance(STEP, point, run._director.get_children())


func _verify() -> void:
	for map in [Setup.WASTELAND, Setup.MINE]:
		var run := _start(map)
		var magic := run.combat.elemental
		_check(not _cast(run, run.combat) and magic.pulse_ticks == 0, "Empty cast creates no pulse")
		var group: Array[Chaser] = []
		for pos in [Vector3(-1.8,0,-1.1), Vector3(1.5,0,-0.7), Vector3(-0.4,0,2.3), Vector3(2.3,0,0)]:
			group.append(_target(run, pos, 500))
		_check(_cast(run, run.combat) and magic.pulse_ticks == 120, "Chain starts a two second window")
		var before := group.map(func(e): return e.health)
		group[0].status.aura = &"FIRE"
		var reactions := run.combat.reaction_count
		_step(run, 29)
		_check(before == group.map(func(e): return e.health), "No early hit")
		paused = true
		run.set_physics_process(true)
		await process_frame
		await process_frame
		run.set_physics_process(false)
		paused = false
		_check(magic.pulse_ticks == 91, "Pause holds pulse timer")
		_step(run, 1)
		_check(group[0].health == before[0] - 3 and group[1].health == before[1] - 3
			and group[2].health == before[2] and group[3].health == before[3] - 3, "Three nearest unique targets")
		_check(group[0].status.aura == &"FIRE" and run.combat.reaction_count == reactions
			and group[0].status.stun_ticks == 0, "Secondary damage bypasses aura, reactions and control")
		if DisplayServer.get_name() != "headless":
			await process_frame
			await RenderingServer.frame_post_draw
			var folder := OS.get_environment("ROUGUE_CROWD_SHOTS")
			if not folder.is_empty():
				root.get_texture().get_image().save_png(folder.path_join("pulse-%s.png" % map))
		_step(run, 90)
		var lost := 0
		for i in group.size():
			lost += before[i] - group[i].health
			group[i].position = Vector3(5.2 + i * 0.5, 0, 0)
		_check(lost == 36 and magic.pulse_ticks == 0, "%s clustered 4 x 3 x 3 damage" % map)
		_cast(run, run.combat)
		before = group.map(func(e): return e.health)
		_step(run, 30)
		_check(before == group.map(func(e): return e.health), "%s distant line outside pulse" % map)
		_step(run, 30, Vector3(3, 0, 0))
		_check(group[0].health == before[0] - 3 and group[3].health == before[3], "Moving caster acquires new targets")
		_step(run, 90)
		_check(magic.pulse_ticks == 0, "Pulse expires even without targets")
		run.free()
	_refresh_and_cover()
	_party()
	await process_frame
	OS.delay_msec(140) # Release map music on the mixer thread.
	print("M10.2.2 smoke finished with %d failure(s)." % failures)
	quit(failures)


func _refresh_and_cover() -> void:
	var run := _start()
	run.objective.carrying = false
	run.objective.lamp.position = Vector3.ZERO
	var targets: Array[Chaser] = []
	for i in 5:
		targets.append(_target(run, Vector3.RIGHT * (3.6 + 0.1 * i), 500))
	_cast(run, run.combat)
	_step(run, 25)
	_cast(run, run.combat)
	var before := targets.map(func(e): return e.health)
	_step(run, 5)
	_check(targets[3].health == before[3] - 3 and targets[4].health == before[4]
		and run.combat.elemental.pulse_ticks == 115, "Empowered fourth hit, extra range, refresh keeps cadence")
	var shield := Shield.new()
	run.add_child(shield)
	shield.position = Vector3.RIGHT
	shield.set_active(true)
	targets[0].spell_cover = shield
	_step(run, 30)
	_check(targets[0].health == before[0] - 3 and targets[4].health == before[4] - 3,
		"Cover blocks new pulses and permits another target")
	targets[1].health = 3
	targets[1].status.ignite(180, 30, 1.5)
	_step(run, 30)
	run.fire_trail.advance(85, run._director.get_children(), run.combat)
	_check(run.defeated_count == 1 and run.fire_trail.fields.size() == 1 and run.progression.get_child_count() == 1,
		"Pulse kill drops XP once and preserves fire trail")
	run.free()


func _party() -> void:
	var run := _start(Setup.WASTELAND, true)
	var guest := run.party.members[2]
	guest.combat.auto_cast = false
	var enemy := _target(run, Vector3(6, 0, 0))
	var origin := Vector3(5, 0, 0)
	_cast(run, guest.combat, origin)
	for i in 30:
		guest.combat.advance(STEP, origin, run._director.get_children())
	var state := Snapshot.capture(run, 2)
	var events: Array = state.feedback.filter(func(e): return e[1] == &"volt_pulse")
	_check(enemy.health == 77 and run.combat.elemental.pulse_ticks == 0 and events.size() == 1
		and events[0][2] == origin, "Guest pulse owned and replicated once at the caster")
	guest.health.last_light_ready = false
	guest.health.take_damage(999)
	run.party.advance_spells(STEP, run._director.get_children())
	_check(guest.combat.elemental.pulse_ticks == 0, "Downed guest loses remaining pulses")
	run.free()
