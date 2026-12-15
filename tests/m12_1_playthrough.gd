extends "res://tests/m4_2_playthrough.gd"
## Launch-week end-to-end replay, using the existing Wastes keyboard pilot.
const LAUNCH_WEEK := 5


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	# Only the menu unlock is prepared. No in-run grants, health edits or forced outcomes.
	app._profile.settle("mine", DifficultyConfig.NORMAL, true, 1234, {})
	app.entrance.actions.watch.pressed.emit()
	app.watch_panel.modes[3].pressed.emit()
	app.watch_panel._show_week(LAUNCH_WEEK)
	app.watch_panel.start.pressed.emit()
	var before := FileAccess.get_file_as_string(app.profile_path)
	var first := await _play(app.active_run)
	# _hold_keys returns on physics_frame, before the physics step. Both buttons
	# must be pressed from process_frame so input begins at the same run tick.
	await process_frame
	app.retry_button.pressed.emit()
	var second := await _play(app.active_run)
	var saved: Dictionary = app._profile.weekly.read_score(LAUNCH_WEEK)
	print("WEEKLY first=", first, " retry=", second, " saved=", saved)
	_check(first == second and first.result == "WON", "Same clear after retry")
	_check(saved.wins == 2 and saved.attempts == 2 and saved.best_ticks == mini(first.ticks, second.ticks), "Two weekly clears")
	_check(before == FileAccess.get_file_as_string(app.profile_path), "Story data unchanged")
	app._return_to_menu()
	await process_frame
	print("M12.1 playthrough finished with %d failure(s)." % _failures)
	quit(_failures)


func _play(run: Run) -> Dictionary:
	var player := run._player
	var lit: Array[int] = []
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 43200:
		if paused:
			await process_frame
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var goal := Vector3.ZERO
		var holding := false
		if run.boss_spawned:
			goal = run.boss.position + (player.position - run.boss.position).normalized() * 3.35
		else:
			var o := run.objective
			if (not o.carrying and o.station.lit) or (o.carrying and o.near_station):
				await _hold_keys([KEY_SPACE], 1)
				continue
			holding = not o.carrying
			goal = o.lamp.position if holding else o.station.position
		var keys: Array[Key] = []
		keys.assign(_step(run, player.position, goal, holding, run._director.get_children(), player.move_speed))
		await _hold_keys(keys, 12)
		if run.objective.lit_count > lit.size():
			lit.append(run.elapsed_ticks)
	return {"seed": run.run_seed, "lit": lit, "ticks": run.elapsed_ticks, "hp": run.health.current_health,
		"kills": run.defeated_count, "result": Run.Outcome.keys()[run.outcome]}
