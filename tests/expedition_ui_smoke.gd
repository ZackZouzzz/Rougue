extends SceneTree
## Controlled outcomes on a disposable solo profile, real camp UI and touch events.
const Profile = preload("res://game/progression/player_profile.gd")
const Run = preload("res://game/run/run.gd")
const Lang = Profile.Lang
var profile_path := "user://camp-ui-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0
var panels := 0
var app: Node


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile_path
			node._use_touch = true)
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _settle() -> void:
	for i in 4:
		await process_frame


func _tap(button: Button) -> void:
	await _settle()
	_check(button.is_visible_in_tree() and not button.disabled, "Inactive button " + button.text)
	for down in [true, false]:
		_touch(button, down, 1)
	await _settle()


func _touch(button: Button, down: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.position = button.get_global_rect().get_center()
	event.index = finger
	event.pressed = down
	root.push_input(event, true)


func _screen(tag: String) -> void:
	await _settle()
	panels += 1
	var picker := app.itinerary as Control
	_check(not app.arrival_title.visible, "Opening title overlaps camp " + tag)
	var bounds := root.get_visible_rect()
	for c: Control in picker.find_children("*", "Control", true, false):
		if c.is_visible_in_tree() and (c is Label or c is Button):
			_check(bounds.encloses(c.get_global_rect()), "Outside viewport " + tag + " " + c.text)
	for card: Button in app.itinerary.cards:
		if not card.is_visible_in_tree():
			continue
		var inside := card.get_global_rect().grow(-5.0)
		for label: Label in card.find_children("*", "Label", true, false):
			_check(inside.encloses(label.get_global_rect()), "Card overflow " + tag + " " + label.text)
			_check(label.get_visible_line_count() >= label.get_line_count(), "Clipped text " + tag + " " + label.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _finish_leg() -> void:
	var run := app.active_run as Run
	run.elapsed_ticks = 3600
	run._finish(Run.Outcome.WON)
	await _settle()


func _supply_text(card: Button) -> String:
	var pieces := PackedStringArray()
	for label: Label in card.find_children("*", "Label", true, false):
		pieces.append(label.text)
	return " ".join(pieces)


func _check_heal(card: Button, hp: int, cap: int, tag: String) -> void:
	var text := _supply_text(card)
	var amount := mini(100 - hp, cap)
	if amount == 0:
		_check(text.contains(Lang.t("生命已满")) and not text.contains(str(cap)),
			"Full HP has no promised healing " + tag)
	else:
		var gain := ("Heal %d HP" if Lang.english else "恢复 %d 生命") % amount
		_check(text.contains(gain) and text.contains("%d → %d" % [hp, hp + amount]),
			"Preview actual gain %d at %d HP %s" % [amount, hp, tag])


func _stamp_back(tag: String) -> void:
	await _tap(app.entrance.actions.trials)
	await _tap(app.entrance.actions.stamps)
	var book = app.book
	for index in [5, 7]:
		await _tap(book.cards[index])
		await _tap(book.start)
		if index == 5:
			_check(app.challenge_picker.visible, "Open Lone Lamp from stamp book")
			await _tap(app.challenge_picker.cancel)
		else:
			_check(app.itinerary.mode == "route" and app.itinerary.selected == 1, "Ferry route selected")
			app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await _settle()
		_check(book.visible and book.selected == index and book.cards[index].has_focus(),
			"Back to selected stamp %s %d" % [tag, index])
		if not book.visible:
			app._open_stamps()
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _settle()
	_check(app.entrance.page == "trials", "Stamp book back to trials")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _settle()


func _route(tag: String, route: int, hero: int, stock: bool) -> void:
	var picker = app.itinerary
	app._open_expedition()
	picker.routes(app._profile, 3931456721, Profile.Config.NORMAL,
		Profile.Heroes.initial_heroes()[hero], Profile.Config.VOLT)
	await _tap(picker.cards[route])
	await _screen(tag + "-start")
	await _tap(picker.confirm)
	var first_hp := 92 if hero == 1 else (100 if stock else 58)
	app.active_run.health.current_health = first_hp
	await _finish_leg()
	_check_heal(picker.cards[2], first_hp, 15, tag)
	await _screen(tag + "-first")
	await _tap(picker.cards[2 if stock else 0])
	await _tap(picker.confirm)
	_check(picker.mode == "ready", "First reward " + tag)
	await _tap(picker.confirm)
	_check(app.active_run.health.current_health == (100 if stock else first_hp), "First heal applied once")
	var final_hp := 90 if hero == 1 else (100 if stock else 58)
	app.active_run.health.current_health = final_hp
	await _finish_leg()
	_check(picker.cards.size() == (4 if stock else 3), "Final reward count " + tag)
	_check_heal(picker.cards[0], final_hp, 25, tag)
	_check(picker.confirm.text.ends_with(picker.cards[0].accessibility_name), "Confirm matches heal preview")
	await _screen(tag + "-final")
	await _tap(picker.cancel)
	_check(app.entrance.primary_action == "trip", "Saved camp on home " + tag)
	if not stock:
		await _tap(app.entrance.actions.trials)
		await _tap(app.entrance.actions.stamps)
		await _tap(app.book.cards[7])
		await _tap(app.book.start)
		_check(picker.mode == "claim" and app.expedition.data.route == "mine", "Saved route beats stamp suggestion")
		await _tap(picker.cancel)
		_check(app.book.visible and app.book.selected == 7, "Save and exit to stamp book")
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _settle()
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _settle()
	await _tap(app.entrance.main)
	_check(picker.mode == "claim" and app.expedition.data.claims.size() == 1, "Resume pending camp " + tag)
	_check_heal(picker.cards[0], final_hp, 25, tag + "-restored")
	await _tap(picker.cards[1])
	_check(picker.confirm.text.ends_with(picker.cards[1].accessibility_name), "Confirm names target charm")
	var last := int(picker.cards.size()) - 1
	_touch(picker.confirm, true, 2)
	await _tap(picker.cards[last])
	_touch(picker.confirm, false, 2)
	_check(picker.mode == "claim", "Changing rewards requires a new confirmation")
	_check(picker.confirm.text.ends_with(picker.cards[last].accessibility_name), "Confirm names target branch")
	if picker.mode != "claim":
		app._return_to_menu()
		return
	var expected: String = app.expedition.data.candidates[last]
	var before := FileAccess.get_sha256(app.expedition.path)
	_touch(picker.confirm, true, 2)
	await _tap(picker.reset)
	_touch(picker.confirm, false, 2)
	_check(picker.visible and FileAccess.get_sha256(app.expedition.path) == before,
		"Old confirmation never abandons a trip")
	if not picker.visible:
		return
	_check(picker.mode == "abandon", "Ask before abandoning " + tag)
	_touch(picker.confirm, true, 2)
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_touch(picker.confirm, false, 2)
	_check(picker.visible and FileAccess.get_sha256(app.expedition.path) == before, "Background preserves trip")
	if not picker.visible:
		return
	if stock:
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _settle()
	else:
		await _tap(picker.cancel)
	_check(picker.mode == "claim" and picker.selected == last, "Keep highlighted reward after cancel " + tag)
	_check(before == FileAccess.get_sha256(app.expedition.path), "Cancel leaves checkpoint intact " + tag)
	if not stock:
		# Exercise rollback on an unwritable destination without touching the real fixture.
		var original: String = app.expedition.path
		app.expedition.path = original + "-absent/failed.json"
		await _tap(picker.confirm)
		app.expedition.path = original
		_check(picker.mode == "claim" and picker.selected == last and app.expedition.data.claims.size() == 1
			and not app.expedition.error.is_empty() and before == FileAccess.get_sha256(original),
			"Failed save keeps the same reward available for retry")
	await _tap(picker.confirm)
	_check(picker.mode == "ready" and app.expedition.data.claims.back() == expected, "Confirm original choice " + tag)
	await _screen(tag + "-ready")
	await _tap(picker.cancel)
	await _tap(app.entrance.main)
	_check(picker.mode == "ready" and app.expedition.data.claims.size() == 2, "Exactly two rewards " + tag)
	await _tap(picker.confirm)
	_check(app.active_run != null and app.active_run.city != null, "Resume in Night City " + tag)
	app.active_run._finish(Run.Outcome.DEFEATED)
	app._return_to_menu()
	await _settle()


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	app = current_scene
	app._profile.unlock_expedition()
	for lang in ["zh", "en"]:
		if lang == "en":
			app._switch_language()
			await scene_changed
			app = current_scene
		await _stamp_back(lang)
		await _route(lang + "-fire", 1, 0, true)
		await _route(lang + "-ice", 0, 1, true)
		await _route(lang + "-switch", 0, 0, false)
	OS.delay_msec(160)
	print("Expedition UI %d panels finished with %d failure(s)." % [panels, failures])
	quit(int(failures > 0))
