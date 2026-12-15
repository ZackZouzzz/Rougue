extends SceneTree
## Only the test fixture injects outcomes. Keep player saves out of the replay checks.
const Profile = preload("res://game/progression/player_profile.gd")
const Weekly = Profile.Weekly
const Setup = Weekly.Setup
const Config = Weekly.Config
const Run = preload("res://game/run/run.gd")
const Lang = Weekly.Lang
var failures := 0
var path := "user://weekly-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = path
			node._use_touch = OS.get_environment("ROUGUE_SOLO_DESKTOP") != "1")
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + label)


func _screen(control: Control, tag: String) -> void:
	for i in 4:
		await process_frame
	for node in control.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button):
			_check(root.get_visible_rect().encloses(node.get_global_rect()), "Bounds " + node.text)
			if Lang.english:
				_check(not RegEx.create_from_string("[一-龥]").search(node.text), "English " + node.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _offer(run: Run) -> Array:
	run.progression.grant_experience(3)
	_check(run.progression.open_next_offer(), "Level up")
	return run.progression.offer_options.duplicate()


func _verify() -> void:
	_check(Weekly.week_of("2026-11-08") == -1 and Weekly.make_setup(-1) == null, "Before origin")
	_check(Weekly.week_of("2026-12-13") == 4 and Weekly.week_of("2026-12-14") == 5, "Monday reset")
	_check(Weekly.week_of("2027-01-01") == Weekly.week_of("2026-12-31"), "Year boundary")
	_check(Weekly.monday(Weekly.week_of("2028-02-29")) == "2028-02-28", "Leap day")
	var seeds := {}
	for i in 108:
		var s := Weekly.make_setup(i)
		var pick := s.selection_for(1)
		_check(s.seed > 0 and not seeds.has(s.seed) and s.seed == Weekly.make_setup(i).seed, "Seed %d" % i)
		_check(pick.secondary_spell != &"" and s.weekly and s.weekly_index == i, "Pair %d" % i)
		seeds[s.seed] = true
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var panel = app.watch_panel
	var profile := app._profile as Profile
	var latest := Weekly.today()
	app.entrance.actions.watch.pressed.emit()
	panel.modes[3].pressed.emit()
	panel.start.pressed.emit()
	_check(panel.start.disabled and app.active_run == null, "First clear required")
	await _screen(panel, "locked")
	profile.settle("mine", Config.NORMAL, true, 1234, {})
	panel.modes[3].pressed.emit()
	_check(panel.week == latest and panel.following.disabled and not panel.start.disabled, "Current week")
	await _screen(panel, "current")
	panel.previous.pressed.emit()
	_check(panel.week == latest - 1 and not panel.current.disabled, "Back")
	panel.following.pressed.emit()
	_check(panel.week == latest, "Forward")
	panel.previous.pressed.emit()
	panel.current.pressed.emit()
	_check(panel.week == latest and panel.following.disabled, "Today")
	app._start_weekly(latest + 1)
	_check(app.active_run == null, "Reject future weeks")
	var before := FileAccess.get_file_as_string(path)
	var maps := {}
	for i in range(latest, latest - 6, -1):
		panel._show_week(i)
		panel.start.pressed.emit()
		var run := app.active_run as Run
		maps[run.level_id] = true
		_check(run.watch == null and run.full_level and run.setup.weekly_index == i and run.run_seed == Weekly.seed_for(i), "Start %d" % i)
		_check(run.progression.equipped_spells().size() == 2 and run.progression.chapter_pool.is_empty()
			and run.progression.upgrade_stacks.is_empty() and not run.setup.specialized, "Fixed loadout")
		var cards := _offer(run)
		var event_schedule = run.events.schedule.duplicate(true)
		app._set_view(app.View.PAUSED)
		_check(app.restart_button.visible and app.restart_button.text == Lang.t("重试本期"), "Pause retry")
		app.restart_button.pressed.emit()
		run = app.active_run
		_check(run.run_seed == Weekly.seed_for(i) and run.setup.is_rechallenge and _offer(run) == cards
			and run.events.schedule == event_schedule, "Same cards and events %d" % i)
		_check(profile.weekly.read_score(i).attempts == 0, "Restart has no result")
		print("WEEK ", Weekly.monday(i), " ", run.level_id, " ", run.setup.difficulty_id, " ", run.run_seed, " ", cards)
		app._return_to_menu()
		app.entrance.actions.watch.pressed.emit()
	_check(maps.size() == 6, "Six rotating maps")
	var index := latest - 1
	panel._show_week(index)
	panel.start.pressed.emit()
	for trial in [[300, Run.Outcome.DEFEATED], [2400, Run.Outcome.WON], [2600, Run.Outcome.WON], [1800, Run.Outcome.WON], [4000, Run.Outcome.TIMED_OUT]]:
		var run := app.active_run as Run
		run.elapsed_ticks = trial[0]
		run._finish(trial[1])
		_check(app.retry_button.visible and app.restart_button.text == Lang.t("周挑战列表") and not app.chapter_return.visible, "Fixed retry only")
		if trial[0] == 1800:
			await _screen(app.overlay, "best")
		app.retry_button.pressed.emit()
		_check(app.active_run.setup.weekly_index == index and app.active_run.run_seed == Weekly.seed_for(index), "Pinned archive")
	app._return_to_menu()
	_check(before == FileAccess.get_file_as_string(path), "No profile writes")
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	panel = app.watch_panel
	profile = app._profile
	var score := profile.weekly.read_score(index)
	_check(score.wins == 3 and score.attempts == 5 and score.best_ticks == 1800 and profile.weekly.read_score(latest).attempts == 0, "Independent personal best")
	app.entrance.actions.watch.pressed.emit()
	panel.modes[3].pressed.emit()
	panel.previous.pressed.emit()
	await _screen(panel, "en-archive")
	var file_path := profile.weekly.path_for(index)
	for key in ["rules", "seed", "config", "wins", "monday", "attempts", "best_ticks"]:
		var bad := score.duplicate()
		bad[key] = -1 if key in ["attempts", "best_ticks"] else 99999
		var text := JSON.stringify(bad)
		var file := FileAccess.open(file_path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		panel._show_week(index)
		_check(panel.start.disabled and profile.weekly.record(index, 20, true).has("error"), "Reject " + key)
		app._start_weekly(index)
		_check(app.active_run == null and FileAccess.get_file_as_string(file_path) == text, "Preserve " + key)
		if key == "rules":
			await _screen(panel, "en-incompatible")
	panel.current.pressed.emit()
	panel.start.pressed.emit()
	app.active_run.elapsed_ticks = 600
	app.active_run._finish(Run.Outcome.WON)
	await _screen(app.overlay, "en-result")
	app.restart_button.pressed.emit()
	_check(app.active_run == null and panel.visible and panel.week == latest and panel.mode == Weekly.MODE, "Return to archive")
	panel.cancel.pressed.emit()
	app.select_difficulty(Config.EASY)
	app._start_local(Setup.TRIAL)
	_check(app.active_run.simple_mode and not app.active_run.setup.weekly and app.active_run.progression.equipped_spells() == [Config.FIRE], "Easy unchanged")
	app._return_to_menu()
	await process_frame
	OS.delay_msec(150)
	print("M12.1 smoke finished with %d failure(s)." % failures)
	quit(failures)
