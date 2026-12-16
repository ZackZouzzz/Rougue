extends "res://tests/m11_7_smoke.gd"
## Simulate failed profile writes without changing file permissions or the player's saves.

class TestProfile extends Profile:
	var blocked := false

	func _save() -> bool:
		if blocked:
			return false
		return super._save()


func _tap(button: Button) -> void:
	await process_frame
	await process_frame
	_check(button.is_visible_in_tree() and not button.disabled, "Enabled action " + button.text)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = button.get_global_rect().get_center()
		event.index = 1
		event.pressed = down
		root.push_input(event, true)
	await process_frame
	await process_frame


func _start(mode: String, hero: StringName) -> Run:
	var app := current_scene
	app._open_watch()
	var panel = app.watch_panel
	panel._select(mode)
	for i in app._profile.unlocked_heroes.size():
		if panel.hero == hero:
			break
		panel._change_hero()
	_check(panel.hero == hero, "Requested hero available")
	await _tap(panel.start)
	var run := app.active_run as Run
	run.set_physics_process(false)
	run.elapsed_ticks = 3600 if not Lang.english else 3000
	return run


func _retry(profile: TestProfile, camp: bool, label: String) -> bool:
	var app := current_scene
	var run := app.active_run as Run
	var tick := run.elapsed_ticks
	var previous := profile.watch.duplicate(true)
	var before := FileAccess.get_sha256(path)
	var section: Control = app.watch_panel if camp else app.overlay
	await _screen(label + "-failed")
	var save := section.find_child("RetryWatchSave", true, false) as Button
	if not save or not save.is_visible_in_tree():
		_check(false, label + " has no way to save again")
		profile.blocked = false
		return false
	_check(save.text == ("Retry save" if Lang.english else "重试保存") and save.has_focus(), "Dedicated retry " + label)
	if not camp:
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await process_frame
		_check(app.active_run == run and app.overlay.visible, "Back leaves failed results available")
	await _tap(save)
	_check(paused and run == app.active_run and tick == run.elapsed_ticks and save.is_visible_in_tree()
		and profile.watch == previous and before == FileAccess.get_sha256(path), "Failed retry is safe " + label)
	profile.blocked = false
	await _tap(save)
	_check(run == app.active_run and tick == run.elapsed_ticks and paused and not save.is_visible_in_tree()
		and Profile.new(path).watch == profile.watch and previous != profile.watch, "Saved without restarting " + label)
	var written := FileAccess.get_sha256(path)
	save.pressed.emit()
	_check(written == FileAccess.get_sha256(path) and app.active_run == run, "Ignore stale retry " + label)
	await _screen(label + "-saved")
	return true


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	for tag in ["zh", "en"]:
		var app := current_scene
		var profile := TestProfile.new(path)
		app._profile = profile
		for key in profile.codex.ranks:
			profile.codex.ranks[key] = 3
		_check(profile._save(), "Save fixture")
		var run := await _start(Watch.ELITE, Heroes.LAMPLIGHTER)
		profile.blocked = true
		run.watch.cleared = 3
		run._finish(Run.Outcome.WON)
		if await _retry(profile, false, tag + "-elite"):
			_check(profile.watch.elite_ms == run.elapsed_ticks * 1000 / 60, "Best time recovered")
		app._return_to_menu()
		await process_frame
		var hero := Heroes.NIGHTWATCH if Lang.english else Heroes.LAMPLIGHTER
		run = await _start(Watch.MASTERY, hero)
		profile.blocked = true
		run.watch.cleared = 3
		run._finish(Run.Outcome.WON)
		_check(String(hero) not in profile.watch.mastered, "Failed mastery did not leak")
		if await _retry(profile, false, tag + "-mastery"):
			_check(profile.watch.mastered.count(String(hero)) == 1, "Single mastery award")
			var seed_before := run.run_seed
			await _tap(app.retry_button)
			_check(app.active_run != run and app.active_run.run_seed == seed_before
				and app.active_run.setup.specialized, "Same seed remains a separate action")
		app._return_to_menu()
		await process_frame
		run = await _start(Watch.ENDLESS, Heroes.LAMPLIGHTER)
		var panel = app.watch_panel
		var wave := 9 if Lang.english else 3
		var previous_exit: int = profile.watch.extracted
		profile.blocked = true
		run.health.take_damage(7)
		run.watch.wave = wave
		run.watch.pending.clear()
		run.watch.after_combat(run)
		_check(panel.brief.text.contains("93 → 100"), "Preview capped camp healing")
		if await _retry(profile, true, tag + "-camp"):
			_check(profile.watch.best == wave and profile.watch.extracted == previous_exit, "Camp is not extraction")
		await _tap(panel.start)
		_check(run.health.current_health == 100 and run.watch.wave == wave + 1, "Continue heals once")
		run.watch.wave = wave + 3
		run.watch.pending.clear()
		run.watch.after_combat(run)
		await _screen(tag + "-full")
		_check(panel.brief.text.contains(Lang.t("生命已满")), "No promised healing at full HP")
		profile.blocked = true
		await _tap(panel.cancel)
		_check(profile.watch.extracted == previous_exit and app.overlay_title.text == Lang.t("安全撤离"),
			"Safe exit remains distinct from saving")
		if await _retry(profile, false, tag + "-exit"):
			_check(profile.watch.extracted == wave + 3, "Correct exit wave after retry")
		await _tap(app.overlay_return)
		if tag == "zh":
			app._switch_language()
			await scene_changed
	OS.delay_msec(160)
	print("Watch recovery finished with %d failure(s)." % failures)
	quit(int(failures > 0))
