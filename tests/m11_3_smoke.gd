extends SceneTree

const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")
const Skills = Config.Skills
const F = Skills.Fusion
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


func _spells(key: StringName) -> Array:
	var needs: Array = F.RECIPES[key].needs
	return [Skills.spell(needs[0]), Skills.spell(needs[1])]


func _drafts() -> void:
	for key in F.RECIPES:
		var r: Dictionary = F.RECIPES[key]
		var spells := _spells(key)
		var p := Progress.new()
		p.set_run_seed(11013)
		p.trees_enabled = true
		p.set_starting_spell(spells[0])
		p.grant_upgrade(key)
		_check(not p.upgrade_stacks.has(key) and Skills.recipes(p.equipped_spells()).is_empty(), "Wrong loadout blocked " + String(key))
		p.add_starting_spell(spells[1])
		p.grant_relics(20)
		p.open_next_offer()
		var old := p.offer_id
		var spare := p.offer_options[2]
		_check(p.track(old, key) and p.offer_options[2] == spare and p.rerolls == 2 and not p.accept_choice(old, p.offer_options[0]), "Guide retains generic card, invalidates stale offer")
		for step in 12:
			if p.can_learn(key):
				break
			if key in p.offer_options or r.legend in p.offer_options:
				_check(false, "Premature fusion")
				break
			var pick: StringName = &""
			for need in r.needs:
				if p.upgrade_stacks.has(need):
					continue
				var id: StringName = need
				while not p.can_learn(id):
					id = Skills.row(id)[2]
				pick = id
				break
			if pick not in p.offer_options or not p.accept_choice(p.offer_id, pick):
				_check(false, "Missing prerequisite " + String(pick))
				break
			p.open_next_offer()
		_check(key in p.offer_options and p.accept_choice(p.offer_id, key) and not p.can_learn(key), "Learn once " + String(key))
		_check(not p.can_learn(r.legend), "Legend needs deeper skills")
		for spell in spells:
			for id in Skills.TREES[spell].slice(0, 4):
				p.grant_upgrade(id)
		p.open_next_offer()
		_check(r.legend in p.offer_options and p.accept_choice(p.offer_id, r.legend), "Legend offered " + String(key))
		_check(Skills.evolutions(p.upgrade_stacks) == 1 and Lang.EN.has(r.name) and Lang.EN.has(r.effect), "Bilingual and shared limit")
		var save := p.upgrade_stacks.duplicate()
		p.upgrade_stacks.clear()
		p.restore_upgrades(JSON.parse_string(JSON.stringify(save)))
		_check(save == p.upgrade_stacks, "JSON restores fusion and legend")
		p.free()


func _start(key: StringName, plus: bool) -> Run:
	var run := load("res://game/run/full_run.tscn").instantiate() as Run
	var spells := _spells(key)
	var hero := Setup.Heroes.LAMPLIGHTER
	var secondary: StringName = spells[1] if spells[0] == Config.FIRE else spells[0]
	if Config.FIRE not in spells:
		hero = Setup.Heroes.THUNDERCALLER
		secondary = spells[1] if spells[0] == Config.VOLT else spells[0]
	var pick := Setup.player_pick(hero, secondary)
	run.setup = Setup.new(Setup.WASTELAND, 1729, {1: pick}, Config.NORMAL)
	root.add_child(run)
	run.set_physics_process(false)
	run.combat.auto_cast = false
	run._director.enabled = false
	var p := run.progression
	for need in F.RECIPES[key].needs:
		var path := []
		var id: StringName = need
		while id != &"":
			path.push_front(id)
			id = Skills.row(id)[2]
		for skill in path:
			p.grant_upgrade(skill)
	p.grant_upgrade(key)
	if plus:
		for spell in spells:
			for id in Skills.TREES[spell].slice(0, 4):
				p.grant_upgrade(id)
		p.grant_upgrade(F.RECIPES[key].legend)
	_check(p.upgrade_stacks.has(key) and p.upgrade_stacks.has(F.RECIPES[key].legend) == plus, "Build equipped")
	return run


func _target(run: Run, x: float, hp: int) -> Chaser:
	var e := run._director.add_chaser(Vector3(x, 0, 0))
	e.health = hp
	e.move_speed = 0
	run.combat.elemental._enemies = run._director.get_children()
	return e


