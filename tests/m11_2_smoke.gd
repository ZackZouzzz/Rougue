extends SceneTree
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")
const Skills = Config.Skills
const Progress = preload("res://game/progression/run_progression.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Lang = preload("res://game/ui/language.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("FAIL | " + label)
		failures += 1
	else:
		print("PASS | ", label)


func _verify() -> void:
	_drafts()
	_volt()
	_ice()
	_wind()
	await _pause_and_fx()
	await process_frame
	OS.delay_msec(180)
	print("M11.2 smoke finished with %d failure(s)." % failures)
	quit(failures)


func _pause_and_fx() -> void:
	for key in [Config.VOLT, Config.ICE, Config.WIND]:
		var run := _run(key)
		var magic := run.combat.elemental
		var fx := magic.skills
		var foe := _foe(run, 1.5, 30000)
		foe.move_speed = 0.0
		for i in 6:
			var other := _foe(run, 0.75 + i * 0.6, 30000)
			other.position.z = 1.0 if i % 2 == 0 else -1.0
			other.move_speed = 0.0
		magic._enemies = run._director.get_children()
		for i in 360:
			var point := Vector3(cos(i * 0.022), 0, sin(i * 0.022)) * 1.52
			fx.advance(magic, i + 1, point)
			if i % 60 == 0:
				magic._apply_spell(Config.spell(key), foe, 12, false, false, {}, Vector3.LEFT)
		var state := [fx.charge, fx._shield_wait, fx._moving, fx.ultimates, fx._winds.size(), fx._trail.size()]
		run.set_physics_process(true)
		paused = true
		await process_frame
		await process_frame
		run.set_physics_process(false)
		paused = false
		_check(state == [fx.charge, fx._shield_wait, fx._moving, fx.ultimates, fx._winds.size(), fx._trail.size()] and run.elapsed_ticks == 0, "Pause freezes " + String(key))
		fx.advance(magic, 361, Vector3.ZERO)
		await process_frame
		run.free()
		await process_frame


func _drafts() -> void:
	for key in Skills.TREES:
		for id in Skills.TREES[key]:
			var rule := Config.upgrade(id)
			if not Lang.EN.has(rule.name) or not Lang.EN.has(rule.description):
				_check(false, "Missing translation " + String(id))
	for cap in [1, 2]:
		var p := Progress.new()
		p.set_starting_spell(Config.ICE)
		p.add_starting_spell(Config.WIND)
		p.trees_enabled = true
		p.evolution_limit = cap
		p.grant_upgrade(&"ice_age")
		p.grant_upgrade(&"volt_shock")
		_check(p.upgrade_stacks.is_empty(), "Reject missing prerequisite and wrong spell")
		for key in [Config.WIND, Config.ICE]:
			for id in Skills.TREES[key]:
				p.grant_upgrade(id)
		_check(Skills.evolutions(p.upgrade_stacks) == cap, "Evolution cap %d" % cap)
		var saved: Dictionary = JSON.parse_string(JSON.stringify(p.upgrade_stacks))
		var prior := p.upgrade_stacks.duplicate()
		p.upgrade_stacks.clear()
		p.restore_upgrades(saved)
		_check(prior == p.upgrade_stacks, "Restore across sorted JSON keys")
		p.free()
	for value in 60:
		var p := Progress.new()
		p.set_run_seed(value)
		p.trees_enabled = true
		p.set_starting_spell([Config.WIND, Config.ICE, Config.VOLT][value % 3])
		p.add_starting_spell(Config.FIRE)
		p.grant_relics(45)
		for step in 45:
			p.open_next_offer()
			if step == 1 or step == 4:
				p.reroll(p.offer_id)
			var c := p.offer_options
			if c.size() != 3 or c[0] == c[1] or c[1] == c[2] or c[0] == c[2]:
				_check(false, "Duplicate or missing cards")
				break
			for id in c:
				if Skills.spell(id) != &"" and not p.can_learn(id):
					_check(false, "Locked card in pool")
			if not p.accept_choice(p.offer_id, c[(step + value) % 3]):
				_check(false, "Unexpected invalid card")
		_check_complete(p)
		p.free()


func _check_complete(p: Progress) -> void:
	if Skills.evolutions(p.upgrade_stacks) != 1:
		_check(false, "One evolution remains after exhausting the pool")


func _run(spell: StringName) -> Run:
	var run := load("res://game/run/full_run.tscn").instantiate() as Run
	var pick := Setup.player_pick(Setup.Heroes.NIGHTWATCH, Config.WIND)
	if spell == Config.VOLT:
		pick = Setup.player_pick(Setup.Heroes.THUNDERCALLER, &"")
	run.setup = Setup.new(Setup.WASTELAND, 11011, {1: pick}, Config.HARD)
	root.add_child(run)
	run.set_physics_process(false)
	run._director.enabled = false
	run.combat.auto_cast = false
	for id in Skills.TREES[spell]:
		run.progression.grant_upgrade(id)
	return run


func _foe(run: Run, x: float, hp := 500) -> Chaser:
	var foe := run._director.add_chaser(Vector3(x, 0, 0))
	foe.health = hp
	return foe


func _volt() -> void:
	var run := _run(Config.VOLT)
	var magic := run.combat.elemental
	var fx := magic.skills
	var first := _foe(run, 1)
	for i in 9:
		_foe(run, 1.5 + 0.3 * i)
	magic._enemies = run._director.get_children()
	magic.cast(Config.spell(Config.VOLT))
	_check(first.status.shock_ticks == 300 and magic._enemies[5].health < 500 and magic._enemies[6].health == 500, "Six marked chain targets")
	magic.cast(Config.spell(Config.VOLT))
	_check(magic._enemies[9].health < 500, "Conduit extends an existing mark chain")
	var old: int = magic._enemies[1].health
	run.combat._resolve_hit(first, 1000)
	fx.finish_tick(magic)
	_check(magic._enemies[1].health == old - 14 and fx._marked_deaths.is_empty(), "Death arcs stop")
	for i in 150:
		run.combat.advance(1.0 / 60, Vector3.ZERO, magic._enemies)
	_check(magic._enemies[1].health == old - 14 - 30, "Five pulse hits including after the cast window")
	for i in 132:
		fx.advance(magic, 151 + i, Vector3.RIGHT * sin(i * 0.2))
	_check(fx.ultimates >= 1, "Distance charges lightning")
	run.free()


func _ice() -> void:
	var run := _run(Config.ICE)
	var magic := run.combat.elemental
	var fx := magic.skills
	var foe := _foe(run, 0.6)
	var boss := _foe(run, -1.0)
	boss.config_id = Config.GATEKEEPER
	magic._enemies = run._director.get_children()
	for target in [foe, boss]:
		for i in 2:
			magic._apply_spell(Config.spell(Config.ICE), target, 10.0, false, false, {}, Vector3.ZERO)
	_check(foe.status.freeze_ticks == 60 and boss.status.freeze_ticks == 0 and boss.status.frost_slow_ticks == 60, "Needle freeze respects boss immunity")
	for i in 12:
		fx.advance(magic, i + 1, Vector3.RIGHT * i * 0.1)
	_check(not fx._trail.is_empty() and foe.health == 500 - 10 - 15 - 16 - 4, "Overlapping trails share a damage interval")
	fx.advance(magic, 361, Vector3.ZERO)
	_check(foe.status.freeze_ticks == 90 and boss.status.freeze_ticks == 0 and fx.ultimates == 1, "Ice Age and boss slow")
	run.combat._resolve_hit(foe, 1000)
	fx.finish_tick(magic)
	_check(run.combat.bolts.get_child_count() == 6, "Shatter creates six secondary shards")
	magic.cast(Config.spell(Config.ICE))
	var bolt = run.combat.bolts.get_child(-1)
	_check(bolt.rule.pierce == 4 and bolt.modifiers.splitCount == 2 and bolt.rule.speed == 25.0 and Config.spell(Config.ICE).pierce == 2, "Needle growth never mutates the catalog")
	run.free()


func _wind() -> void:
	var run := _run(Config.WIND)
	var magic := run.combat.elemental
	var fx := magic.skills
	var foe := _foe(run, 1.65, 2000)
	magic._enemies = run._director.get_children()
	fx.advance(magic, 1, Vector3.ZERO)
	fx.advance(magic, 2, Vector3.ZERO)
	_check(foe.health == 1980 and fx.shield, "Orbit hits and shield ready")
	run.health.protection_ticks = 0
	run._damage_actor(run._player, 10, &"chaser")
	_check(run.health.current_health == 100 and not fx.shield, "Shield absorbs one hit")
	fx.pull(magic, Vector3.ZERO)
	_check(foe.status.impulse.x < 0 and fx._winds[0].radius == 3.0, "Vortex pulls toward impact")
	for i in range(3, 363):
		fx.advance(magic, i, Vector3.FORWARD * (i - 2) * 0.03)
	_check(fx.shield and is_equal_approx(fx.speed_factor(), 1.2) and fx.ultimates == 1, "Stride, shield recharge and Storm Eye")
	fx.advance(magic, 363, fx._last)
	_check(is_equal_approx(fx.speed_factor(), 1.08), "Stopping clears stride")
	run.free()
