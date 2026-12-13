extends "res://tests/m3_2_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m4_1_smoke.gd.

const FULL_BUTTON := ^"UI/MainMenu/Center/Actions/Wasteland/FullLevel"
const Gatekeeper = preload("res://game/world/gatekeeper.gd")
const RangedEnemy = preload("res://game/world/ranged_enemy.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(scene_path) == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(FULL_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	var player := run.get_node(^"Player") as Node3D
	director.enabled = false
	run.combat.auto_cast = false
	_check(run.full_level and run.time_limit_seconds == 720 and run.objective.stations.size() == 3
		and director.arena_half_size == Vector2(12.8, 7.8),
		"Full menu entry loads the larger three-station arena and 12-minute clock")
	await _verify_ranged(run, director)
	await _verify_needle(run, director)
	await _verify_boss(run, player, director)
	_click_button(current_scene.get_node(RESTART) as Button)
	await process_frame
	var replay := current_scene.get_node(RUN_PATH) as Run
	_check(replay.full_level and replay.objective.lit_count == 0 and not replay.boss_spawned,
		"Restart keeps full mode and resets altar and boss state")
	print("M4.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_ranged(run: Run, director: SpawnDirector) -> void:
	var caster := director._add_enemy(director.RANGED_SCENE, Vector3(-6.5, 0.0, 0.0)) as RangedEnemy
	await _wait_ticks(74)
	_check(run.combat.hostile_bolts.get_child_count() == 1 and run.health.current_health == 100,
		"Ranged enemy fires an in-flight projectile from a distance")
	await _wait_ticks(51)
	_check(run.health.current_health == 100 - _normal_damage(12), "Enemy projectile damages the player on contact")
	caster.queue_free()
	await process_frame


func _verify_needle(run: Run, director: SpawnDirector) -> void:
	run.progression.set_starting_spell(Progression.FROST)
	var victim := director.add_chaser(Vector3(2.0, 0.0, 0.0))
	victim.move_speed = 0.0
	victim.health = 64
	run.combat.auto_cast = true
	await _wait_ticks(15)
	_check(victim.health < 64 and victim.status.chill_ticks > 0 and victim.status.burn_ticks == 0,
		"Frost Needle automatically flies to a ranged target and chills it")
	run.combat.auto_cast = false
	run.progression.set_starting_spell(Progression.FIRE)
	victim.queue_free()
	await process_frame

func _verify_boss(run: Run, player: Node3D, director: SpawnDirector) -> void:
	var order := [2, 0, 1]
	var batch: Array = BattleConfig.difficulty(BattleConfig.NORMAL).chargingBatchSize
	var survivor: Node3D
	for step in order.size():
		var altar := run.objective.stations[order[step]]
		player.position = altar.position
		await _hold_keys([KEY_SPACE], 1)
		await _wait_ticks(4)
		var roster := BattleConfig.spawning().beaconPools[str(order[step] + 1)] as Dictionary
		var elites := 0
		var correct_roster := true
		for enemy in director.get_children():
			if enemy.config_id == BattleConfig.ELITE:
				elites += 1
			else:
				correct_roster = correct_roster and String(enemy.config_id) in roster
		var count := director.get_child_count()
		_check(correct_roster and elites == int(order[step] > 0) and count >= batch[0] and count <= batch[1],
			"Opening charge uses the physical beacon's roster and guaranteed elite %d" % (order[step] + 1))
		for enemy in director.get_children():
			enemy.queue_free()
		if step == 2:
			await process_frame
			survivor = director.add_chaser(Vector3(10.0, 0.0, 5.0))
			survivor.move_speed = 0.0
			altar.charged_ticks = run.objective.required_ticks() - 2
			director.enabled = true
		await _wait_ticks(run.objective.required_ticks())
		_check(altar.lit and run.objective.lit_count == step + 1 and run.outcome == Run.Outcome.ACTIVE
			and run.boss_spawned == (step == 2), "Completing altar %d continues the full run" % (step + 1))
		if step < 2:
			await _hold_keys([KEY_SPACE], 1)

	var boss := run.boss as Gatekeeper
	if not _check(is_instance_valid(boss) and is_instance_valid(survivor)
			and not director.enabled and director.get_child_count() == 2,
			"Third altar summons one Gatekeeper, preserves existing enemies and disables normal waves"):
		return
	var boss_id := boss.entity_id
	_check(boss.max_health == 850, "Solo Gatekeeper starts with 850 HP")
	boss.interrupt_attack()
	boss.phase = Charger.Phase.PURSUE
	boss._ready_in.clear()
	boss._skill_index = 0
	run.health.current_health = 100
	run.health.protection_ticks = 0
	player.position = Vector3.ZERO
	boss.position = Vector3(-2.5, 0.0, 0.0)
	await _wait_ticks(3)
	var circle := boss._circle
	var marked := circle.global_position
	_check(circle.visible and is_equal_approx(circle.global_position.x, boss.position.x)
		and is_equal_approx(boss.slam_radius, 3.8), "Slam telegraphs a radius-3.8 circle centered on the boss")
	await _hold_keys([KEY_D], 52)
	_check(circle.visible and circle.global_position.is_equal_approx(marked), "Slam retains its original marked position")
	await _wait_ticks(12)
	_check(not circle.visible and run.health.current_health == 100, "Leaving the slam circle before impact avoids damage")
	player.position = Vector3.ZERO
	boss._cast(boss._slam, player.position)
	await _wait_ticks(64)
	_check(run.health.current_health == 100 - _normal_damage(25), "Staying inside the slam deals the configured damage")

	run.health.current_health = 100
	run.health.protection_ticks = 0
	player.position = Vector3.ZERO
	boss.position = Vector3(-5.0, 0.0, 0.0)
	boss._cast(boss._charge_skill, player.position)
	var warning_size := boss._warning_mesh.size
	_check(boss._warning.visible and is_equal_approx(warning_size.x, 2.2) and is_equal_approx(warning_size.y, 10.0)
		and is_equal_approx(boss._phase_left, 0.8), "Boss charge warns with a 10-by-2.2 lane for 0.8 seconds")
	await _wait_ticks(75)
	_check(run.health.current_health == 100 - _normal_damage(25), "Boss charge hits a player in its lane once")

	player.position = boss.position + Vector3(0, 0, 1.0)
	boss.health = 425
	await _wait_ticks(2)
	_check(not boss.enraged, "Exactly half HP is still phase one")
	boss.health = 424
	var hp_before := run.health.current_health
	var bolts: Array[Vector2] = []
	director.hostile_shot_requested.connect(func(_origin: Vector3, _direction: Vector3, speed: float,
			damage: int, source: StringName) -> void:
		if source == &"gatekeeper":
			bolts.append(Vector2(speed, damage)))
	await _wait_ticks(3)
	_check(boss.enraged and run.health.current_health == hp_before and player.impulse.length() > 0.0,
		"Crossing below half HP changes phase and repels the player without damage")
	await _wait_ticks(55)
	var nova_bolt := Vector2(6.5, _normal_damage(15))
	_check(bolts.size() == 8 and bolts.all(func(data: Vector2) -> bool: return data == nova_bolt)
		and absf(float(boss._ready_in[&"skill_nova"]) - 6.4) < 0.3,
		"Phase two fires eight bolts and applies the 20-percent cooldown reduction")
	var summons := 0
	var expected_hp := roundi(float(BattleConfig.enemy(BattleConfig.CHASER).maxHp) * 1.6)
	for enemy in director.get_children():
		if enemy != survivor and enemy.config_id == BattleConfig.CHASER and enemy.max_health == expected_hp:
			summons += 1
	_check(summons == 4 and run.boss.entity_id == boss_id and not director.enabled,
		"Nova summons four HP-scaled chasers with ambient waves still disabled")
	boss.health = 10
	run.combat._launch_bolt(boss.position, Vector3.RIGHT)
	await _wait_ticks(5)
	_check(run.outcome == Run.Outcome.WON and paused and not is_instance_valid(boss)
		and current_scene.get_node(TITLE).text == "守门兽已击败",
		"Actual damage killing the Gatekeeper triggers the full-mode victory")
