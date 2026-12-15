extends "res://tests/m6_3_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m7_bridge_smoke.gd.

const Chaser = preload("res://game/world/chaser.gd")
const Charger = preload("res://game/world/charger.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var run := await _open_ferry(Heroes.LAMPLIGHTER)
	run.progression.grant_upgrade(Config.FireTree.ROOT)
	var ferry := run.ferry
	var shield := ferry.bridge_shield
	var sentry := run._director.enemy_at(1)
	_check(shield.active and shield.visible and sentry.spell_cover == shield,
		"Exactly the bridge sentry has visible cover")
	_check(ferry._tower_shooters.all(func(shooter) -> bool: return shooter.spell_cover == null),
		"The independent ford route has no shield")
	for shooter in ferry._tower_shooters:
		shooter.queue_free()
	if not await _light(run, run.objective.stations[Ferry.BRIDGE]):
		quit(1)
		return
	run.request_lamp_toggle()
	await _wait_ticks(2)
	var front := Vector3(-1.65, 0.0, Ferry.BRIDGE_Z)
	var flank := sentry.position + Vector3.BACK * 1.3
	var initial_health := sentry.health
	run._player.position = front
	await _wait_ticks(2)
	_check(current_scene.ability_hint.text.contains("挡板") and shield.intercepts(front, sentry.position),
		"Approaching the lowered bridge introduces the shield and flank options")
	_fire_at(run, front, sentry)
	run.combat.elemental.spawn_bolt(Config.spell(Config.ICE), {}, 16.0, front + Vector3.UP * 0.21,
		Vector3.RIGHT, false)
	await _wait_ticks(24)
	_check(sentry.health == initial_health and sentry.status.aura == &"" and run.combat.bolts.get_child_count() == 0,
		"Intact cover physically stops frontal Fire and piercing Ice without applying status")
	_check(not run.combat.elemental.cast(Config.spell(Config.VOLT)), "Frontal lightning cannot target the covered sentry")
	run._player.position = flank
	await _wait_ticks(2)
	_fire_at(run, flank, sentry)
	await _wait_ticks(12)
	_check(shield.active and sentry.health == initial_health - 18 and not ferry._bridge_encounter_released,
		"A side shot damages the sentry while leaving cover intact and the bridge ambush unused")
	sentry.status.aura = &""
	var breaks: Array[Vector3] = []
	shield.broken.connect(func(point: Vector3) -> void: breaks.append(point))
	run._player.position = Vector3(-1.1, 0.0, Ferry.BRIDGE_Z)
	await _wait_ticks(3)
	var chargers := run._director.get_children().filter(func(enemy: Node) -> bool: return enemy is Charger)
	var charger := chargers[0] as Charger if chargers.size() == 1 else null
	if not _check(charger != null and charger.phase == Charger.Phase.WARNING and shield.active,
		"Entering the lowered bridge releases a single live charger with a warning"):
		quit(1)
		return
	_check(is_equal_approx(charger.visible_warning_length(), Ferry.BRIDGE_CHARGER.x - Ferry.BRIDGE_SHIELD.x - 0.08),
		"The red line reaches the front surface of the cover")
	run.touch_movement = Vector2(0.0, -1.0)
	await _wait_ticks(32)
	run.touch_movement = Vector2.ZERO
	await _wait_ticks(36)
	_check(not shield.active and not shield.visible and shield.collision_layer == 0 and breaks.size() == 1,
		"A genuine charge collision breaks and disables cover once after the player sidesteps")
	_check(charger.phase == Charger.Phase.RECOVER and charger.position.x > shield.position.x
		and sentry.health == initial_health - 21, "Impact ends the dash at the shield and leaves the sentry alive")
	run._player.position = front
	_fire_at(run, front, sentry)
	await _wait_ticks(24)
	_check(sentry.health < initial_health - 21, "Frontal fire reaches the sentry after the shield breaks")
	_check(run._director.get_children().filter(func(enemy: Node) -> bool: return enemy is Charger).size() == 1,
		"Reentering the bridge cannot release a second encounter charger")
	var original_seed := run.run_seed
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	current_scene._open_retry()
	current_scene._confirm_retry()
	await process_frame
	var replay := current_scene.active_run as Run
	_check(replay.run_seed == original_seed and replay.ferry.bridge_shield.active
		and not replay.ferry._bridge_encounter_released, "Same-seed retry restores the intact board and one-shot trigger")
	current_scene._return_to_menu()
	current_scene.select_difficulty(Config.EASY)
	_click_button(current_scene.entrance.actions.ferry)
	await process_frame
	var easy := current_scene.active_run as Run
	_check(not easy.ferry.bridge_shield.active and easy._director.enemy_at(1).spell_cover == null,
		"Easy preserves the original small-fireball bridge")
	current_scene._return_to_menu()
	print("M7 bridge smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _fire_at(run: Run, from: Vector3, target: Chaser) -> void:
	run.combat._launch_bolt(from, (target.position - from).normalized())
