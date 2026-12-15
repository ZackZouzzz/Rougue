extends SceneTree
## Desktop keyboard, focus restoration and cleanup across repeated menu visits.
var profile := "user://nav-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = false)
	_check_menu.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error("FAIL | " + what)
		failures += 1


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _check_menu() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var menu = app.entrance
	_check(menu.main.has_focus(), "Primary action initially focused")
	await _key(KEY_DOWN)
	_check(menu.alt.has_focus(), "Journey via keyboard")
	await _key(KEY_DOWN)
	_check(menu.actions.maps.has_focus(), "Map selection via keyboard")
	await _key(KEY_ENTER)
	_check(menu.page == "maps" and menu.actions.wasteland.has_focus(), "First map focused")
	await _key(KEY_RIGHT)
	_check(menu.actions.ferry.has_focus(), "Select Ferry")
	await _key(KEY_ESCAPE)
	_check(menu.page == "home" and menu.actions.maps.has_focus(), "Back focuses Choose map")
	for page in ["maps", "trials", "gear", "training", "options"]:
		menu.actions[page].grab_focus()
		await _key(KEY_ENTER)
		_check(menu.page == page and menu.first[page].has_focus(), "Primary focus " + page)
		await _key(KEY_ESCAPE)
		_check(menu.page == "home" and menu.actions[page].has_focus(), "Restore focus " + page)
	var baseline := 0
	for i in 18:
		menu.actions.maps.pressed.emit()
		menu.actions[menu.LEVELS[i % menu.LEVELS.size()]].pressed.emit()
		await process_frame
		var run_ref: WeakRef = weakref(app.active_run)
		_check(not paused and app.active_run != null and not menu.is_visible_in_tree(), "Start map")
		await _key(KEY_ESCAPE)
		_check(paused and app.resume_button.has_focus(), "Pause with keyboard")
		app.overlay_return.pressed.emit()
		for frame in 3:
			await process_frame
		_check(run_ref.get_ref() == null and app.active_run == null and app.run_container.get_child_count() == 0, "Release run " + str(i))
		_check(not paused and menu.main.has_focus(), "Restore home focus")
		if i == 5:
			baseline = get_node_count()
		elif i % 6 == 5:
			_check(get_node_count() == baseline, "No menu node growth after " + str(i + 1) + " starts")
	OS.delay_msec(160)
	print("Keyboard and 18 starts finished with %d failure(s)." % failures)
	quit(int(failures > 0))
