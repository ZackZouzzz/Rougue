extends SceneTree
var path := "user://test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0
var mobile := OS.get_environment("ROUGUE_SOLO_DESKTOP") != "1"
var han := RegEx.create_from_string("[一-龥]")
const Prefs = preload("res://game/ui/local_preferences.gd")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = path
			node._use_touch = mobile)
	check.call_deferred()


func expect(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		push_error(msg)


func screen(tag: String) -> void:
	for i in 3:
		await process_frame
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))
	var e = current_scene.entrance
	for node in e.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree() or not (node is Button or node is Label):
			continue
		expect(root.get_visible_rect().encloses(node.get_global_rect()), "Off-screen: " + tag + "/" + node.name)
		if node is Label and current_scene.Lang.english:
			expect(not han.search(node.text), "Untranslated: " + node.text)
		if node is Button:
			expect(node.size.y >= 44, "Touch target: " + node.name)
	if not mobile:
		return
	var size := root.get_visible_rect().size
	for left in [0.0, 68.0]:
		var safe := Rect2(left, 10.0, size.x - 68.0, size.y - 36.0)
		e._place_pages(safe)
		for node in e.find_children("*", "Control", true, false):
			if node.is_visible_in_tree() and (node is Button or node is Label):
				expect(safe.encloses(node.get_global_rect()), "Unsafe: " + tag + "/" + node.name)
	e._layout()


func click(b: Button) -> void:
	await process_frame
	expect(b.is_visible_in_tree(), "Missing " + b.name)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = b.get_global_rect().get_center()
		event.global_position = event.position
		root.push_input(event, true)
	await process_frame


func check_first_clear(app: Node, tag: String) -> void:
	app.active_run.objective.lit_count = 1
	app.active_run._finish(app.Run.Outcome.WON)
	await screen(tag)
	for b in [app.gear_return, app.chapter_return, app.overlay_return]:
		expect(b.is_visible_in_tree() and root.get_visible_rect().encloses(b.get_global_rect()), "Victory button " + b.name)
	await click(app.gear_return)
	await screen(tag + "-gear")
	expect(app.selected_difficulty() == app.Config.EASY and app.entrance.page == "gear", "Keep Easy on gear jump")
	await click(app.entrance.actions.back_gear)


