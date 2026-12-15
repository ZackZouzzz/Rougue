extends SceneTree

const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Config = preload("res://game/content/combat_config.gd")
const Skills = Config.FireTree
const Progress = preload("res://game/progression/run_progression.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error("FAIL | " + message)
		failures += 1
	else:
		print("PASS | ", message)


func _verify() -> void:
	_drafts()
	_battle()
	_evolution()
	await process_frame
	OS.delay_msec(160)
	print("M11.1 smoke finished with %d failure(s)." % failures)
	quit(failures)


func _drafts() -> void:
	var p := Progress.new()
	p.fire_growth = true
	p.set_run_seed(9413)
	p.grant_upgrade(Skills.ULT)
	p.grant_upgrade(Skills.SPREAD)
	p.grant_experience(8)
	p.open_next_offer()
	var first := p.offer_id
	_check(p.upgrade_stacks.is_empty() and p.offer_options[0] == Skills.ROOT and not p.accept_choice(first, Skills.ULT),
		"Skip attempts rejected, first draft offers Ignite")
	p.accept_choice(first, Skills.ROOT)
	p.open_next_offer()
	var old := p.offer_id
	_check(p.offer_options.slice(0, 2) == [Skills.EMBERS, Skills.SPREAD], "Related choices after Ignite")
	_check(p.reroll(old) and Skills.SCORCH in p.offer_options and not p.accept_choice(old, Skills.SCORCH) and p.experience == 5,
		"Reroll reveals the third path and invalidates the old offer")
	p.accept_choice(p.offer_id, Skills.SCORCH)
	p.grant_relics(1)
	p.open_next_offer()
	_check(p.reroll(p.offer_id) and not p.reroll(p.offer_id) and p.free_offer and p.free_upgrades == 1,
		"Two refreshes per run, free offer stays free")
	p.accept_choice(p.offer_id, p.offer_options[0])
	_check(p.experience == 0 and p.level == 4 and p.free_upgrades == 0, "One charge consumed per accepted round")
	p.free()
	for seed_value in 100:
		p = Progress.new()
		p.fire_growth = true
		p.set_run_seed(seed_value)
		p.grant_relics(40)
		for step in 40:
			p.open_next_offer()
			var choices := p.offer_options
			if choices.size() != 3 or choices[0] == choices[1] or choices[1] == choices[2] or choices[0] == choices[2]:
				_check(false, "Duplicate or missing cards")
				break
			for id in choices:
				if Skills.NODES.has(id) and not p.can_learn(id):
					_check(false, "Prerequisite or singleton violated")
			if not p.accept_choice(p.offer_id, choices[(step + seed_value) % 3]):
				_check(false, "Could not select legal choice")
		if not p.upgrade_stacks.has(Skills.ULT) or not p.upgrade_stacks.has(Skills.MELT):
			_check(false, "Every path is reachable")
		p.free()


func _start() -> Run:
	var run := load("res://game/run/full_run.tscn").instantiate() as Run
	run.setup = Setup.new(Setup.WASTELAND, 11011, {}, Config.HARD)
	root.add_child(run)
	run.set_physics_process(false)
	run.combat.auto_cast = false
	run._director.enabled = false
	return run


func _target(run: Run, x: float, hp: int) -> Chaser:
	var target := run._director.add_chaser(Vector3(x, 0, -1))
	target.health = hp
	return target


func _hit(run: Run, enemy: Chaser) -> void:
	run.combat.elemental._apply_spell(Config.spell(Config.FIRE), enemy, 10, false, false, {}, Vector3.ZERO)


func _advance(run: Run, tick: int) -> void:
	run.fire_trail.advance(tick, run._director.get_children(), run.combat)


func _battle() -> void:
	var run := _start()
	var p := run.progression
	var foe := _target(run, 0.0, 20)
	_hit(run, foe)
	_check(foe.health == 10 and foe.status.burn_ticks == 0, "No free burn before Ignite")
	p.grant_upgrade(Skills.ROOT)
	_hit(run, foe)
	_advance(run, 1)
	_check(foe.status.burn_ticks == 180 and run.fire_trail.fields.is_empty(), "Ignite alone cannot leave pools")
	p.grant_upgrade(Skills.EMBERS)
	var other := _target(run, 0.5, 200)
	_hit(run, _target(run, 0.0, 10))
	_advance(run, 2)
	_check(run.fire_trail.fields.size() == 1 and other.status.burn_ticks == 0, "Pool without transfer")
	p.grant_upgrade(Skills.SPREAD)
	_hit(run, _target(run, 0.0, 10))
	_advance(run, 3)
	_check(other.status.burn_ticks == 180 and run.fire_trail.transfers == 1, "Guaranteed first transfer")
	var next := _target(run, 1.5, 200)
	run.combat._resolve_hit(other, 200)
	_advance(run, 4)
	_check(next.status.burn_ticks == 0, "Second generation gated")
	for id in [Skills.SCORCH, Skills.DEEP, Skills.MELT]:
		p.grant_upgrade(id)
	_hit(run, next)
	_hit(run, next)
	_check(next.status.burn_layers == 2 and next.status.burn_ticks == 240 and next.health == 176
		and is_equal_approx(next.status.burn_damage, 2.1), "Scorch, Deep Burn and Melt Armor")
	run.free()


func _evolution() -> void:
	var run := _start()
	var p := run.progression
	for id in [Skills.ROOT, Skills.SPREAD, Skills.CHAIN, Skills.FLASH, Skills.EMBERS, Skills.EXPAND]:
		p.grant_upgrade(id)
	_check(not p.can_learn(Skills.ULT), "One completed path is insufficient")
	p.grant_upgrade(Skills.LAVA)
	p.grant_upgrade(Skills.ULT)
	var t := run.fire_trail
	var victim := _target(run, 0.5, 18)
	var survivor := _target(run, 1.0, 100)
	_hit(run, _target(run, 0.0, 10))
	_advance(run, 1)
	_check(t.transfers == 2 and victim.health == 0 and survivor.health == 82 and t.fields.size() == 1
		and t._pending.is_empty(), "Flashover kills without recursion")
	_advance(run, 31)
	_check(survivor.health == 80 and survivor.status.speed_factor() == 0.75 and t.fields[0].radius == 1.875,
		"Expanded pools damage and slow without applying ice")
	t._leave_field(Vector3(0, 0, -1), 100, run.combat)
	t._leave_field(Vector3(2, 0, -1), 100, run.combat)
	_advance(run, 300)
	_check(t.novas == 0, "Inferno waits five seconds")
	_advance(run, 301)
	_check(t.novas == 1 and survivor.health == 42 and t.fields.size() == 2, "One blast and one scorch across overlapping pools")
	run.free()
