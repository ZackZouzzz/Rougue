extends "res://tests/m2_2_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m3_1_smoke.gd.

const Charger = preload("res://game/world/charger.gd")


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
	run.get_node(^"Enemies").enabled = false
	run.combat.auto_cast = false
	await _verify_lamp(run)

	_click_button(current_scene.get_node(RESTART) as Button)
	await process_frame
	await process_frame
	run = current_scene.get_node(RUN_PATH) as Run
	_check(not paused and run.remaining_seconds() == 180 and run.health.current_health == 100
		and run.objective.carrying and run.objective.charged_ticks == 0 and not run.objective.lit
		and run.enemy_count() == 0, "Restart clears the objective, restores the lamp and resets three minutes")
	run.get_node(^"Enemies").enabled = false
	run.combat.auto_cast = false
	await _verify_charge(run)
	run.elapsed_ticks = 180 * Engine.physics_ticks_per_second - 1
	await _wait_ticks(3)
	_check(paused and run.outcome == Run.Outcome.TIMED_OUT and run.remaining_seconds() == 0
		and current_scene.get_node(TITLE).text == "时间耗尽", "Time expiry freezes the run and reports timeout")
	print("M3.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_lamp(run: Run) -> void:
	var objective := run.objective
	var director := run.get_node(^"Enemies") as SpawnDirector
	await _hold_keys([KEY_SPACE], 1)
	await _wait_ticks(10)
	_check(not objective.carrying and objective.field.visible and objective.charged_ticks == 0
		and director.get_child_count() == 0, "A lamp placed outside the station cannot charge or summon guards")
	await _hold_keys([KEY_D], 110)
	await _hold_keys([KEY_W], 25)
	await _hold_keys([KEY_SPACE], 1)
	_check(objective.carrying and not objective.field.visible and objective.near_station,
		"Retrieve the lamp from across the arena")
	await _hold_keys([KEY_SPACE], 1)
	await _wait_ticks(8)
	var has_wrong_guard := false
	var guards := director.get_child_count()
	var batch: Array = BattleConfig.difficulty(BattleConfig.NORMAL).chargingBatchSize
	for guard: Node3D in director.get_children():
		guard.contact_damage = 0
		if guard is Charger:
			guard._charge_damage = 0
		has_wrong_guard = has_wrong_guard or guard.config_id not in [BattleConfig.CHASER, BattleConfig.CHARGER]
	_check(objective.charging and objective.charged_ticks > 0 and guards >= batch[0] and guards <= batch[1]
		and not has_wrong_guard, "The first charge draws the configured surge from the first beacon pool")

	await _hold_keys([KEY_S], 105)
	var saved_ticks := objective.charged_ticks
	await _wait_ticks(25)
	_check(not objective.charging and objective.charged_ticks == saved_ticks,
		"Leaving the field retains accumulated charge")
	await _hold_keys([KEY_W], 105)
	_check(objective.charging and objective.charged_ticks > saved_ticks
		and director.get_child_count() == guards, "Returning resumes charging without another opening surge")
	await _hold_keys([KEY_SPACE], 1)
	saved_ticks = objective.charged_ticks
	await _wait_ticks(25)
	_check(objective.carrying and objective.charged_ticks == saved_ticks, "Retrieving preserves charge")
	await _hold_keys([KEY_SPACE], 1)
	await _wait_ticks(objective.required_ticks())
	_check(paused and run.outcome == Run.Outcome.WON and objective.lit
		and objective.charged_ticks == objective.required_ticks() and director.get_child_count() == guards
		and current_scene.get_node(TITLE).text == "灯台已点亮", "Charge completes once and wins the trial")
	var ticks_at_win := run.elapsed_ticks
	await _wait_ticks(15)
	_check(run.elapsed_ticks == ticks_at_win, "Victory freezes the world and countdown")


func _verify_charge(run: Run) -> void:
	var director := run.get_node(^"Enemies") as SpawnDirector
	var player := run.get_node(^"Player") as Node3D
	var enemy := director._add_enemy(director.CHARGER_SCENE, Vector3(-2.5, 0.0, 0.0)) as Charger
	await _wait_ticks(4)
	var heading := enemy.basis.z
	var start := enemy.position
	_check(enemy.phase == Charger.Phase.WARNING and enemy.get_node(^"Warning").visible
		and run.health.current_health == 100, "Charger displays its lane before moving or dealing damage")
	await _hold_keys([KEY_ESCAPE], 1)
	var windup_remaining := enemy._phase_left
	await create_timer(1.0, true).timeout
	_check(paused and is_equal_approx(enemy._phase_left, windup_remaining), "Pause freezes the warning timer")
	await _hold_keys([KEY_ESCAPE], 1)
	await _hold_keys([KEY_S], 32)
	_check(enemy.position.is_equal_approx(start) and enemy.basis.z.is_equal_approx(heading),
		"Moving sideways during the warning does not redirect the charge")
	await _wait_ticks(62)
	_check(enemy.phase == Charger.Phase.RECOVER and enemy.position.x > 0.5
		and run.health.current_health == 100, "Sideways movement dodges a committed straight dash")
	enemy.queue_free()
	await process_frame
	player.position = Vector3.ZERO
	enemy = director._add_enemy(director.CHARGER_SCENE, Vector3(-2.5, 0.0, 0.0)) as Charger
	await _wait_ticks(98)
	_check(enemy.phase == Charger.Phase.RECOVER and run.health.current_health == 100 - _normal_damage(15),
		"Staying in the lane takes one hit followed by recovery")
