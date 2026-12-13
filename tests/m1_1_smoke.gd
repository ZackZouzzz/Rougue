extends "res://tests/m0_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m1_1_smoke.gd.

const Run = preload("res://game/run/run.gd")
const TEST_SEED := 96127


func _verify() -> void:
	node_added.connect(_set_test_seed)
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(scene_path) == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame

	var start_button := current_scene.get_node(START_BUTTON) as Button
	var return_button := current_scene.get_node(RETURN_BUTTON) as Button
	var health_bar := current_scene.get_node(^"UI/RunHUD/Margin/Row/Health/Bar") as ProgressBar
	var first_positions: Array[Vector3] = []
	for round_index in range(2):
		_click_button(start_button)
		var run := current_scene.get_node(^"RunContainer/Run") as Run
		run.combat.auto_cast = false
		var director := run.get_node(^"Enemies")
		var camera := run.get_node(^"Camera3D") as Camera3D
		var positions: Array[Vector3] = []
		var on_spawn := func(enemy: Node3D) -> void:
			enemy.contact_damage = 0
			if "_charge_damage" in enemy:
				enemy._charge_damage = 0
			positions.append(enemy.position)
			_check(not root.get_visible_rect().has_point(camera.unproject_position(enemy.global_position))
				and absf(enemy.position.x) < ARENA_HALF_SIZE.x
				and absf(enemy.position.z) < ARENA_HALF_SIZE.z,
				"Enemy %d spawned off-screen and inside arena" % positions.size())
		director.child_entered_tree.connect(on_spawn)
		_check(run.health.current_health == 100 and health_bar.value == 100,
			"Round %d starts with full health in state and HUD" % (round_index + 1))

		var settings := DifficultyConfig.difficulty(DifficultyConfig.NORMAL)
		var interval := float(settings.roamingInterval) * float(settings.spawnIntervalMultiplier)
		await _wait_ticks(ceili(2.0 * interval * Engine.physics_ticks_per_second) + 2)
		if not _check(positions.size() >= int(settings.roamingBatchSize[0]) * 2,
				"Two roaming waves spawned the configured minimum of pursuers"):
			quit(1)
			return
		director.child_entered_tree.disconnect(on_spawn)
		if round_index == 0:
			first_positions.assign(positions)
			var first_enemy := director.get_child(0) as Node3D
			_check(first_enemy.position.length() < positions[0].length() - 1.0
				and is_zero_approx(first_enemy.position.y),
				"First pursuer closes distance along the ground")
			director.enabled = false
			for enemy in director.get_children():
				enemy.queue_free()
			await process_frame
			var contact = director.add_chaser(Vector3(0.3, 0, 0))
			contact.move_speed = 0.0
			contact.knockback_resist = 1.0 # Hold contact through the last-light pulse.
			await _verify_contact_damage(run, health_bar)
		else:
			_check(positions == first_positions, "Same seed reproduces the first spawn positions")

		if paused:
			_click_button(current_scene.get_node(OVERLAY_RETURN) as Button)
		else:
			_click_button(return_button)
		await process_frame
		await process_frame
		_check(current_scene.get_node_or_null(^"RunContainer/Run") == null,
			"Returning to menu unloads enemies and the current run")
	print("M1.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_contact_damage(run: Run, health_bar: ProgressBar) -> void:
	var damage := _normal_damage(int(DifficultyConfig.enemy(DifficultyConfig.CHASER).contactDamage))
	for tick in range(720):
		if run.health.current_health < 100:
			break
		await physics_frame
	if not _check(run.health.current_health == 100 - damage and health_bar.value == 100 - damage,
			"First contact deducts the configured health and updates HUD"):
		return
	var ticks := Engine.physics_ticks_per_second
	await _wait_ticks(ticks - 1)
	_check(run.health.current_health == 100 - damage, "Repeated contact does no damage during protection")
	await physics_frame
	_check(run.health.current_health == 100 - 2 * damage and health_bar.value == 100 - 2 * damage,
		"Normal contact damage resumes at exactly one second")
	await _wait_ticks(ticks * (ceili(100.0 / damage) + 2))
	_check(run.health.current_health == 0 and health_bar.value == 0,
		"Continuous contact reaches zero without going below it")


func _normal_damage(base: int) -> int:
	return roundi(base * float(DifficultyConfig.difficulty(DifficultyConfig.NORMAL).enemyDamageMultiplier))


func _wait_ticks(amount: int) -> void:
	for tick in range(amount):
		await physics_frame


func _set_test_seed(node: Node) -> void:
	if node is Run:
		node.run_seed = TEST_SEED