func _case(run: Run, key: StringName, plus: bool) -> void:
	var m := run.combat.elemental
	var fx := m.skills
	var f := fx.fusion
	m._combat_ticks = 30
	var a := _target(run, 0.5, 150)
	var b := _target(run, 1.0, 150)
	var c := _target(run, 1.4, 150)
	match key:
		F.OVERLOAD:
			var victim := _target(run, 1.25, 10)
			for enemy in [a, b, victim]:
				enemy.status.ignite(180, 30, 1.5)
				enemy.status.shock_ticks = 90
			run.combat._resolve_hit(a, 200)
			run.combat._resolve_hit(b, 200)
			f.advance(m, 30, [], [], [])
			_check(c.health == (110 if plus else 126) and victim.health == 0 and f._overloads.is_empty()
				and run.defeated_count == 3 and run.progression.get_child_count() == 3, "Overlapping blasts pay loot once, no recursion")
		F.MAGNET:
			a.status.freeze_ticks = 30
			f.advance(m, 30, [], [], [])
			_check(b.health == (135 if plus else 141) and c.health == b.health and a.health == 150, "Frozen node arcs only to neighbors")
			a.status.freeze_ticks = 0
			f.advance(m, 60, [], [], [])
			_check(f.hits == 2, "Thaw stops arcs")
		F.MIST, F.TWISTER:
			var field := {"point": Vector3.ZERO, "radius": 1.25}
			var winds := [{"point": Vector3.ZERO, "radius": 1.8, "kind": &"spark"}]
			var tracks := [{"a": Vector3.LEFT, "b": Vector3.RIGHT, "r": 0.5}]
			f.advance(m, 30, [], winds, tracks)
			_check(f.hits == 0, "No dry field damage")
			f.advance(m, 30, [field, field], winds, tracks)
			var damage := (10 if plus else 6) if key == F.MIST else (14 if plus else 8)
			_check(f.hits == 3 and a.health == 150 - damage, "Single tick across overlapping fields")
			if key == F.MIST:
				_check(is_equal_approx(a.status.speed_factor(), 0.4 if plus else 0.6), "Mist slow")
			else:
				_check(winds[0].lit, "Vortex ignites")
		F.CRYSTAL:
			var bolt := m.spawn_bolt(Config.spell(Config.ICE), {"shard": true}, 8, Vector3.ZERO, Vector3.RIGHT, false, false)
			m._on_bolt_hit(bolt, a, a.position)
			_check(a.status.burn_ticks == 180 and a.status.burn_damage == (3.0 if plus else 1.5)
				and b.health == (138 if plus else 150), "Shards burn without an elemental reaction")
			var parent := m.spawn_bolt(Config.spell(Config.ICE), {"splitDamageRatio": 0.5, "splitAngleDeg": 36.0}, 16, Vector3.ZERO, Vector3.RIGHT, false)
			m._split(parent, a, a.position, 2)
			var child = run.combat.bolts.get_child(-1)
			_check(child.modifiers.ice_fragment and not child.may_split and not parent.modifiers.has("ice_fragment"), "Ice splits tagged without modifying parent")
		F.STORM:
			f.orbit(m, a.position, a.entity_id)
			f.orbit(m, a.position, a.entity_id)
			_check(b.health == (132 if plus else 138) and c.health == (132 if plus else 150), "Orbit cooldown and arc count")
	_check(run.combat.reaction_count == 0 and f.activations > 0, "Fusion never generates elemental reactions")


func _verify() -> void:
	_drafts()
	for key in F.RECIPES:
		for plus in [false, true]:
			var run := _start(key, plus)
			_case(run, key, plus)
			var before := run.combat.elemental.skills.fusion.activations
			paused = true
			run.set_physics_process(true)
			await process_frame
			await process_frame
			run.set_physics_process(false)
			paused = false
			_check(before == run.combat.elemental.skills.fusion.activations and run.elapsed_ticks == 0, "Pause freezes fusion clock")
			run.free()
			await process_frame
	OS.delay_msec(180)
	print("M11.3 smoke finished with %d failure(s)." % failures)
	quit(failures)
