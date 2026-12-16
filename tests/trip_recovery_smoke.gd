extends "res://tests/expedition_ui_smoke.gd"
## Forced outcomes, real route picker, supplies, checkpoint files and stamp writes.
const Trip = preload("res://game/progression/expedition.gd")
const TRIP_SEED := 3931456721

class TestProfile extends Profile:
	var blocked := false
	var writes := 0

	func _save() -> bool:
		writes += 1
		return not blocked and super._save()


func _result(tag: String) -> void:
	await _settle()
	var bounds := root.get_visible_rect()
	for c in app.overlay.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and (c is Label or c is Button or c is PanelContainer):
			_check(bounds.encloses(c.get_global_rect()), "Off screen " + tag + " " + c.name)
			if Lang.english and (c is Label or c is Button):
				_check(not RegEx.create_from_string("[一-龥]").search(c.text), "English " + c.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _city(route: int) -> Run:
	var picker = app.itinerary
	app._open_expedition()
	picker.routes(app._profile, TRIP_SEED, Profile.Config.NORMAL,
		Profile.Heroes.initial_heroes()[1 - route], Profile.Config.VOLT)
	await _tap(picker.cards[route])
	await _tap(picker.confirm)
	for choice in [0, 1]:
		await _finish_leg()
		await _tap(picker.cards[choice])
		await _tap(picker.confirm)
		await _tap(picker.confirm)
	var run := app.active_run as Run
	_check(run.city != null and run.setup.expedition.claims.size() == 2, "Ready at last camp")
	return run


func _cleared() -> bool:
	var path: String = app.expedition.path
	return not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak")


func _failure(route: int, action: String, tag: String) -> void:
	var profile := app._profile as TestProfile
	var run := await _city(route)
	var key: String = "trip_" + Trip.ROUTES[route]
	var path: String = app.expedition.path
	var old := profile._data().duplicate(true)
	var original := FileAccess.get_sha256(profile_path)
	var before := FileAccess.get_sha256(path)
	var remaining := 1200 if action == "replace" else 3600
	var seed_before := run.run_seed
	var build := run.setup.expedition
	profile.blocked = true
	profile.writes = 0
	run.elapsed_ticks = remaining
	run._finish(Run.Outcome.WON)
	var save := app.watch_save as Button
	_check(save.is_visible_in_tree() and save.has_focus(), "Offer retry " + tag)
	_check(profile.writes == 1 and profile._data() == old and original == FileAccess.get_sha256(profile_path),
		"No premature award " + tag)
	var disk := Trip.new(profile_path)
	_check(disk.restore(false) and disk.data.stage == 2 and disk.data.ready and disk.data.seed == TRIP_SEED
		and disk.data.claims == build.claims and FileAccess.get_sha256(path) == before
		and FileAccess.get_sha256(path + ".bak") == before, "Keep both camps " + tag)
	if not save.visible or _cleared():
		profile.blocked = false
		app._return_to_menu()
		await _settle()
		return
	await _result(tag + "-failed")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _settle()
	_check(paused and app.active_run == run and save.has_focus(), "Back protects the result")
	await _tap(app.retry_button)
	_check(app.itinerary.seed_value == TRIP_SEED and app.itinerary.selected == route, "Pinned retry route")
	await _tap(app.itinerary.cancel)
	_check(save.visible and save.has_focus() and FileAccess.get_sha256(path) == before, "Cancel preserves camp")
	await _tap(save)
	_check(profile.writes == 2 and save.visible and FileAccess.get_sha256(path) == before,
		"Blocked retry keeps camp")
	profile.blocked = false
	if action == "replace":
		await _tap(app.restart_button)
		await _tap(app.itinerary.confirm)
		_check(_cleared() and app.active_run.setup.expedition.stage == 0 and profile._data() == old,
			"Only confirmed new departure replaces previous camp")
		app._return_to_menu()
		await _settle()
		return
	if action == "resume":
		await _tap(app.overlay_return)
		_check(FileAccess.get_sha256(path) == before, "Menu keeps last camp")
		reload_current_scene()
		await scene_changed
		app = current_scene
		profile = TestProfile.new(profile_path)
		app._profile = profile
		await _tap(app.entrance.main)
		_check(app.itinerary.mode == "ready", "Resume from last camp")
		await _screen(tag + "-camp")
		await _tap(app.itinerary.confirm)
		run = app.active_run
		_check(run.run_seed == seed_before and run.setup.expedition.claims == build.claims
			and run.setup.expedition.branch == build.branch and run.setup.expedition.charm == build.charm,
			"Same seed and supplies after scene reload")
		run.elapsed_ticks = remaining
		profile.writes = 0
		run._finish(Run.Outcome.WON)
		save = app.watch_save
	else:
		profile.writes = 0
		_touch(app.overlay_return, true, 2)
		await _tap(save)
		_touch(app.overlay_return, false, 2)
	save.pressed.emit()
	var saved := Profile.new(profile_path)
	_check(profile.writes == 1 and _cleared() and app.active_run == run and not save.visible
		and saved.stamps.get(key) == 180000 and run.elapsed_ticks == remaining, "One full-trip stamp " + tag)
	_check(app.overlay_summary.text.contains(Lang.t(Profile.STAMPS[key])), "Stamp receipt")
	await _result(tag + "-saved")
	await _tap(app.overlay_return)


func _verify() -> void:
	for lang in ["zh", "en"]:
		if lang == "en":
			profile_path = profile_path.get_basename() + "-en.json"
			_check(Lang.switch_language(profile_path) == OK, "English test fixture")
		change_scene_to_file("res://game/app/app.tscn")
		await scene_changed
		app = current_scene
		app._profile = TestProfile.new(profile_path)
		app._profile.unlock_expedition()
		await _failure(0, "retry", lang + "-mine")
		await _failure(1, "resume", lang + "-ferry")
		await _failure(0, "replace", lang + "-replace")
		# Keep the slower-clear control independent of a previous assertion failure.
		if not app._profile.stamps.has("trip_mine"):
			app._profile.award("trip_mine", 10800)
		for outcome in [Run.Outcome.WON, Run.Outcome.DEFEATED, Run.Outcome.TIMED_OUT]:
			var run := await _city(0)
			var previous := FileAccess.get_sha256(profile_path)
			run.elapsed_ticks = 4200
			run._finish(outcome)
			_check(_cleared() and not app.watch_save.visible and previous == FileAccess.get_sha256(profile_path),
				"Slower clear, defeat and timeout close trip without rewriting best")
			await _tap(app.overlay_return)
	OS.delay_msec(160)
	print("Trip recovery finished with %d failure(s)." % failures)
	quit(int(failures > 0))
