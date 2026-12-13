extends "res://tests/m1_2_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m1_3_smoke.gd.

const RUN_PATH := ^"RunContainer/Run"
const PAUSE_BUTTON := ^"UI/RunHUD/Margin/Row/Pause"
const OVERLAY := ^"UI/RunOverlay"
const TITLE := ^"UI/RunOverlay/Center/Panel/Actions/Title"
const SUMMARY := ^"UI/RunOverlay/Center/Panel/Actions/Summary"
const RESUME := ^"UI/RunOverlay/Center/Panel/Actions/Resume"
const RESTART := ^"UI/RunOverlay/Center/Panel/Actions/Restart"


func _verify() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(scene_path) == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame
	current_scene.menu_loadout.secondary_spell_menu.select(0)
	_click_button(current_scene.get_node(START_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	await process_frame
	await _verify_pause(run)
	await _verify_defeat(current_scene.get_node(RUN_PATH) as Run)
	print("M1.3 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_pause(run: Run) -> void:
	var director := run.get_node(^"Enemies") as SpawnDirector
	var player := run.get_node(^"Player") as Node3D
	var enemy := director.add_chaser(Vector3(4.0, 0.0, 0.0))
	run.health.take_damage(10)
	await _wait_ticks(4)
	if not _check(run.combat.bolts.get_child_count() == 1, "Fire bolt is in flight before pause"):
		return
	var bolt := run.combat.bolts.get_child(0) as Node3D
	var overlay := current_scene.get_node(OVERLAY) as Control
	var title := current_scene.get_node(TITLE) as Label
	var pause_button := current_scene.get_node(PAUSE_BUTTON) as Button
	var resume_button := current_scene.get_node(RESUME) as Button
	var restart_button := current_scene.get_node(RESTART) as Button
	var debug_info := current_scene.get_node(^"UI/RunHUD/DebugInfo") as Label

	await _hold_keys([KEY_F3], 1)
	await process_frame
	_check(debug_info.is_visible_in_tree() and debug_info.text.contains("存活敌人 1"),
		"F3 shows seed and live entity counts")
	await _hold_keys([KEY_ESCAPE], 1)
	_check(paused and overlay.visible and title.text == "已暂停", "Escape opens the pause menu")
	var snapshot := _snapshot(run, player, enemy, bolt)
	_send_key(KEY_D, true)
	Input.flush_buffered_events()
	await create_timer(5.0, true).timeout
	_send_key(KEY_D, false)
	Input.flush_buffered_events()
	var still_active := is_instance_valid(enemy) and is_instance_valid(bolt)
	_check(still_active and _snapshot(run, player, enemy, bolt) == snapshot
		and director.get_child_count() == 1,
		"Five-second pause freezes actors, projectile, cooldown, protection, clock and spawns")

	_click_button(resume_button)
	await _wait_ticks(4)
	_check(not paused and not overlay.visible and run.elapsed_ticks > snapshot[3]
		and still_active and is_instance_valid(bolt) and bolt.position != snapshot[2],
		"Continue resumes the existing fight and projectile")
	_click_button(pause_button)
	await _hold_keys([KEY_ESCAPE], 1)
	_check(not paused and not overlay.visible, "Escape resumes from the pause button menu")
	_click_button(pause_button)
	await process_frame
	await process_frame
	var old_run: WeakRef = weakref(run)
	_click_button(restart_button)
	await _verify_restarted(old_run, "Restart from pause")


func _verify_defeat(run: Run) -> void:
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false
	var damage := _normal_damage(int(DifficultyConfig.enemy(DifficultyConfig.CHASER).contactDamage))
	var ticks_between_hits := ceili(run.health.protection_seconds * Engine.physics_ticks_per_second)
	var lethal_ticks := (ceili(100.0 / damage) - 1) * ticks_between_hits + 1
	lethal_ticks += 2 * Engine.physics_ticks_per_second # one last light before the finishing hit
	var seconds := floori((run.elapsed_ticks + lethal_ticks) / float(Engine.physics_ticks_per_second))
	var contact = director.add_chaser(Vector3(0.3, 0.0, 0.0))
	contact.move_speed = 0.0
	contact.knockback_resist = 1.0 # Hold contact through the last-light pulse.
	await _wait_ticks(lethal_ticks + 5)
	var title := current_scene.get_node(TITLE) as Label
	var summary := current_scene.get_node(SUMMARY) as Label
	var resume_button := current_scene.get_node(RESUME) as Button
	var restart_button := current_scene.get_node(RESTART) as Button
	_check(paused and title.text == "战败" and summary.is_visible_in_tree()
		and summary.text == "生存  00:%02d\n击败  0" % seconds
		and not resume_button.is_visible_in_tree() and run.health.current_health == 0,
		"Lethal contact opens a frozen defeat summary with survival time and kills")
	var old_run: WeakRef = weakref(run)
	_click_button(restart_button)
	await _verify_restarted(old_run, "Restart from defeat")


func _snapshot(run: Run, player: Node3D, enemy: Node3D, bolt: Node3D) -> Array:
	return [player.position, enemy.position, bolt.position, run.elapsed_ticks,
		run.combat.elemental.cooldowns.get(run.combat.Config.FIRE, 0.0),
		run.health.protection_ticks, run.health.current_health]


func _verify_restarted(old_run: WeakRef, label: String) -> void:
	await process_frame
	await process_frame
	var current := current_scene.get_node(RUN_PATH) as Run
	var player := current.get_node(^"Player") as Node3D
	_check(old_run.get_ref() == null and not paused and current.health.current_health == 100
		and current.health.protection_ticks == 0 and player.position.is_zero_approx()
		and current.defeated_count == 0 and current.enemy_count() == 0
		and current.combat.bolts.get_child_count() == 0, label + " starts a clean run in one click")
