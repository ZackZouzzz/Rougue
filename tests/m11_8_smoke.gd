extends SceneTree
## Also runs against exported packs. Never loads or writes a real profile.
const Run = preload("res://game/run/run.gd")
const Setup = Run.RunSetup
const Config = Run.Config
const Lang = preload("res://game/ui/language.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("FAIL | " + label)
		failures += 1


func _verify() -> void:
	var run := preload("res://game/run/full_run.tscn").instantiate() as Run
	var pick := Setup.player_pick(Setup.Heroes.THUNDERCALLER, Config.WIND)
	run.setup = Setup.new(Setup.WASTELAND, 11018, {1: pick}, Config.NORMAL)
	root.add_child(run)
	run.set_physics_process(false)
	var p := run.progression
	var magic := run.combat.elemental
	var enemy := run._director.add_chaser(Vector3.RIGHT * 2.5)
	enemy.health = 500
	magic._enemies = run._director.get_children()
	magic.cast(Config.spell(Config.WIND))
	_check(run.combat.bolts.get_child_count() == 2 and Config.spell(Config.WIND).projectileCount == 1, "Twin arcs do not mutate the catalog")
	p.grant_upgrade(&"wind_pressure")
	magic.cast(Config.spell(Config.WIND))
	_check(run.combat.bolts.get_child_count() == 5, "Pressure adds exactly one")
	for id in [&"volt_shock", &"volt_mark", &"volt_discharge"]:
		p.grant_upgrade(id)
	for i in 2:
		magic._apply_spell(Config.spell(Config.VOLT), enemy, 20.0, false, false, {}, Vector3.ZERO)
	_check(enemy.health == 500 - 20 - 36, "First hit unchanged, marked target bonus")
	p.grant_upgrade(&"volt_field")
	p.grant_upgrade(&"volt_pulse")
	p.grant_upgrade(&"volt_guard")
	magic.skills.advance(magic, 1, Vector3.ZERO)
	magic.skills.advance(magic, 180, Vector3.ZERO)
	_check(enemy.health == 444, "Repulse not early")
	magic.skills.advance(magic, 181, Vector3.ZERO)
	_check(enemy.health == 430 and enemy.status.impulse.length() > 0.0, "Repulse reaches 2.5m")
	for id in [&"wind_pressure", &"ice_shatter", &"volt_pulse", &"volt_discharge", &"volt_guard"]:
		_check(Lang.EN.has(Config.upgrade(id).description), "English card " + String(id))
	_dense(p)
	run.queue_free()
	await process_frame
	await process_frame
	OS.delay_msec(170)
	print("M11.8 smoke finished with %d failure(s)." % failures)
	quit(failures)


func _dense(p: Node) -> void:
	var field = p._experience_field
	var count: int = 2 * field.PAGE_SIZE
	for i in count:
		p.drop_experience(Vector3.LEFT * 3, 1)
	# Points in one tile but on opposite sides of the pickup boundary.
	p.drop_experience(Vector3.RIGHT * 0.49, 7)
	p.drop_experience(Vector3.RIGHT * 0.27, 2)
	p.drop_experience(Vector3.RIGHT * 0.48, 3)
	p.drop_experience(Vector3.RIGHT * 0.49, 0, true)
	_check(p.drop_count() == count + 4 and p.get_child_count() == count + 2, "Exact logical drop count")
	_check(p.collect_near(Vector3.ZERO) == 5 and p.drop_count() == count + 2, "Partial pickup keeps distant anchor")
	_check(p.collect_near(Vector3.ZERO, 0, true, 0.02) == 7 and p.free_upgrades == 0, "XP bonus cannot reach relic")
	_check(field.stacks.is_empty() and field.stacked_count == 0, "Empty stack removed")
	p.drop_experience(Vector3(-0.26, 0, -0.02), 11)
	p.drop_experience(Vector3(-0.49, 0, -0.02), 13)
	_check(p.collect_near(Vector3.ZERO) == 11 and field.stacked_count == 1, "Negative cell advances anchor")
	_check(p.collect_near(Vector3.ZERO, 8.0) == count + 13, "Full pickup after partial collection")
	_check(p.experience == count + 36 and p.free_upgrades == 1 and p.drop_count() == 0, "XP and relic conservation")
	_check(field._cells.is_empty() and field.stacks.is_empty(), "No stale cells")
