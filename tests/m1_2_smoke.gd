extends "res://tests/m1_1_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m1_2_smoke.gd.

const SpawnDirector = preload("res://game/world/spawn_director.gd")


func _verify() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(scene_path) == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame

	var start_button := current_scene.get_node(START_BUTTON) as Button
	var return_button := current_scene.get_node(RETURN_BUTTON) as Button
	var defeated_label := current_scene.get_node(^"UI/RunHUD/Margin/Row/Defeated") as Label
	current_scene.menu_loadout.secondary_spell_menu.select(0)
	_click_button(start_button)
	var run := current_scene.get_node(^"RunContainer/Run") as Run
	run.progression.grant_upgrade(run.progression.FireTree.ROOT)
	var director := run.get_node(^"Enemies") as SpawnDirector
	var combat := run.combat
	director.enabled = false

	var deaths: Array[int] = []
	combat.enemy_died.connect(func(id: int, _point: Vector3) -> void: deaths.append(id))
	await _wait_ticks(3)
	_check(combat.bolts.get_child_count() == 0, "No cast with no enemies")
	var distant := director.add_chaser(Vector3(-5.1, 0.0, 1.4))
	distant.move_speed = 0.0
	await _wait_ticks(4)
	_check(combat.bolts.get_child_count() == 0, "No cast when every enemy is out of range")

	var first := director.add_chaser(Vector3(2.0, 0.0, 0.0))
	var other := director.add_chaser(Vector3(-2.0, 0.0, 0.0))
	var damage := int(combat.Config.spell(combat.Config.FIRE).baseDamage)
	first.health = damage * 2
	first.move_speed = 0.0
	other.move_speed = 0.0
	var nearest_id := first.entity_id
	var other_id := other.entity_id
	director.move_child(other, 0)
	await _wait_ticks(24)
	_check(first.health == damage and other.health == other.max_health,
		"One projectile hits the nearest enemy, with lower ID winning an equal-distance tie")
	await _wait_ticks(35)
	_check(first.health == damage - 1 and deaths.is_empty(), "One burn tick and no second shot during the 1.2-second cooldown")
	await _wait_ticks(38)
	_check(not is_instance_valid(first) and deaths == [nearest_id] and defeated_label.text == "击败  1",
		"Second hit removes the enemy and updates the kill count once")

	combat.auto_cast = false
	other.health = damage * 2
	combat._launch_bolt(Vector3(-1.85, 0.0, 0.0), Vector3.LEFT)
	combat._launch_bolt(Vector3(-1.85, 0.0, 0.0), Vector3.LEFT)
	await _wait_ticks(40)
	_check(not is_instance_valid(other) and deaths == [nearest_id, other_id]
		and defeated_label.text == "击败  2", "Two same-tick bolts emit one death for their target")
	_check(distant.health == distant.max_health and combat.bolts.get_child_count() == 0,
		"A missed bolt expires at maximum travel distance")

	combat._launch_bolt(Vector3.ZERO, Vector3.FORWARD)
	_click_button(return_button)
	await process_frame
	await process_frame
	_click_button(start_button)
	var new_run := current_scene.get_node(^"RunContainer/Run") as Run
	_check(new_run.combat.bolts.get_child_count() == 0 and defeated_label.text == "击败  0",
		"Restart clears in-flight bolts and resets the kill count")
	print("M1.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)
