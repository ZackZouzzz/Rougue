extends SceneTree
## Controlled arena: same incoming waves, no level-ups. Wind is isolated in this
## fixture only. The route replay separately checks real secondary spell loadouts.
const Run = preload("res://game/run/run.gd")
const Setup = Run.RunSetup
const C = Run.Config
const Skills = C.Skills
const Seeds := [9413, 11011, 1729]
const Heroes = Setup.Heroes
const PAIRS := {
	"overload": "fire_ignite fire_embers fire_spread volt_shock volt_field volt_pulse",
	"twister": "fire_ignite fire_embers fire_spread wind_pressure wind_pull wind_vortex",
	"magnet": "ice_chill ice_cold ice_freeze volt_shock volt_field volt_pulse",
	"mist": "fire_ignite fire_embers fire_spread ice_chill ice_steps ice_trail",
	"storm": "volt_shock volt_field volt_pulse wind_pressure wind_orbit wind_blades",
	"crystal": "fire_ignite fire_embers fire_spread ice_chill ice_pierce ice_shuttle ice_split",
}
var failures := 0
var cases := 0


func _initialize() -> void:
	_matrix.call_deferred()


func _matrix() -> void:
	var plans := {}
	for spell in Skills.TREES:
		var nodes: Array = Skills.TREES[spell]
		for i in 3:
			var offset := 1 + 3 * i
			plans[nodes[offset + 2]] = [nodes[0]] + nodes.slice(offset, offset + 3)
		plans[nodes.back()] = nodes.slice(0, 7) + [nodes.back()]
	for pair in PAIRS:
		var skills: Array[StringName] = []
		skills.assign(Array(PAIRS[pair].split(" ")).map(func(s): return StringName(s)))
		skills.append(StringName("fusion_" + pair))
		plans[skills.back()] = skills.duplicate()
		skills.append(StringName("legend_" + pair))
		plans[skills.back()] = skills
	for i in plans.size():
		var name_id: StringName = plans.keys()[i]
		if OS.get_cmdline_user_args().size() == 2 and i % int(OS.get_cmdline_user_args()[1]) != int(OS.get_cmdline_user_args()[0]):
			continue
		for value in Seeds:
			await _fight(name_id, plans[name_id], value)
	OS.delay_msec(160)
	print("Matrix %d cases finished with %d failure(s)." % [cases, failures])
	quit(failures)


func _fight(label: StringName, plan: Array, value: int) -> void:
	var run := preload("res://game/run/full_run.tscn").instantiate() as Run
	var main := Skills.spell(plan[0])
	var hero := Heroes.NIGHTWATCH if main == C.ICE else (Heroes.THUNDERCALLER if main == C.VOLT else Heroes.LAMPLIGHTER)
	run.setup = Setup.new(Setup.WASTELAND, value, {1: Setup.player_pick(hero, &"")}, C.HARD)
	root.add_child(run)
	var p := run.progression
	p.level = 1000000
	p.set_starting_spell(main)
	for id in plan:
		var spell := Skills.spell(id)
		if spell != &"":
			p.add_starting_spell(spell)
		p.grant_upgrade(id)
		if not p.upgrade_stacks.has(id):
			push_error("Cannot grant %s on %s" % [id, label])
			failures += 1
	run._director.enabled = false
	run.health.increase_max_health(900)
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	var pool := 0
	for tick in 1080:
		if tick % 120 == 0:
			var start := rng.randf_range(-PI, PI)
			for i in 7:
				var pos := Vector3.RIGHT.rotated(Vector3.UP, start + 0.24 * i) * rng.randf_range(4.6, 6.8)
				var kind := C.HEAVY if i % 3 == 0 else C.CHASER
				if i == 0 and tick % 360 == 0:
					kind = C.ELITE
				var foe := run._director.add_enemy(kind, pos)
				foe.drops_relic = false
				pool += foe.health
		var angle := tick * 0.014
		var offset := Vector3(cos(angle) * 4.4, 0, sin(angle) * 3.8) - run._player.position
		run.touch_movement = Vector2(offset.x, offset.z).limit_length()
		await physics_frame
	var dealt := pool
	for foe in run._director.get_children():
		dealt -= foe.health
	var fx := run.combat.elemental.skills
	var row := {"skill": String(label), "seed": value, "hp": pool, "dealt": dealt, "kills": run.defeated_count,
		"hits_taken": run.health.hits_taken, "activations": fx.fusion.activations, "fusion_hits": fx.fusion.hits}
	print("MATRIX ", JSON.stringify(row))
	if run.elapsed_ticks < 1078 or run.outcome != Run.Outcome.ACTIVE or dealt <= 0 or p.offer_id != 0:
		failures += 1
	cases += 1
	run.queue_free()
	await process_frame
