extends "res://tests/m12_2_smoke.gd"
## Synthetic outcomes, real stamp controls, difficulty selection, retries and local records.
const Chapters = C.Chapters
var app: Node
var launches := 0


func _touch(button: Button, down: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.pressed = down
	event.position = button.get_global_rect().get_center()
	root.push_input(event, true)


func _tap(button: Button) -> void:
	await process_frame
	await process_frame
	_check(button.is_visible_in_tree() and not button.disabled, "Tap " + button.text)
	_touch(button, true, 1)
	_touch(button, false, 1)
	await process_frame
	await process_frame


func _card(key: String) -> Button:
	return app.book.cards[Profile.STAMPS.keys().find(key)]


func _finish(outcome: Run.Outcome, ticks: int) -> void:
	var run := app.active_run as Run
	run.elapsed_ticks = ticks
	run._finish(outcome)
	await process_frame


func _return_to_contract(key: String, difficulty: StringName) -> void:
	var link := app.overlay.find_child("ContractReturn", true, false) as Button
	if link and link.is_visible_in_tree():
		await _tap(link)
	else:
		_check(false, "Missing results link to " + key)
		app._return_to_menu()
		app._open_stamps()
		await _tap(_card(key))
		for i in 2:
			if app.book.contract_difficulty != difficulty:
				await _tap(app.book.difficulty_button)
	_check(app.active_run == null and app.book.visible and _card(key).has_focus()
		and app.book.contract_difficulty == difficulty, "Return to the same contract and difficulty")


func _unlock(key: String, tag: String) -> void:
	var level: String = S.CONTRACTS[key]
	app._open_stamps()
	await _tap(_card(key))
	_check(app.book.start.disabled, "Cannot bypass contract gate")
	if key == S.REVERSE:
		await _screen(app.book, tag + "-locked")
	var locate := app.book.find_child("ShowMap", true, false) as Button
	if locate and locate.is_visible_in_tree():
		await _tap(locate)
	else:
		_check(false, "Missing map link for " + key)
		await _tap(_card(level))
	_check(_card(level).has_focus() and not app.book.start.disabled and app.active_run == null,
		"Review the original map before starting")
	await _tap(app.book.start)
	var run := app.active_run as Run
	_check(run.level_id == level and run.setup.contract.is_empty() and run.setup.difficulty_id == C.NORMAL,
		"Normal map from easy menu " + level)
	await _finish(Run.Outcome.WON, 5700)
	_check(app.chapter_return.visible and app._profile.can_contract(key)
		and Chapters.card_for(level) in Chapters.pool(app._profile.stamps), "Original clear unlocks both paths")
	if key == S.VIGIL:
		await _screen(app.overlay, tag + "-unlock")
	await _return_to_contract(key, C.NORMAL)


func _cycle(key: String, tag: String) -> void:
	var book = app.book
	# A held launch must not start a different difficulty after another finger changes it.
	_touch(book.start, true, 2)
	await _tap(book.difficulty_button)
	_touch(book.start, false, 2)
	if app.active_run != null:
		_check(false, "A stale press launched the new difficulty " + key)
		app._return_to_menu()
		app._open_stamps()
		await _tap(_card(key))
		await _tap(book.difficulty_button)
	for difficulty in [C.HARD, C.NIGHTMARE, C.NORMAL]:
		var before: Dictionary = app._profile._data().duplicate(true)
		if key == S.BANKS and difficulty == C.NIGHTMARE:
			await _screen(book, tag + "-unlocked")
		await _tap(book.start)
		var run := app.active_run as Run
		launches += 1
		var seed_before := run.run_seed
		_check(run.setup.contract == key and run.setup.difficulty_id == difficulty
			and run.beacon_ember == null, "Exact contract rules " + key)
		await _finish(Run.Outcome.TIMED_OUT if difficulty == C.NORMAL else Run.Outcome.DEFEATED, 3000)
		_check(before == app._profile._data() and not app.chapter_return.visible, "No reward on defeat or timeout")
		await _tap(app.retry_button)
		await _tap(app.confirm_retry_button)
		run = app.active_run
		_check(run.setup.contract == key and run.setup.difficulty_id == difficulty and run.run_seed == seed_before
			and run.setup.is_rechallenge, "Contract replay preserves difficulty and seed")
		await _finish(Run.Outcome.WON, 3409 if difficulty == C.HARD else 3600)
		var after := Profile.new(path)._data()
		_check(after.stamps.get(key) == 56817 and app.overlay_summary.text.contains("56.82"),
			"Best across three difficulties")
		after.stamps.erase(key)
		before.stamps.erase(key)
		_check(after == before and not app.chapter_return.visible, "Only the contract record changed")
		if key == S.BANKS and difficulty == C.HARD:
			await _screen(app.overlay, tag + "-result")
		await _return_to_contract(key, difficulty)
		_check(_card(key).text.contains("00:56.82"), "Stamp and result agree on rounding")
		await _tap(book.difficulty_button)
	await _tap(_card(String(S.CONTRACTS[key])))
	_check(book.start.text.contains(Lang.t(C.DIFFICULTY_NAMES[C.NORMAL])), "Map preview uses original difficulty")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(app.selected_difficulty() == C.EASY, "Contract difficulty stays local")


func _verify() -> void:
	for tag in ["zh", "en"]:
		if tag == "en":
			path = path.get_basename() + "-en.json"
			_check(Lang.switch_language(path) == OK, "Separate English fixture")
		change_scene_to_file("res://game/app/app.tscn")
		await scene_changed
		app = current_scene
		for key in S.CONTRACTS:
			await _unlock(key, tag)
			await _cycle(key, tag)
		app._start_local(S.TRIAL)
		_check(app.active_run.simple_mode and app.active_run.time_limit_seconds == 180
			and app.active_run.progression.equipped_spells() == [C.FIRE], "Easy trial unchanged")
		app._return_to_menu()
		await process_frame
	OS.delay_msec(150)
	print("Contract paths %d launches finished with %d failure(s)." % [launches, failures])
	quit(int(failures > 0))