func check() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var e = app.entrance
	await screen("home")
	if mobile:
		await click(e.actions.options)
		app._mobile_back()
		expect(e.page == "home", "System back to home")
	await click(e.main)
	expect(app.active_run != null and app.active_run.simple_mode and app.active_run.setup.level_id == app.RunSetup.TRIAL, "Trial")
	if mobile:
		var run = app.active_run
		await physics_frame
		app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		var before: int = run.elapsed_ticks
		for frame in 5:
			await physics_frame
		expect(paused and run.elapsed_ticks == before and app.resume_button.is_visible_in_tree(), "Mobile background pauses combat")
		app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		expect(paused, "Resume requires confirmation")
		app._mobile_back()
		expect(not paused, "Mobile back resumes from pause")
		app._mobile_back()
		expect(paused, "Mobile back pauses combat")
		app._resume()
		run.progression.grant_experience(3)
		for frame in 3:
			await physics_frame
		var offer: int = run.progression.offer_id
		var cards: Array = run.progression.offer_options.duplicate()
		app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		expect(offer > 0 and app.upgrade_overlay.visible and run.progression.offer_id == offer
			and run.progression.offer_options == cards and paused, "Background during upgrade keeps the same offer")
		app._choose_upgrade(0)
		await process_frame
		expect(not paused, "Upgrade resumes normally after foreground")
	await check_first_clear(app, "victory")
	await click(e.actions.maps)
	await screen("maps")
	for i in 6:
		if i > 0:
			await click(e.actions.maps)
		await click(e.actions[e.LEVELS[i]])
		expect(app.active_run != null and String(app.active_run.level_id) == ["wasteland", "ferry", "mine", "salt", "city", "cavern"][i], "Map " + str(i))
		expect(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP, "Preserve combat aspect")
		var music = app.active_run.get_node("CityMusic" if i == 4 else "MapMusic")
		expect(music.bus == Prefs.MUSIC, "Music bus for " + str(i))
		app._return_to_menu()
	expect(app.cues._voices[0].bus == Prefs.EFFECTS, "Sound effect bus")
	await click(e.actions.trials)
	await click(e.actions.stamps)
	expect(app.book.visible, "Stamp book")
	app.book.back.emit()
	expect(e.page == "trials", "Stamp book returns to trials")
	await click(e.actions.lone)
	expect(app.challenge_picker.visible, "Lone Lamp")
	app._close_challenge()
	await click(e.actions.back_trials)
	await click(e.actions.trials)
	await screen("trials")
	await click(e.actions.watch)
	expect(app.watch_panel.visible, "Watch")
	app.watch_panel.cancel.pressed.emit()
	await click(e.actions.back_trials)
	await click(e.actions.training)
	await screen("training")
	await click(e.actions.practice)
	expect(app.active_run.practice, "Practice")
	app._return_to_menu()
	await click(e.actions.training)
	app.echo_button.get_popup().id_pressed.emit(app.echo_button.get_popup().get_item_id(1))
	expect(app.active_run.setup.echo_trial, "Echo trial")
	app._return_to_menu()
	await click(e.actions.gear)
	await screen("easy")
	app.difficulty_menu.item_selected.emit(1)
	app.charm_menu.item_selected.emit(1)
	await screen("loadout")
	await click(e.actions.back_gear)
	await screen("normal")
	await click(e.actions.journey)
	expect(app.chapters.visible, "Chapter picker")
	app.chapters.back.emit()
	await click(e.actions.codex)
	expect(app.codex_panel.visible, "Codex")
	app.codex_panel.close()
	app._profile.settle("wasteland", app.Config.NORMAL, true, 6000, {})
	app._profile.unlock_expedition()
	app._set_view(app.View.MENU)
	await screen("returning")
	await click(e.main)
	expect(app.chapters.visible, "Return to chapters")
	app.chapters.back.emit()
	await click(e.actions.options)
	e.volume_menus[Prefs.MUSIC].item_selected.emit(4)
	e.volume_menus[Prefs.EFFECTS].item_selected.emit(2)
	await screen("options")
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	e = app.entrance
	await screen("english")
	expect(app.charm_menu.selected == 1, "Charm retained after language change")
	expect(AudioServer.is_bus_mute(AudioServer.get_bus_index(Prefs.MUSIC)), "Music mute persists")
	var effects := AudioServer.get_bus_index(Prefs.EFFECTS)
	expect(not AudioServer.is_bus_mute(effects) and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(effects)), 0.5), "Independent effect gain")
	app.select_difficulty(app.Config.EASY)
	await click(e.alt)
	await check_first_clear(app, "en-victory")
	app.select_difficulty(app.Config.NORMAL)
	await click(e.actions.options)
	await screen("english-options")
	await click(e.actions.back_options)
	await click(e.actions.gear)
	await screen("english-gear")
	await click(e.actions.back_gear)
	await click(e.actions.trials)
	await screen("english-trials")
	await click(e.actions.back_trials)
	await click(e.actions.maps)
	await screen("english-maps")
	expect(e.map_notes[0].text == "Best  01:40.00", "Best clear and time")
	expect(e.map_notes[1].text.contains("Lightning Rod"), "Chapter rewards preview")
	await click(e.actions.back_maps)
	await click(e.actions.training)
	await screen("english-training")
	await click(e.actions.tide)
	expect(app.active_run.tide_trial, "Tide")
	app._return_to_menu()
	await click(e.actions.trials)
	await click(e.actions.trip)
	expect(app.itinerary.mode == "route", "Trip routes")
	app.itinerary.cards[0].pressed.emit()
	app.itinerary.confirm.pressed.emit()
	await process_frame
	app.active_run.elapsed_ticks = 3600
	app.active_run._finish(app.Run.Outcome.WON)
	await process_frame
	expect(app.itinerary.mode == "claim", "Camp earned")
	app._close_itinerary()
	await screen("saved")
	expect(e.main.text == "Resume Trip" and e.trip_summary.text.contains("Salt Flats"), "Resume CTA")
	await click(e.main)
	expect(app.itinerary.mode == "claim", "Camp resumed")
	app._close_itinerary()
	await click(e.actions.training)
	await click(e.actions.trial)
	expect(app.active_run.setup.level_id == app.RunSetup.TRIAL, "Three minute while saved")
	app._return_to_menu()
	await process_frame
	var file: String = app.expedition.path
	var backup_hash := FileAccess.get_sha256(file + ".bak")
	var broken := FileAccess.open(file, FileAccess.WRITE)
	broken.store_string("damaged")
	broken.close()
	e.open("home")
	expect(e.primary_action == "trip" and FileAccess.get_file_as_string(file) == "damaged", "Backup preview does not change original")
	await click(e.main)
	expect(app.expedition.recovered and FileAccess.get_sha256(file) == backup_hash, "Explicit resume recovers backup")
	app._close_itinerary()
	for target in [file, file + ".bak"]:
		broken = FileAccess.open(target, FileAccess.WRITE)
		broken.store_string("damaged")
		broken.close()
	e.open("home")
	expect(e.primary_action == "chapters" and e.checkpoint.has("error"), "Broken saves do not take over the home screen")
	await click(e.actions.trials)
	await click(e.actions.trip)
	expect(app.itinerary.mode == "message" and FileAccess.get_file_as_string(file) == "damaged", "Damaged file left intact")
	app._close_itinerary()
	OS.delay_msec(150)
	print("Entrance smoke finished with %d failure(s)." % failures)
	quit(failures)
