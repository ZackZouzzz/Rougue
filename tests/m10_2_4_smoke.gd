extends SceneTree
## Standalone on source or exported packs. Timers run on the battle clock at 60 Hz.
const Config = preload("res://game/content/combat_config.gd")
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Snapshot = preload("res://game/run/coop_snapshot.gd")
const App = preload("res://game/app/app.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	print("PASS | " if ok else "FAIL | ", message)
	failures += int(not ok)


func _start(level := Setup.ECHO_FIELD, hosted := false) -> Run:
	var run := App.LEVEL_SCENES[level].instantiate() as Run
	run.setup = Setup.new(level, 10204, {1: {}, 2: {}} if hosted else {}, Config.EASY)
	run.is_hosted = hosted
	root.add_child(run)
	run.set_physics_process(false)
	run._director.enabled = false
	run.combat.auto_cast = false
	for actor in run._director.get_children():
		actor.free()
	run._player.position = Vector3.ZERO
	return run


func _cast(run: Run, point := Vector3.ZERO) -> bool:
	run.combat.advance(0, point, run._director.get_children())
	return run.combat.elemental.cast(Config.FUSE_RULE)


func _step(run: Run, count: int) -> void:
	for i in count:
		run.combat.elemental.fuse.advance(run._director.get_children(), true, run.combat.elemental._apply_spell, {})


func _verify() -> void:
	_check(not Config.spell_ids().has(Config.FUSE) and not Setup.Heroes.allows_secondary(Setup.Heroes.LAMPLIGHTER, Config.FUSE, true)
		and not Setup.Heroes.DEFINITIONS.has(Setup.Heroes.ECHO), "Trial gear stays outside normal and expedition picks")
	for level in Setup.ECHO_LEVELS:
		var sample := _start(level)
		var fire: bool = level in [Setup.ECHO_FIELD, Setup.ECHO_MINE]
		var progress := sample.progression
		_check(sample.setup.difficulty_id == Config.NORMAL and progress.equipped_spells() == [Config.FUSE, Config.FIRE if fire else Config.ICE],
			"Normal trial kit %s" % level)
		var valid := progress.has_projectile()
		var saw_reaction := false
		for i in 30:
			progress.grant_relics(1)
			progress.open_next_offer()
			valid = valid and progress.offer_options.size() == 3
			for id in progress.offer_options:
				if Config.upgrade(id).get("requires", "") == "reaction":
					saw_reaction = true
			progress.accept_choice(progress.offer_id, progress.offer_options[0])
		_check(valid and saw_reaction != fire, "Three legal choices, reaction cards only with frost %s" % level)
		sample.free()
	var run := _start()
	var lamp := run.objective
	var fuse := run.combat.elemental.fuse
	_check(not _cast(run) and fuse.casts == 0, "No target does not cast")
	var near := run._director.add_chaser(Vector3(0.5, 0, 0))
	var far := run._director.add_chaser(Vector3(3.75, 0, 0))
	var off := run._director.add_chaser(Vector3(2, 0, 0.41))
	for enemy in [near, far, off]:
		enemy.health = 500
	lamp.advance(Vector3.RIGHT, true)
	run.progression.grant_upgrade(&"upg_refract")
	run.progression.grant_upgrade(&"upg_split")
	_check(_cast(run) and fuse.returns == 1, "Core accepts one return")
	_step(run, 41)
	_check(near.health == 500, "Warmup holds damage")
	run.set_physics_process(true)
	paused = true
	await process_frame
	await process_frame
	run.set_physics_process(false)
	paused = false
	_check(fuse.lines[0].age == 41, "Pause freezes fuse")
	_step(run, 4)
	_check(near.health == 468 and far.health == 500, "Front hits near target first")
	_step(run, 22)
	_check(near.health == 455 and far.health == 455 and off.health == 500 and fuse.hits == 4,
		"Each pass hits once for 32 then 13, width 0.8")
	lamp.advance(Vector3.FORWARD, true)
	_check(fuse.echoes == 1 and fuse.lines.size() == 1 and fuse.lines[0].a == Vector3.RIGHT
		and fuse.lines[0].b == Vector3.RIGHT * 5 and not fuse.lines[0].reverse, "Recall replays at old lamp along stored axis")
	_step(run, 55)
	_check(far.health == 436 and near.health == 455 and fuse.echo_hits == 1 and run.combat.bolts.get_child_count() == 0,
		"60 percent replay can miss, never splits, refracts or reverses")
	_step(run, 423)
	lamp.advance(Vector3.ZERO, true)
	_cast(run)
	lamp.advance(Vector3.ZERO, true)
	_check(fuse.echoes == 1, "Recall at 478 ticks is too early")
	_step(run, 2)
	lamp.advance(Vector3.ZERO, true)
	lamp.advance(Vector3.ZERO, true)
	_check(fuse.echoes == 1, "Cooling recall cannot donate a stale recording")
	lamp.advance(Vector3.ZERO, true)
	_cast(run)
	lamp.advance(Vector3.ZERO, true)
	_check(fuse.echoes == 2 and fuse.lines.size() == 3, "One fresh recall at 480 ticks")
	_step(run, 480)
	lamp.drop_carried_lamp(Vector3.ZERO)
	_cast(run)
	lamp.advance(Vector3.ZERO, true)
	_check(fuse.echoes == 2, "Forced drop is not an active placement")
	run.free()

	run = _start(Setup.ECHO_MINE)
	await physics_frame
	await physics_frame
	var wall := run._director.add_chaser(Vector3(3, 0, -2))
	var target := run._director.add_chaser(Vector3(1, 0, -2))
	wall.health = 200
	target.health = 200
	fuse = run.combat.elemental.fuse
	_check(_cast(run, Vector3(0, 0, -2)) and is_equal_approx(fuse.lines[0].b.x, 2.35), "Mine wall clips fire line")
	_step(run, 55)
	_check(wall.health == 200 and target.health == 168, "No damage through mine rock")
	target.health = 0
	_check(not _cast(run, Vector3(0, 0, -2)), "Hidden target cannot start a cast")
	run.free()

	run = _start(Setup.ECHO_FIELD, true)
	var other := run.party.members[2].combat.elemental.fuse
	fuse = run.combat.elemental.fuse
	target = run._director.add_chaser(Vector3.RIGHT * 2)
	target.health = 200
	fuse.register_hit(target, Config.FIRE)
	other.register_hit(target, Config.FUSE)
	_check(fuse.pairs + other.pairs == 0, "Each caster owns the two-hit window")
	_step(run, 121)
	fuse.register_hit(target, Config.FUSE)
	_check(fuse.pairs == 0, "Marks expire after two seconds")
	fuse.register_hit(target, Config.FIRE)
	_step(run, 89)
	_check(target.health == 192, "Two delayed ticks before 1.5s")
	_step(run, 1)
	fuse.register_hit(target, Config.FIRE)
	fuse.register_hit(target, Config.FUSE)
	_check(fuse.pairs == 1 and target.health == 188 and run.combat.reaction_count == 0, "12 total, no recursion during ICD")
	_step(run, 90)
	fuse.register_hit(target, Config.FIRE)
	fuse.register_hit(target, Config.FUSE)
	_check(fuse.pairs == 2, "Pair rearms after three seconds")
	run.party.advance_lamp(true)
	fuse.cast(Vector3.ZERO, Vector3.RIGHT)
	other.cast(Vector3.ZERO, Vector3.FORWARD)
	run.party.request_lamp(2)
	run.party.advance_lamp(false)
	var packet := Snapshot.capture(run, 2)
	_check(other.echoes == 1 and fuse.echoes == 0 and packet.echo[1].size() == 3, "Only recalling guest echoes, snapshot includes all fronts")
	fuse.sync(packet.echo[0], packet.echo[1])
	_check(fuse.echoes == 1 and fuse.hint().contains("8"), "Guest sees own cooldown")
	run.free()
	await process_frame
	OS.delay_msec(140)
	print("M10.2.4 smoke finished with %d failure(s)." % failures)
	quit(failures)
