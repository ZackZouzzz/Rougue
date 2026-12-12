extends "res://tests/m3_2_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m4_1_smoke.gd.

const FULL_BUTTON := ^"UI/MainMenu/Center/Actions/FullLevel"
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
	var caster := director._add_enemy(director.RANGED_SCENE, Vector3(-3.25, 0.0, 0.0)) as RangedEnemy
	await _wait_ticks(74)
	_check(run.combat.hostile_bolts.get_child_count() == 1 and run.health.current_health == 100,
		"Ranged enemy fires an in-flight projectile from a distance")
	await _wait_ticks(51)
	_check(run.health.current_health == 88, "Enemy projectile damages the player on contact")
	caster.queue_free()
	await process_frame


func _verify_needle(run: Run, director: SpawnDirector) -> void:
	var seed_with_needle := -1
	for seed_value in range(32):
		var candidate := Progression.new()
		candidate.include_frost_needle = true
		candidate.set_run_seed(seed_value)
		candidate.experience = 3
		candidate.open_next_offer()
		var has_needle := Progression.NEEDLE in candidate.offer_options
		candidate.free()
		if has_needle:
			seed_with_needle = seed_value
			break

	run.progression.set_run_seed(seed_with_needle)
	run.progression.drop_experience(Vector3.ZERO, 3)
	await _wait_ticks(2)
	await process_frame
	var slot := run.progression.offer_options.find(Progression.NEEDLE)
	if not _check(seed_with_needle >= 0 and slot >= 0 and paused, "Full-mode card pool offers Frost Needle"):
		return
	var card := current_scene.get_node(CARDS).get_node("Option%d" % (slot + 1)) as Button
	_check(card.text.contains("习得霜针"), "Frost Needle has a labeled learn card")
	_click_button(card)
	_check(run.progression.spell_level(Progression.NEEDLE) == 1 and not paused,
		"Choosing Frost Needle equips it in the second slot")
	var victim := director.add_chaser(Vector3(2.0, 0.0, 0.0))
	victim.move_speed = 0.0
	run.combat._cooldown = 20.0
	run.combat.auto_cast = true
	await _wait_ticks(30)
	_check(victim.health == 15 and victim.status.chill_ticks > 0 and victim.status.burn_ticks == 0,
		"Frost Needle automatically flies to a ranged target and chills it")
	run.combat.auto_cast = false
	victim.queue_free()
	await process_frame


func _verify_boss(run: Run, player: Node3D, director: SpawnDirector) -> void:
	var order := [2, 0, 1]
	var survivor: Node3D
	for step in order.size():
		var altar := run.objective.stations[order[step]]
		player.position = altar.position
		await _hold_keys([KEY_SPACE], 1)
		await _wait_ticks(4)
		var chargers := 0
		var ranged := 0
		for enemy in director.get_children():
			chargers += int(enemy is Charger)
			ranged += int(enemy is RangedEnemy)
		_check(chargers == (0 if step == 0 else 2) and ranged == (0 if step < 2 else 2)
			and director.get_child_count() == [8, 10, 12][step],
			"Guard composition follows activation order at station %d" % (order[step] + 1))
		for enemy in director.get_children():
			enemy.queue_free()
		if step == 2:
			await process_frame
			survivor = director.add_chaser(Vector3(10.0, 0.0, 5.0))
			survivor.move_speed = 0.0
			director.enabled = true
			director._next_spawn = INF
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
	player.position = Vector3.ZERO
	boss.position = Vector3(-2.5, 0.0, 0.0)
	await _wait_ticks(3)
	_check(boss.phase == Charger.Phase.WARNING and current_scene.get_node(^"UI/RunHUD/Boss").visible,
		"Gatekeeper uses the lane warning and shows its health bar")
	await _hold_keys([KEY_S], 36)
	for tick in range(140):
		if boss._circle.visible:
			break
		await physics_frame
	var circle := boss._circle
	var marked := circle.global_position
	_check(circle.visible, "Gatekeeper alternates to a delayed ground circle")
	var health_before := run.health.current_health
	await _hold_keys([KEY_S], 40)
	_check(circle.visible and circle.global_position.is_equal_approx(marked),
		"Moving after the circle appears leaves its target fixed")
	await _wait_ticks(25)
	_check(not circle.visible and run.health.current_health == health_before,
		"Leaving the circle before impact dodges the attack")
	await _hold_keys([KEY_SPACE], 1)
	await _hold_keys([KEY_SPACE], 1)
	_check(run.boss.entity_id == boss_id and director.get_child_count() == 2,
		"Continued ticks and lamp interaction do not spawn another boss")
	boss.health = 10
	run.combat._launch_bolt(boss.position, Vector3.RIGHT)
	await _wait_ticks(5)
	_check(run.outcome == Run.Outcome.WON and paused and not is_instance_valid(boss)
		and current_scene.get_node(TITLE).text == "守门兽已击败",
		"Actual damage killing the Gatekeeper triggers the full-mode victory")
