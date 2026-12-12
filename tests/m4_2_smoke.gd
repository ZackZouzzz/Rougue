extends "res://tests/m4_1_smoke.gd"

const PHASE_STARTS := [0.0, 120.0, 360.0, 600.0]
const TICK := 1.0 / 60.0


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(FULL_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	run.set_physics_process(false)
	var director := run.get_node(^"Enemies") as SpawnDirector
	var camera := run.get_node(^"Camera3D") as Camera3D
	director.set_run_seed(TEST_SEED)
	for phase in PHASE_STARTS.size():
		var wave: Dictionary = director.FULL_WAVES[phase]
		_check(wave["starts_at"] == PHASE_STARTS[phase], "Phase %d starts on its scheduled minute" % phase)
		if phase > 0:
			director._elapsed = PHASE_STARTS[phase] - 2.0 * TICK
			director._next_spawn = INF
			director.advance(TICK, camera)
			_check(director._wave_index == phase - 1, "Previous phase holds until the boundary")
			director.advance(TICK, camera)
			_check(director._wave_index == phase, "Exact boundary starts the next phase")

		var scheduled_at := director._elapsed
		director._next_spawn = scheduled_at
		director.advance(TICK, camera)
		var interval: float = wave["interval"]
		_check(is_equal_approx(director._next_spawn - scheduled_at, interval),
			"Phase %d schedules spawns %.2f seconds apart" % [phase, interval])
		for tick in ceili((wave["cap"] + 2) * interval / TICK):
			director.advance(TICK, camera)
		_check(director.get_child_count() == wave["cap"], "Phase %d respects its live enemy cap" % phase)
		_verify_mix(director, wave["weights"])
		for enemy in director.get_children():
			enemy.queue_free()
		await process_frame

	print("M4.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_mix(director: SpawnDirector, weights: Vector3i) -> void:
	var counts := Vector3i.ZERO
	for draw in range(1000):
		match director._pick_full_enemy(weights):
			director.CHASER_SCENE: counts.x += 1
			director.CHARGER_SCENE: counts.y += 1
			director.RANGED_SCENE: counts.z += 1
	for index in range(3):
		var plausible: bool = counts[index] == 0 if weights[index] == 0 else absi(counts[index] - weights[index] * 10) <= 65
		_check(plausible, "Fixed-seed sample matches weight %d%% for enemy %d" % [weights[index], index])
