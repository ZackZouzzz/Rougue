extends "res://tests/m4_1_smoke.gd"

const Bomber = preload("res://game/world/bomber.gd")
const ExperienceDrop = preload("res://game/progression/experience_drop.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(FULL_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	run.set_physics_process(false)
	await _verify_tides(run, director)
	director.enabled = false
	run.set_physics_process(true)
	await _verify_bomber(run, director)
	await _verify_relic(run, director)
	print("M4.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_tides(run: Run, director: SpawnDirector) -> void:
	var camera := run.get_node(^"Camera3D") as Camera3D
	var objective := run.objective
	var settings := BattleConfig.difficulty(BattleConfig.NORMAL)
	var roaming_interval := float(settings.roamingInterval) * float(settings.spawnIntervalMultiplier)
	var charging_interval := float(settings.chargingInterval) * float(settings.spawnIntervalMultiplier)
	director.set_run_seed(TEST_SEED)
	director.advance(roaming_interval - 0.01, camera, objective)
	_check(director.get_child_count() == 0, "Roaming waits for its full configured interval")
	director.advance(0.01, camera, objective)
	var wave := director.get_children()
	_check(wave.size() in [2, 3] and wave.all(func(enemy: Chaser) -> bool:
		return enemy.config_id in [BattleConfig.CHASER, BattleConfig.CHARGER]),
		"Roaming spawns a batch of two or three melee enemies")
	var positions := wave.map(func(enemy: Chaser) -> Vector3: return enemy.position)
	_check(wave.all(func(enemy: Chaser) -> bool:
		return not root.get_visible_rect().has_point(camera.unproject_position(enemy.global_position))),
		"Roaming enemies spawn outside the camera")
	await _clear(director)
	director.set_run_seed(TEST_SEED)
	director.advance(roaming_interval, camera, objective)
	_check(director.get_children().map(func(enemy: Chaser) -> Vector3: return enemy.position) == positions,
		"Fixed seeds reproduce the same roaming wave")
	await _clear(director)
	objective.station = objective.stations[1]
	objective.charging = true
	objective.lit_count = 1
	director.advance(0.0, camera, objective)
	director.advance(charging_interval - 0.01, camera, objective)
	_check(director.get_child_count() == 0, "Charging waits for its full configured interval")
	director.advance(0.01, camera, objective)
	wave = director.get_children()
	var pool: Dictionary = settings.beaconPools["2"]
	var batch: Array = settings.chargingBatchSize
	_check(wave.size() >= batch[0] and wave.size() <= batch[1] and wave.all(func(enemy: Chaser) -> bool:
		var scaled_hp := roundi(float(BattleConfig.enemy(enemy.config_id).maxHp) * 1.2)
		return String(enemy.config_id) in pool and enemy.max_health == scaled_hp),
		"Charging matches beacon two's roster, batch size and 20-percent spawn-time scaling")
	var veteran := wave[0] as Chaser
	var veteran_hp := veteran.max_health
	objective.lit_count = 2
	director.advance(0.0, camera, objective)
	var reinforcement := director.add_chaser(Vector3(9, 0, 5))
	var expected_hp := roundi(float(BattleConfig.enemy(BattleConfig.CHASER).maxHp) * 1.4)
	_check(veteran.max_health == veteran_hp and reinforcement.max_health == expected_hp,
		"Two lit beacons give new chasers 40-percent more HP and leave existing enemies alone")
	for tick in 50:
		director.advance(charging_interval, camera, objective)
	_check(director.get_child_count() == settings.fullCap, "Recurring surges respect the full-level ambient cap")
	await _clear(director)
	objective.charging = false
	director.advance(0.0, camera, objective)
	_check(is_equal_approx(director._spawn_left, roaming_interval), "Leaving the field restores roaming cadence")
	objective.lit_count = 0
	director.lit_beacons = 0


func _verify_bomber(run: Run, director: SpawnDirector) -> void:
	var player := run.get_node(^"Player") as Node3D
	var objective := run.objective
	run.combat.auto_cast = false
	objective.carrying = false
	objective.lamp.position = Vector3(-3.5, 0, 0)
	player.position = Vector3.ZERO
	var bomber := director.add_enemy(BattleConfig.BOMBER, Vector3(-2.25, 0, 0)) as Bomber
	await _wait_ticks(4)
	_check(bomber.fuse_left > 0.0 and bomber._circle.visible and run.health.current_health == 100,
		"Moth prioritizes the placed lamp and visibly arms before damaging anyone")
	var armed_at := bomber.position
	run.request_lamp_toggle()
	player.position = Vector3(-0.7, 0, 0)
	await _wait_ticks(20)
	_check(objective.carrying and bomber.position.is_equal_approx(armed_at)
		and run.health.current_health == 100, "An armed moth keeps the marked blast location after lamp recall")
	await _wait_ticks(12)
	_check(is_instance_valid(bomber) and bomber.fuse_left > 0.0, "The old half-second window no longer detonates")
	await _wait_ticks(29)
	_check(not is_instance_valid(bomber) and run.health.current_health == 100 - _normal_damage(20)
		and run.defeated_count == 1, "Fused detonation deals damage exactly once and awards one defeat")

	var doomed := director.add_enemy(BattleConfig.BOMBER, Vector3(7, 0, 0)) as Bomber
	run.combat._resolve_hit(doomed, doomed.health)
	_check(is_instance_valid(doomed) and doomed.health == 0 and doomed._circle.visible and run.defeated_count == 2,
		"A lethal hit still starts the moth's full warning")
	await _wait_ticks(63)
	var xp := 0
	for drop: ExperienceDrop in run.progression.get_children():
		xp += drop.value
	_check(not is_instance_valid(doomed) and run.defeated_count == 2 and xp == 4,
		"Lethal-fuse and self-fuse moths award two XP each without duplicate deaths")


func _verify_relic(run: Run, director: SpawnDirector) -> void:
	var player := run.get_node(^"Player") as Node3D
	var progress := run.progression
	var elite := director.add_enemy(BattleConfig.ELITE, Vector3(3.5, 0, 0))
	var start := elite.position
	elite.status.impulse = Vector3.RIGHT * 10.0
	elite.advance_control(0.1)
	_check(elite.max_health == 280 and is_equal_approx(elite.scale.x, 1.5)
		and is_equal_approx(elite.position.x - start.x, 0.5), "Elite has the configured size, health and 50-percent knockback resistance")
	run.combat._resolve_hit(elite, elite.health)
	player.position = elite.position + Vector3(0, 0, 0.25)
	await _wait_ticks(4)
	_check(paused and progress.experience == 10 and progress.free_upgrades == 1 and progress.free_offer
		and current_scene.upgrade_title.text.contains("遗物升级"), "Elite drops a 10-XP gem and a relic upgrade pickup")
	current_scene._choose_upgrade(0)
	await process_frame
	_check(progress.level == 2 and progress.experience == 10 and progress.free_upgrades == 0
		and not progress.free_offer, "Relic grants one upgrade without consuming the banked XP")


func _clear(director: SpawnDirector) -> void:
	for enemy in director.get_children():
		enemy.queue_free()
	await process_frame
