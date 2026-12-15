extends "res://tests/m9_2_playthrough.gd"
## Reuse the route pilot with a fixed seed, real guard waves, auto-casts and normal HP.
const Salt = Run.SaltArena


func _verify() -> void:
	node_added.connect(func(node: Node):
		if node is Run:
			node.run_seed = _seed_value)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app.menu_loadout.show_choices(app._profile, Heroes.LAMPLIGHTER, Config.VOLT)
	for id: String in RunSetup.CONTRACTS:
		if OS.get_cmdline_user_args().size() and id not in OS.get_cmdline_user_args():
			continue
		var stage := String(RunSetup.CONTRACTS[id])
		app._profile.settle(stage, Config.NORMAL, true, 43200, {})
		var clears := 0
		for value in [8042, 9413, 1729]:
			_seed_value = value
			app.entrance.actions.stamps.pressed.emit()
			app.book.cards[app._profile.STAMPS.keys().find(id)].pressed.emit()
			app.book.start.pressed.emit()
			await process_frame
			var run := app.active_run as Run
			_check(run.setup.contract == id and run.run_seed == value, "Fixed challenge " + id)
			await _pilot(run)
			if run.outcome == Run.Outcome.WON:
				clears += 1
			app._return_to_menu()
			await process_frame
		_check(clears > 0, "Clears %s %d/3" % [id, clears])
	print("M12.2 routes finished with %d failure(s)." % _failures)
	quit(_failures)


func _pilot(run: Run) -> void:
	var obj := run.objective
	var placed_at := 0
	var max_shells := 0
	while run.elapsed_ticks < 12000 and run.outcome == Run.Outcome.ACTIVE:
		if paused:
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var goal := pos
		if run.boss_spawned and is_instance_valid(run.boss):
			if run.salt:
				var angle := Vector2((pos.x - 8.1) / 2.45, pos.z / 5.5).angle() - 0.32
				goal = Vector3(8.1 + 2.45 * cos(angle), 0, 5.5 * sin(angle))
			else:
				goal = _orbit(run, pos)
		elif not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif obj.lit_count < 3:
			var index := obj.lit_count
			var station := obj.stations[index]
			goal = station.position
			if run.salt and run.salt.threatens(goal):
				goal.z = signf(goal.z) * 1.0
			elif run.ferry and index == Ferry.TERMINAL and pos.x < 1.9:
				var lane := Ferry.FORD_Z
				goal = Vector3(-2.15 if pos.x < -1.6 and absf(pos.z - lane) > 0.18 else 2.55, 0, lane)
			elif obj.carrying and pos.distance_to(goal) < 0.12:
				placed_at = run.elapsed_ticks
				run.request_lamp_toggle()
			elif not obj.carrying:
				var time := (run.elapsed_ticks - placed_at) / 60.0
				var side := -1.0 if goal.x > 0.0 else 1.0
				goal = obj.lamp.position + Vector3(side * sin(time * 1.33), 0, cos(time * 1.33)) * 2.25
		if not run.salt and not run.boss_spawned and pos.distance_to(goal) > 0.4:
			goal = _avoid(run, pos, goal)
		if run.setup.contract == RunSetup.VIGIL:
			var shells := 0
			for enemy in run._director.get_children():
				if enemy.shell_target != null:
					shells += 1
			max_shells = maxi(shells, max_shells)
		var steer := goal - pos
		run.touch_movement = (Vector2(steer.x, steer.z) * 10.0).limit_length()
		await _wait_ticks(4)
	print("CONTRACT ", JSON.stringify({"id": run.setup.contract, "seed": run.run_seed,
		"result": Run.Outcome.keys()[run.outcome], "ticks": run.elapsed_ticks, "hp": run.health.current_health,
		"lit": obj.lit_count, "kills": run.defeated_count, "peak_shells": max_shells,
		"first_tide": run.salt.first_side if run.salt else 0, "beam_shots": run.ferry.beam.shots if run.ferry else 0}))
