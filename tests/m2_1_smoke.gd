extends "res://tests/m1_3_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m2_1_smoke.gd.

const CARDS := ^"UI/UpgradeOverlay/Center/Panel/Cards"
const UPGRADE_OVERLAY := ^"UI/UpgradeOverlay"


func _verify() -> void:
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

	await _verify_pickup(run, director)
	await _verify_levels(run)
	_verify_pickup_across_cells(run)
	_click_button(current_scene.get_node(RETURN_BUTTON) as Button)
	await process_frame
	await process_frame
	_click_button(current_scene.get_node(START_BUTTON) as Button)
	var new_run := current_scene.get_node(RUN_PATH) as Run
	_check(new_run.progression.level == 1 and new_run.progression.experience == 0
		and new_run.progression.offer_id == 0 and new_run.progression.get_child_count() == 0,
		"Restart resets levels, XP and uncollected drops")
	print("M2.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_pickup(run: Run, director: SpawnDirector) -> void:
	var progress := run.progression
	var chaser := director.add_chaser(Vector3(1.0, 0.0, 0.0))
	chaser.move_speed = 0.0
	var bolt_damage := float(run.combat.Config.spell(run.combat.Config.FIRE).baseDamage)
	for index in ceili(chaser.max_health / bolt_damage):
		run.combat._launch_bolt(Vector3.ZERO, Vector3.RIGHT)
	await _wait_ticks(10)
	_check(run.defeated_count == 1 and progress.get_child_count() == 1 and progress.experience == 0,
		"Projectile kill drops one crystal at range and grants no XP remotely")
	await _hold_keys([KEY_D], 18)
	_check(progress.experience == 1 and progress.get_child_count() == 0,
		"Walking within range consumes the drop and grants XP exactly once")
	await _wait_ticks(6)
	_check(progress.experience == 1, "Remaining at the pickup position adds no further XP")


func _verify_pickup_across_cells(run: Run) -> void:
	var progress := run.progression
	var previous := progress.experience
	for index in 72:
		progress.drop_experience(Vector3(2.0 + index * 0.01, 0.0, 3.0), 1)
	progress.drop_experience(Vector3(-0.08, 0.0, 0.08), 2)
	progress.drop_experience(Vector3(0.08, 0.0, -0.08), 3)
	progress.drop_experience(Vector3(-0.7, 0.0, -0.7), 4)
	progress.collect_near(Vector3.ZERO)
	progress.collect_near(Vector3.ZERO)
	_check(progress.experience == previous + 5 and progress.get_child_count() == 73,
		"Nearby drops across cell boundaries are collected once and distant XP stays")
	var instances := progress._experience_field.multimesh
	if instances != null:
		var tail_position := instances.get_instance_transform(72).origin
		_check(instances.visible_instance_count == 73 and tail_position.is_equal_approx(Vector3(-0.7, 0.17, -0.7)),
			"Batch growth and swap removal preserve the positions of surviving crystals")


func _verify_levels(run: Run) -> void:
	var progress := run.progression
	var player := run.get_node(^"Player") as Node3D
	var cards := current_scene.get_node(CARDS)
	var upgrade_overlay := current_scene.get_node(UPGRADE_OVERLAY) as Control
	var title := cards.get_node(^"Title") as Label
	var first_card := cards.get_node(^"Option1") as Button
	var second_card := cards.get_node(^"Option2") as Button
	progress.drop_experience(player.position, 8)
	await _wait_ticks(4)
	await process_frame
	var initial_offer := progress.offer_id
	_check(paused and upgrade_overlay.visible and title.text == "升至 2 级"
		and initial_offer > 0 and progress.level == 1 and progress.experience == 9,
		"Large pickup pauses and opens only the first pending level")
	_check(not run.choose_upgrade(initial_offer + 1, &"vitality")
		and not run.choose_upgrade(initial_offer, &"unknown"),
		"Reject stale IDs and invalid choices")

	await _hold_keys([KEY_ESCAPE], 1)
	_check(paused and not upgrade_overlay.visible, "Escape opens pause during an offer")
	await _hold_keys([KEY_ESCAPE], 1)
	await process_frame
	_check(paused and upgrade_overlay.visible and progress.offer_id == initial_offer,
		"Resume restores the same offer without running combat")

	var frozen_ticks := run.elapsed_ticks
	_click_button(first_card)
	_click_button(first_card)
	_check(progress.level == 2 and progress.experience == 6,
		"One choice applies once despite a second same-frame click")
	await process_frame
	await process_frame
	_check(paused and title.text == "升至 3 级" and progress.offer_id > initial_offer
		and run.elapsed_ticks == frozen_ticks,
		"Next eligible level gets a fresh offer without advancing the world")

	_click_button(second_card)
	await _wait_ticks(4)
	_check(not paused and not upgrade_overlay.visible and progress.level == 3
		and progress.experience == 1 and progress.experience_needed() == 7
		and run.elapsed_ticks > frozen_ticks,
		"Second choice applies and resumes with one overflow XP")
