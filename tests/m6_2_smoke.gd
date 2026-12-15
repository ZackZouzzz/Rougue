extends "res://tests/m1_1_smoke.gd"

const Heroes = preload("res://game/content/hero_catalog.gd")
const Chaser = preload("res://game/world/chaser.gd")
const ENCOUNTER_SEED := 3202


func _verify() -> void:
	node_added.connect(func(node: Node) -> void:
		if node is Run:
			node.run_seed = ENCOUNTER_SEED)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	await _stand_and_push(await _start_encounter(Heroes.LAMPLIGHTER))
	await _lure_and_return(await _start_encounter(Heroes.NIGHTWATCH))
	var path: String = current_scene.profile_path
	for saved_path in [path, path + ".bak"]:
		if FileAccess.file_exists(saved_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))
	print("M6.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _start_encounter(hero: StringName) -> Run:
	var app := current_scene
	var index: int = app._profile.unlocked_heroes.find(hero)
	app.menu_loadout.hero_menu.select(index)
	app.menu_loadout.hero_menu.item_selected.emit(index)
	_click_button(app.entrance.actions.wasteland)
	var run := app.active_run as Run
	run._director.enabled = false
	run.combat.auto_cast = false
	run.objective.station.guards_summoned = true
	run._player.position = run.objective.station.position
	var target := run.objective.station.position + Vector3.RIGHT * 2.55
	var inside := run._director.add_chaser(target)
	var outside := run._director.add_chaser(target + Vector3.FORWARD * 2.8)
	for enemy in [inside, outside]:
		enemy.move_speed = 0.0
		enemy.contact_damage = 0
	await _toggle_lamp(run)
	_check(run.run_seed == ENCOUNTER_SEED and run.objective.charging,
		"%s starts the same first-station encounter at seed %d" % [hero, ENCOUNTER_SEED])
	return run


func _stand_and_push(run: Run) -> void:
	var objective := run.objective
	var first := objective.station
	var inside := run._director.get_child(0) as Node3D
	var outside := run._director.get_child(1) as Node3D
	var target := inside.position
	var outside_start := outside.position
	var half := ceili(objective.required_ticks() * 0.5)
	for tick in range(half):
		if objective.charged_ticks >= half - 1:
			break
		await physics_frame
	_check(not first.halfway_reached and inside.position.is_equal_approx(target),
		"Staying in the field keeps the wave ready until the exact halfway tick")
	await physics_frame
	_check(first.halfway_reached and run.combat.feedback_events.size() == 1
		and run.combat.feedback_events[0][7] == "阵灯推波", "The first halfway tick shows one push wave")
	if DisplayServer.get_name() != "headless":
		var wave := run.combat._effects.get_child(0) as MeshInstance3D
		_check(wave != null and wave.visible and wave.mesh.material.albedo_color == Color("#fff3b6"),
			"The gold wave is rendered in the arena")
	await _wait_ticks(40)
	_check(inside.position.x - target.x > 0.7 and outside.position.is_equal_approx(outside_start),
		"The wave moves the enemy in the ring %.2f m and the outside enemy %.2f m" % [
			inside.position.x - target.x, outside.position.distance_to(outside_start)])
	var before := objective.charged_ticks
	run._player.position = objective.lamp.position + Vector3.RIGHT * 3.1
	await _wait_ticks(5)
	_check(objective.charged_ticks == before, "Leaving preserves the station's charge")
	run._player.position = objective.lamp.position
	await _wait_ticks(5)
	_check(objective.charged_ticks > before and run.combat.feedback_events.is_empty(),
		"Returning resumes charge without a second push")
	await _toggle_lamp(run)
	var second := objective.stations[1]
	second.guards_summoned = true
	run._player.position = second.position
	await _wait_ticks(2)
	second.charged_ticks = half - 1
	await _toggle_lamp(run)
	_check(second.halfway_reached and run.combat.feedback_events.size() == 1,
		"A different station has its own halfway wave")
	_click_button(current_scene.return_button)
	await process_frame


func _lure_and_return(run: Run) -> void:
	var objective := run.objective
	var actor := run._player
	var center := objective.lamp.position
	await _toggle_lamp(run)
	await _toggle_lamp(run)
	_check(actor.boost_ready_tick == 0, "Dropping and recalling the lamp never count as crossing")
	actor.position = center + Vector3.RIGHT * (objective.field_radius - 0.02)
	actor.impulse = Vector3.RIGHT * 4.0
	await _wait_ticks(3)
	_check(not objective.contains(actor.position) and actor.boost_ready_tick == 0,
		"An enemy impulse can push the player across without triggering the boost")
	actor.impulse = Vector3.ZERO
	run.progression.modifiers["lanternRadiusBonus"] = 0.25
	await _wait_ticks(3)
	_check(objective.contains(actor.position) and actor.boost_ready_tick == 0,
		"A radius change moves the boundary without triggering the boost")
	run.progression.modifiers.erase("lanternRadiusBonus")
	actor.position = center
	await _wait_ticks(3)

	var foe := run._director.get_child(0) as Chaser
	run.touch_movement = Vector2.RIGHT
	await _wait_for_side(run, false)
	run.touch_movement = Vector2.ZERO
	await process_frame
	var end_tick := actor.boost_until_tick
	var ready_tick := actor.boost_ready_tick
	var charge := objective.charged_ticks
	_check(ready_tick > end_tick and actor.get_node("BoostGlow").visible
		and current_scene.ability_hint.text.contains("生效中"), "Crossing out activates the blue glow and HUD")
	await _hold_keys([KEY_ESCAPE], 1)
	var paused_tick := run.elapsed_ticks
	await create_timer(0.75, true).timeout
	_check(paused and run.elapsed_ticks == paused_tick and actor.boost_until_tick == end_tick
		and actor.boost_ready_tick == ready_tick and actor.get_node("BoostGlow").visible,
		"Pause freezes both the active boost and its cooldown")
	await _hold_keys([KEY_ESCAPE], 1)
	var x := actor.position.x
	var start_tick := run.elapsed_ticks
	var foe_x := foe.position.x
	foe.move_speed = 1.05
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(18)
	run.touch_movement = Vector2.ZERO
	var speed := (actor.position.x - x) * Engine.physics_ticks_per_second / (run.elapsed_ticks - start_tick)
	_check(is_equal_approx(speed, actor.move_speed * actor._boost_factor) and objective.charged_ticks == charge
		and foe.position.x - foe_x > 0.1, "The boosted player lures a chaser out while charge is held")

	run.touch_movement = Vector2.LEFT
	await _wait_for_side(run, true)
	run.touch_movement = Vector2.ZERO
	await _wait_ticks(5)
	_check(objective.charged_ticks > charge and actor.boost_ready_tick == ready_tick,
		"Returning during cooldown resumes charge without refreshing the boost")
	foe.move_speed = 0.0
	run.touch_movement = Vector2.RIGHT
	await _wait_for_side(run, false)
	run.touch_movement = Vector2.ZERO
	await _wait_ticks(end_tick - run.elapsed_ticks + 4)
	_check(not actor.get_node("BoostGlow").visible and run.elapsed_ticks < ready_tick
		and current_scene.ability_hint.text.contains("秒后就绪"), "Boost expires before cooldown completes")
	await _wait_ticks(ready_tick - run.elapsed_ticks + 2)
	_check(actor.boost_ready_tick == ready_tick, "Standing outside at cooldown completion does not re-trigger")

	var before := foe.position
	objective.charged_ticks = ceili(objective.required_ticks() * 0.5) - 1
	run.touch_movement = Vector2.LEFT
	await _wait_for_side(run, true)
	run.touch_movement = Vector2.ZERO
	await _wait_ticks(5)
	_check(actor.boost_ready_tick > ready_tick and actor.get_node("BoostGlow").visible
		and objective.station.halfway_reached and foe.position.is_equal_approx(before),
		"Crossing back after cooldown reactivates the boost and charges past halfway without a push")
	_click_button(current_scene.return_button)
	await process_frame
	var fresh := await _start_encounter(Heroes.NIGHTWATCH)
	_check(fresh._player.boost_ready_tick == 0 and fresh._player.boost_until_tick == 0
		and fresh.objective.stations.all(func(station) -> bool: return not station.halfway_reached),
		"Returning to the menu and starting again resets every ability")


func _toggle_lamp(run: Run) -> void:
	run.request_lamp_toggle()
	await _wait_ticks(2)


func _wait_for_side(run: Run, inside: bool) -> void:
	for attempt in range(130):
		if run.objective.contains(run._player.position) == inside:
			return
		await physics_frame
	_check(false, "Player crossed the boundary within 130 ticks")
