extends "res://tests/m2_1_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m2_2_smoke.gd.

const Progression = preload("res://game/progression/run_progression.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(scene_path) == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(START_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false

	await _verify_drafts(run, director)
	await _verify_fire(run, director)
	await _verify_frost(run, director)
	print("M2.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_drafts(run: Run, director: SpawnDirector) -> void:
	var replay := Progression.new()
	replay.set_run_seed(TEST_SEED)
	var progress := run.progression
	var cards := current_scene.get_node(CARDS)
	replay.experience = 49
	progress.drop_experience(Vector3.ZERO, 49)
	await _wait_ticks(4)
	await process_frame
	var tick_at_offer := run.elapsed_ticks
	for index in range(5):
		for extra_spawn_draw in range(index + 1):
			director._rng.randf()
		replay.open_next_offer()
		var offered := progress.offer_options.duplicate()
		_check(paused and progress.offer_id == index + 1 and offered == replay.offer_options
			and offered.size() == 3 and _unique(offered),
			"Offer %d has three distinct cards and replays despite extra spawn RNG draws" % (index + 1))
		var spell: StringName = offered[0]
		_check(spell in Progression.AVAILABLE_SPELLS and progress.spell_level(spell) < 3,
			"Offer %d guarantees a legal spell card" % (index + 1))
		var unoffered := Progression.GENERIC_OPTIONS.filter(func(id: StringName) -> bool:
			return id not in offered)
		_check(not run.choose_upgrade(progress.offer_id, unoffered[0]),
			"Offer %d rejects a valid upgrade absent from the current offer" % (index + 1))
		replay.accept_choice(replay.offer_id, spell)
		_click_button(cards.get_node(^"Option1") as Button)
		await process_frame
		await process_frame

	_check(progress.spell_level(Progression.FIRE) == 3 and progress.spell_level(Progression.FROST) == 3
		and progress.offer_options.size() == 3 and _unique(progress.offer_options)
		and progress.offer_options.all(func(id: StringName) -> bool: return id in Progression.GENERIC_OPTIONS),
		"Two full, maxed spell slots still offer all three repeatable upgrades")
	var retained_ticks := run.elapsed_ticks == tick_at_offer
	_click_button(cards.get_node(^"Option1") as Button)
	await _wait_ticks(2)
	_check(retained_ticks and not paused and progress.level == 7 and progress.experience == 1,
		"Six sequential choices freeze combat until the final card and preserve one overflow XP")
	replay.free()


func _verify_fire(run: Run, director: SpawnDirector) -> void:
	var first := director.add_chaser(Vector3(1.0, 0.0, 0.0))
	var second := director.add_chaser(Vector3(2.0, 0.0, 0.0))
	var third := director.add_chaser(Vector3(3.0, 0.0, 0.0))
	for target in [first, second, third]:
		target.move_speed = 0.0
	run.combat._launch_bolt(Vector3.ZERO, Vector3.RIGHT, 3)
	await _wait_ticks(24)
	_check(first.health == 5 and second.health == 5 and third.health == 20,
		"Rank-three Fire Bolt deals 15 damage each to exactly two targets")
	run.combat._launch_bolt(Vector3.ZERO, Vector3.RIGHT, 2)
	await _wait_ticks(16)
	_check(not is_instance_valid(first) and second.health == 5,
		"Rank-two Fire Bolt deals lethal damage to the first target and stops")
	second.queue_free()
	third.queue_free()
	await process_frame


func _verify_frost(run: Run, director: SpawnDirector) -> void:
	var inside := director.add_chaser(Vector3(0.75, 0.0, 0.0))
	var expanded := director.add_chaser(Vector3(-1.09, 0.0, 0.0))
	var outside := director.add_chaser(Vector3(0.0, 0.0, 1.26))
	for target in [inside, expanded, outside]:
		target.move_speed = 0.0
	run.combat._cooldown = 20.0
	run.combat.auto_cast = true
	await physics_frame
	await _wait_ticks(1)
	_check(inside.health == 16 and expanded.health == 16 and outside.health == 20,
		"Rank-three Frost Nova pulses and hits only within the expanded radius")
	await _wait_ticks(143)
	_check(inside.health == 16, "Frost cooldown prevents another pulse before 2.4 seconds")
	await _wait_ticks(1)
	_check(inside.health == 12 and expanded.health == 12 and outside.health == 20,
		"Rank-three Frost Nova pulses again after 2.4 seconds")


func _unique(options: Array[StringName]) -> bool:
	return options[0] != options[1] and options[0] != options[2] and options[1] != options[2]
