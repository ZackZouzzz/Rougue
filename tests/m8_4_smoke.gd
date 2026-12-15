extends "res://tests/m6_3_smoke.gd"
## Isolate the tide clock and charge boundaries. See m8_4_playthrough for full combat.

const Salt = preload("res://game/world/salt_arena.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	_click_button(app.entrance.actions.salt)
	await process_frame
	var run := app.active_run as Run
	var obj := run.objective
	var salt := run.salt
	var player := run._player
	var north := obj.stations[Salt.NORTH]
	var south := obj.stations[Salt.SOUTH]
	var hz := Engine.physics_ticks_per_second
	var guards := []
	run._director.enabled = false
	run.combat.auto_cast = false
	obj.guards_requested.disconnect(run._director.add_station_guards)
	obj.guards_requested.connect(func(_point, number): guards.append(number))
	_check(run.level_id == RunSetup.SALT and obj.required_ticks() == 8 * hz
		and salt.phase == Salt.Phase.IDLE and run.time_limit_seconds == 720, "Salt starts dry with three 8s lamps")
	player.position = obj.stations[Salt.WEST].position
	run.request_lamp_toggle()
	await _wait_ticks(3)
	player.position = north.position
	await _wait_ticks(4 * hz)
	_check(salt.demonstration and salt.phase == Salt.Phase.FLOOD and not north.submerged
		and run.health.current_health == 100, "West demonstration never damages players or locks the lowland")
	player.position = obj.stations[Salt.WEST].position
	await _wait_ticks(8 * hz)
	_check(obj.lit_count == 1 and salt.phase == Salt.Phase.CALM, "West lights after returning from the demonstration")
	run.request_lamp_toggle()
	await _wait_ticks(2)
	player.position = north.position
	run.request_lamp_toggle()
	await _wait_ticks(2)
	await _wait_ticks(salt.ticks_left)
	_check(salt.side == Salt.NORTH and salt.phase == Salt.Phase.WARNING and salt.ticks_left == 3 * hz
		and obj.charging and app.objective_hint.text.contains("高地") and app.guide_arrow.visible,
		"Three seconds of warning with a safe exit")
	var before := north.charged_ticks
	app._set_view(app.View.PAUSED)
	await _wait_ticks(40)
	_check(paused and salt.ticks_left == 3 * hz and north.charged_ticks == before, "Pause freezes wave and lamp")
	app._resume()
	run.progression.grant_experience(run.progression.experience_needed())
	await _wait_ticks(1)
	var at_offer := salt.ticks_left
	before = north.charged_ticks
	await _wait_ticks(40)
	_check(paused and app._shown_offer > 0 and salt.ticks_left == at_offer
		and north.charged_ticks == before, "Card selection freezes wave and lamp")
	app._choose_upgrade(0)
	await _wait_ticks(at_offer - 1)
	_check(north.charged_ticks == before + at_offer - 1 and salt.ticks_left == 1 and not north.submerged,
		"Charging continues through the last warning tick")
	var hp := run.health.current_health
	var held := north.charged_ticks
	await _wait_ticks(1)
	_check(salt.ticks_left == 4 * hz and north.submerged and not south.submerged and not obj.charging
		and run.health.current_health == hp - 6, "First flood tick stops charging and hits only the warned side")
	await _wait_ticks(4 * hz - 1)
	_check(run.health.current_health == hp - 24 and north.charged_ticks == held,
		"Four damage pulses in four seconds, with no loss of progress")
	player.position = Vector3.ZERO
	await _wait_ticks(2)
	_check(not north.submerged and salt.side == Salt.SOUTH and salt.ticks_left == 8 * hz - 1
		and north.charged_ticks == held and app.objective_hint.text.contains("续充") and app.guide_arrow.visible,
		"Ebb switches sides and prompts return")
	await _drive(run, north.position)
	_check(north.charged_ticks > held and guards == [1, 2], "Walking back resumes the original charge without another guard wave")
	await _wait_ticks(2 * hz)
	run.request_lamp_toggle()
	await _wait_ticks(2)
	player.position = south.position + Vector3.BACK * (obj.PLACE_RADIUS - 0.001)
	run.request_lamp_toggle()
	await _wait_ticks(2)
	await _wait_ticks(salt.ticks_left)
	var escape_start := run.elapsed_ticks
	hp = run.health.current_health
	run.touch_movement = Vector2.UP
	for i in 2 * hz:
		await physics_frame
		if Salt.basin(player.position) == Salt.WEST:
			break
	run.touch_movement = Vector2.ZERO
	_check(salt.side == Salt.SOUTH and salt.phase == Salt.Phase.WARNING and salt.ticks_left >= hz
		and Salt.basin(player.position) == Salt.WEST, "Southern exit from far placement edge took %d ticks" % (run.elapsed_ticks - escape_start))
	await _wait_ticks(1)
	_check(not app.guide_arrow.visible and app.objective_hint.text.contains("等退潮"),
		"Reaching safety during warning never redirects a player into the incoming wave")
	await _wait_ticks(salt.ticks_left + 4 * hz - 1)
	_check(south.submerged and not north.submerged and run.health.current_health == hp
		and guards == [1, 2, 3], "High ground avoids every pulse on the opposite tide")
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	app._open_retry()
	app._confirm_retry()
	await process_frame
	var retry := app.active_run as Run
	_check(retry.run_seed == TEST_SEED and retry.salt.phase == Salt.Phase.IDLE and retry.salt.start_tick < 0
		and retry.objective.lit_count == 0 and not retry.objective.stations[Salt.SOUTH].submerged,
		"Same-seed restart clears tide, guards and lamp progress")
	print("M8.4 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)
