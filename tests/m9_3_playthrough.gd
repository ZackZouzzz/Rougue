extends "res://tests/m9_2_playthrough.gd"
## Normal combat with real movement, auto-casts and first offered upgrade. No overrides to the world.

func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app._profile.unlock_expedition()
	for route in 2:
		var wins := 0
		for seed_id in SEEDS:
			var report := await _journey(route, seed_id, false)
			if report.size() == 3 and report.back().result == "WON":
				if wins == 0:
					var replay := await _journey(route, seed_id, true)
					_check(report == replay, "Same route after both camp reloads including upgrade candidates and HP")
				wins += 1
		_check(wins > 0, "Cleared route %d on %d seeds" % [route, wins])
	print("M9.3 playthrough finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _journey(route: int, seed_id: int, reload_camps: bool) -> Array:
	var app := current_scene
	var panel = app.itinerary
	app.entrance.actions.trip.pressed.emit()
	panel.seed_value = seed_id
	panel.hero.select(1 - route)
	panel.hero.item_selected.emit(1 - route)
	panel.cards[route].pressed.emit()
	panel.confirm.pressed.emit()
	await process_frame
	var report := []
	for stage in 3:
		var run := app.active_run as Run
		var offers := []
		var obj := run.objective
		var path := [0, 2] if run.ferry != null else [0, 1]
		if run.city != null:
			path = [1, 2]
		var placed_at := -1
		while run.elapsed_ticks < 10000 and run.outcome == Run.Outcome.ACTIVE:
			if paused:
				if not _check(app._shown_offer > 0, "Upgrade prompt"):
					break
				offers.append(Array(run.progression.offer_options).duplicate())
				app._choose_upgrade(0)
				await process_frame
				continue
			var pos := run._player.position
			var target := pos
			if run.boss_spawned:
				var angle := Vector2(pos.x, pos.z).angle() + 0.42
				target = Vector3(cos(angle), 0, sin(angle)) * 3.85
			elif run.elite_wave_started:
				if run.mine != null:
					target.x = 0.0
					target.z = sin(run.elapsed_ticks / 40.0) * 2.6
				else:
					var center := Vector3(4.6, 0, 0.3) if run.ferry != null else Vector3(1.4, 0, 0)
					target = center + Vector3(cos(run.elapsed_ticks / 36.0) * 2.1, 0, sin(run.elapsed_ticks / 36.0) * 1.2)
			elif not obj.carrying and obj.station.lit:
				run.request_lamp_toggle()
			else:
				var index: int = path[obj.lit_count]
				var station := obj.stations[index]
				target = station.position
				if run.salt != null and index == run.salt.side and not run.salt.demonstration and run.salt.phase >= 2:
					target.z = -1.0
				elif run.ferry != null and index == 2 and pos.x < 1.9:
					target = Vector3(-2.15 if pos.x < -1.6 and absf(pos.z - Ferry.BRIDGE_Z) > 0.18 else 2.55, 0, Ferry.BRIDGE_Z)
				elif obj.carrying:
					if pos.distance_to(target) < 0.13:
						placed_at = run.elapsed_ticks
						run.request_lamp_toggle()
						target = pos
				else:
					var time := (run.elapsed_ticks - placed_at) / 60.0
					if run.mine != null:
						target.x += 1.7 * sin(time * 1.35)
					elif run.ferry != null:
						target += Vector3(sin(time * 1.33), 0, cos(time * 1.33)) * 2.25
					else:
						var orbit := (pos - target).normalized()
						target += (Vector3.RIGHT if orbit.is_zero_approx() else orbit).rotated(Vector3.UP, 0.6) * 2.1
			if run.ferry != null and pos.distance_to(target) > 0.4:
				target = _avoid(run, pos, target)
			var step := target - pos
			run.touch_movement = (Vector2(step.x, step.z) * 10.0).limit_length()
			await _wait_ticks(4)
		var d := run.setup.expedition
		var row := {"route": route, "seed": seed_id, "map": run.level_id, "stage": stage,
			"hp": run.health.current_health, "level": run.progression.level, "xp": run.progression.experience,
			"ticks": run.elapsed_ticks, "lit": obj.lit_count, "result": Run.Outcome.keys()[run.outcome],
			"branch": d.branch, "charm": d.charm, "offers": offers, "damage": run.stats.damage_by_source,
			"ember": run.combat.elemental.ember_zones, "ice": run.combat.elemental.frost_hits,
			"charm_uses": run.health.charm.uses, "candidates": app.expedition.data.get("candidates", []).duplicate()}
		print("TRIP_RUN ", JSON.stringify({"reload": reload_camps, "leg": row}))
		report.append(row)
		if run.outcome != Run.Outcome.WON or stage == 2:
			break
		if reload_camps:
			panel.cancel.pressed.emit()
			await process_frame
			app.entrance.actions.trip.pressed.emit()
		panel.cards[(0 if route == 0 else 1) if stage == 0 else 0].pressed.emit()
		panel.confirm.pressed.emit()
		if reload_camps:
			panel.cancel.pressed.emit()
			await process_frame
			app.entrance.actions.trip.pressed.emit()
		panel.confirm.pressed.emit()
		await process_frame
	app._return_to_menu()
	await process_frame
	return report
