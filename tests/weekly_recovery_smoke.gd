extends "res://tests/m12_1_smoke.gd"
## Exercise real score files in the test profile. Only time and outcomes are injected.
var app: Node
var weekly: Weekly
var target: int


func _touch(button: Button, down: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.position = button.get_global_rect().get_center()
	event.index = finger
	event.pressed = down
	root.push_input(event, true)


func _tap(button: Button) -> void:
	await process_frame
	await process_frame
	_check(button.is_visible_in_tree() and not button.disabled, "Tap " + button.text)
	_touch(button, true, 1)
	_touch(button, false, 1)
	await process_frame
	await process_frame


func _change_selection(button: Button, label: String) -> void:
	var panel = app.watch_panel
	_touch(panel.start, true, 2)
	await _tap(button)
	_touch(panel.start, false, 2)
	_check(app.active_run == null and panel.visible, "Held launch after " + label)
	if app.active_run:
		app._return_to_menu()
		app._open_watch()
		panel._show_week(target)
	await process_frame
	await process_frame


func _retry_score(outcome: Run.Outcome, ticks: int, tag: String) -> void:
	var run := app.active_run as Run
	var score_path := weekly.path_for(target)
	var previous := FileAccess.get_sha256(score_path)
	var before := weekly.read_score(target)
	# Block the temporary file only. The valid previous score remains readable.
	var block := ProjectSettings.globalize_path("%s.%d.tmp" % [score_path, OS.get_process_id()])
	_check(DirAccess.make_dir_absolute(block) == OK, "Create test obstruction")
	run.elapsed_ticks = ticks
	run._finish(outcome)
	var save := app.watch_save as Button
	_check(save.is_visible_in_tree() and save.has_focus(), "Show retry save " + tag)
	if not save.is_visible_in_tree():
		DirAccess.remove_absolute(block)
		return
	_check(app.overlay_summary.text.contains(Lang.t("成绩未保存，重开或离开将丢失本次成绩")), "Discard warning")
	await _screen(app.overlay, tag + "-failed")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(app.active_run == run and save.has_focus(), "Back keeps the unsaved result")
	await _tap(save)
	_check(save.visible and paused and previous == FileAccess.get_sha256(score_path)
		and weekly.read_score(target) == before, "Failed retry leaves score intact")
	_check(DirAccess.remove_absolute(block) == OK, "Remove test obstruction")
	_touch(app.retry_button, true, 2)
	await _tap(save)
	_touch(app.retry_button, false, 2)
	await process_frame
	_check(app.active_run == run and paused and run.elapsed_ticks == ticks and not save.visible,
		"Retry save keeps result and cancels held replay")
	var score := Weekly.new(path).read_score(target)
	var won := outcome == Run.Outcome.WON
	var improved: bool = won and ticks < before.best_ticks
	_check(score.attempts == before.attempts + 1 and score.wins == before.wins + int(won)
		and score.best_ticks == (ticks if improved else before.best_ticks), "Count exactly one attempt")
	_check(app.overlay_summary.text.contains(Weekly.summary(score))
		and (app.overlay_title.text == Lang.t("周挑战新纪录")) == improved, "Refresh best and title")
	save.pressed.emit()
	_check(weekly.read_score(target) == score, "Ignore duplicate save")
	await _screen(app.overlay, tag + "-saved")


func _verify() -> void:
	target = Weekly.today() - 1
	for tag in ["zh", "en"]:
		if tag == "en":
			path = path.get_basename() + "-en.json"
			_check(Lang.switch_language(path) == OK, "Temporary English settings")
		change_scene_to_file("res://game/app/app.tscn")
		await scene_changed
		app = current_scene
		app._profile.settle("mine", Config.NORMAL, true, 1234, {})
		weekly = app._profile.weekly
		var story := FileAccess.get_sha256(path)
		_check(weekly.record(target, 2400, true).get("improved", false), "Prepare archive")
		app._open_watch()
		var panel = app.watch_panel
		await _change_selection(panel.modes[3], "switch to weekly")
		panel._show_week(Weekly.today())
		await _change_selection(panel.previous, "change week")
		_check(panel.week == target, "Selected archive")
		await _screen(panel, tag + "-archive")
		await _tap(panel.start)
		for trial in [[Run.Outcome.WON, 1800, "best"], [Run.Outcome.WON, 2700, "slower"],
				[Run.Outcome.DEFEATED, 1900, "defeat"], [Run.Outcome.TIMED_OUT, 43200, "timeout"]]:
			_check(app.active_run.setup.weekly_index == target and app.active_run.run_seed == Weekly.seed_for(target),
				"Pinned weekly retry")
			await _retry_score(trial[0], trial[1], tag + "-" + trial[2])
			await _tap(app.retry_button)
		var file_path := weekly.path_for(target)
		var invalid := weekly.read_score(target)
		invalid.config = "different"
		var file := FileAccess.open(file_path, FileAccess.WRITE)
		file.store_string(JSON.stringify(invalid) if tag == "zh" else "{")
		file.close()
		var original := FileAccess.get_sha256(file_path)
		app.active_run.elapsed_ticks = 600
		app.active_run._finish(Run.Outcome.WON)
		_check(not app.watch_save.visible and not app.retry_button.visible, "Block incompatible replay")
		await _screen(app.overlay, tag + "-protected")
		app.watch_save.pressed.emit()
		app.retry_button.pressed.emit()
		_check(app.overlay.visible and original == FileAccess.get_sha256(file_path), "Preserve unreadable score")
		if not app.overlay.visible:
			app._return_to_menu()
			continue
		await _tap(app.restart_button)
		_check(panel.week == target and panel.start.disabled, "Protected week in archive")
		await _tap(panel.current)
		_check(not panel.start.disabled and weekly.read_score(Weekly.today()).attempts == 0,
			"Current week unaffected")
		await _tap(panel.start)
		var index: int = app.active_run.setup.weekly_index
		app.active_run.elapsed_ticks = 600
		app.active_run._finish(Run.Outcome.WON)
		# Replace only the temporary fixture between a successful result and replay.
		file = FileAccess.open(weekly.path_for(index), FileAccess.WRITE)
		file.store_string("{}")
		file.close()
		await _tap(app.retry_button)
		_check(app.active_run == null and panel.visible and panel.start.disabled and panel.week == index
			and FileAccess.get_file_as_string(weekly.path_for(index)) == "{}", "Recheck week on replay")
		_check(story == FileAccess.get_sha256(path), "Story unchanged")
		if panel.visible:
			await _tap(panel.cancel)
		else:
			app._return_to_menu()
			await process_frame
	OS.delay_msec(150)
	print("Weekly recovery finished with %d failure(s)." % failures)
	quit(int(failures > 0))
