extends "res://tests/m9_3_smoke.gd"
## Return visits use isolated local records and never replace a solo checkpoint.

func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var book = app.book
	app.select_difficulty(Config.EASY)
	_click_button(app.entrance.actions.stamps)
	await process_frame
	if not _check(book.visible and book.cards.size() == Profile.STAMPS.size() and book.title.text.contains("0 / %d" % Profile.STAMPS.size()), "Open clean stamp book"):
		quit(1)
		return
	_check(root.get_visible_rect().encloses(book.start.get_global_rect()), "Stamp buttons fit")
	_click_button(book.cards[7])
	_check(book.start.disabled, "Cannot skip the expedition gate")
	_click_button(book.cards[2])
	await process_frame
	_click_button(book.start)
	await process_frame
	var run := app.active_run as Run
	if not _check(run != null and run.mine != null and not run.simple_mode, "Book launches a Normal map"):
		quit(1)
		return
	run.elapsed_ticks = 1800
	run._finish(Run.Outcome.WON)
	_check(app._profile.stamps.get("mine") == 30000, "First clear persisted in milliseconds")
	app._return_to_menu()
	await process_frame
	_check(app.selected_difficulty() == Config.EASY, "Easy setting unchanged after a visit")
	_click_button(app.entrance.actions.trial)
	await process_frame
	_check(app.active_run.simple_mode and app.active_run.progression.equipped_spells() == [Config.FIRE], "One small fireball remains")
	app.active_run._finish(Run.Outcome.WON)
	app._return_to_menu()
	await process_frame
	_check(app._profile.stamps.size() == 1, "Trial gives no stamp")
	_click_button(app.entrance.actions.stamps)
	await process_frame
	_click_button(book.cards[5])
	_click_button(book.start)
	await process_frame
	_check(app.challenge_picker.visible, "Lone Lamp opens the validated contract")
	app._start_challenge(&"hail")
	app.active_run._finish(Run.Outcome.WON)
	app._return_to_menu()
	await process_frame
	var profile: Profile = app._profile
	_check(profile.stamps.has("lone_lamp") and profile.stamps.size() == 2, "Contract separate from normal mine")
	_check(profile.award("mine", 3600).is_empty() and profile.stamps.mine == 30000, "Slower clear cannot replace record")
	_check(profile.award("mine", 1200).contains("刷新") and profile.stamps.mine == 20000, "Faster clear updates best")
	_check(profile.award("unknown", 600).is_empty(), "Unknown stamps rejected")
	var file := FileAccess.open(app.profile_path, FileAccess.WRITE)
	file.store_string("truncated")
	file.close()
	var recovered := Profile.new(app.profile_path)
	_check(recovered.stamps == profile.stamps and recovered.selected_difficulty == Config.EASY, "Backup restores stamps and preference")
	_click_button(app.entrance.actions.stamps)
	await process_frame
	_click_button(book.cards[7])
	_click_button(book.start)
	await process_frame
	_check(app.itinerary.mode == "route" and app.itinerary.selected == 1, "Book suggests the ferry route")
	app.itinerary.confirm.pressed.emit()
	await process_frame
	app.active_run._finish(Run.Outcome.WON)
	app.itinerary.cancel.pressed.emit()
	await process_frame
	_click_button(app.entrance.actions.stamps)
	await process_frame
	_click_button(book.cards[6])
	_click_button(book.start)
	await process_frame
	_check(app.itinerary.mode == "claim" and app.expedition.data.route == "ferry" and not profile.stamps.has("ferry"),
		"Existing camp takes priority and short legs give no full map stamp")
	app.expedition.clear()
	print("M9.4 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)
