extends SceneTree
## Test real GUI taps across changing offers. The layout sweep below only previews cards.
const Setup = preload("res://game/run/run_setup.gd")
const Run = preload("res://game/run/run.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const Config = Progress.Config
const Skills = Config.Skills
var profile := "user://upgrade-touch-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var app: Node
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true)
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _wait() -> void:
	for i in 4:
		await process_frame


func _shot(tag: String) -> void:
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _touch(index: int, point: Vector2, down: bool, cancel := false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.index = index
	event.pressed = down
	event.canceled = cancel
	root.push_input(event, true)


func _tap(control: Control, index := 1) -> void:
	var point := control.get_global_rect().get_center()
	_touch(index, point, true)
	_touch(index, point, false)
	await _wait()


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)


func _start() -> Run:
	var pick := Setup.player_pick(Setup.Heroes.LAMPLIGHTER, Config.ICE)
	app._start_run(Setup.new(Setup.WASTELAND, 9413, {1: pick}, Config.NORMAL))
	await _wait()
	return app.active_run


func _battle_focus() -> void:
	var run := await _start()
	var stick: Vector2 = app.touch_controls._move_center() + Vector2.RIGHT * 57
	_touch(0, stick, true)
	await _wait()
	var tick := run.elapsed_ticks
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _wait()
	_check(paused and app.resume_button.is_visible_in_tree() and run.elapsed_ticks == tick,
		"Battle stays paused on return")
	await _tap(app.resume_button)
	_drag(0, stick)
	_check(not paused and run.touch_movement.is_zero_approx(), "Old drag cannot restart movement")
	_touch(0, stick, false)
	app._return_to_menu()
	await _wait()


func _interrupt(tag: String, kind: String) -> void:
	var run := await _start()
	var p := run.progression
	var stick: Vector2 = app.touch_controls._move_center() + Vector2.RIGHT * 57
	_touch(0, stick, true)
	run.progression.grant_experience(15)
	await _wait()
	var tick := run.elapsed_ticks
	var offer := p.offer_id
	var point: Vector2 = app.upgrade_cards[2].get_global_rect().get_center()
	if kind == "reroll_pending":
		point = app.fire_panel.refresh.get_global_rect().get_center()
	_check(paused and offer > 0 and run.touch_movement.is_zero_approx(), "Paused on offer")
	_touch(2, point, true)
	match kind:
		"background":
			app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			app.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			app.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
			app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		"next", "reroll_pending", "overlap":
			await _tap(app.upgrade_cards[0])
			_check(p.level == 2 and p.offer_id != offer, "First finger to release takes one card")
		"reroll", "drag":
			if kind == "drag":
				_drag(2, Vector2(10, 10))
			await _tap(app.fire_panel.refresh)
			_check(p.rerolls == 1, "Reroll applied")
			if kind == "drag":
				_drag(2, point)
		"track":
			await _tap(app.fire_panel.fusion_tab)
			await _tap(app.fire_panel.guide_buttons[&"fusion_mist"])
			_check(p.tracked_recipe == &"fusion_mist", "Pinned Steam Veil")
		"pause":
			app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await _wait()
			await _tap(app.resume_button)
			_check(app.upgrade_overlay.visible and p.offer_id == offer, "Resume the pending offer")
		"cancel":
			pass
	var expected := p.offer_id
	var rerolls := p.rerolls
	var cards := p.offer_options.duplicate()
	if kind == "overlap":
		_touch(3, point, true)
	_touch(2, point, false, kind == "cancel")
	await _wait()
	var expected_level := 2 if kind in ["next", "reroll_pending", "overlap"] else 1
	_check(p.level == expected_level and p.offer_id == expected and cards == p.offer_options and p.rerolls == rerolls,
		tag + " stale release changed the offer after " + kind)
	if kind == "overlap":
		_touch(3, point, false)
		await _wait()
		_check(p.level == 3, "Fresh finger can choose the same slot")
	_check(paused and tick == run.elapsed_ticks, "Battle frozen during overflow")
	_drag(0, app.touch_controls._move_center() + Vector2.DOWN * 57)
	for i in 3:
		if p.offer_id == 0:
			break
		await _tap(app.upgrade_cards[0])
	_check(not paused and p.level == 4 and p.experience == 0, tag + " complete all three offers")
	var direction := Vector2.ZERO if kind in ["background", "pause"] else Vector2.DOWN
	_check(run.touch_movement.is_equal_approx(direction), tag + " wrong stick after " + kind)
	_touch(0, stick, false)
	_touch(0, stick, true)
	_check(run.touch_movement == Vector2.RIGHT, "Fresh touch after interruption")
	_touch(0, stick, false)
	app._return_to_menu()
	await _wait()


func _bounds(tag: String) -> void:
	var panel := app.get_node("UI/UpgradeOverlay/Center/Panel") as Control
	var tree := app.fire_panel as Control
	var bounds := root.get_visible_rect().grow(1)
	_check(not app.run_hud.visible, "Battle labels hidden behind the tree")
	_check(bounds.encloses(panel.get_global_rect()) and bounds.encloses(tree.get_global_rect())
		and not panel.get_global_rect().intersects(tree.get_global_rect()), "Panels outside " + tag)
	for node: Control in app.upgrade_overlay.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button):
			_check(bounds.encloses(node.get_global_rect()), "Outside " + tag + " " + node.text)
			if node is Label:
				_check(node.get_line_count() <= node.get_visible_line_count(), "Clipped " + tag + " " + node.text)


func _layout(tag: String) -> void:
	var run := await _start()
	var p := run.progression
	p.grant_experience(3)
	await _wait()
	await _shot(tag + "-start")
	await _tap(app.fire_panel.fusion_tab)
	await _shot(tag + "-track")
	var all := Config.upgrade_ids()
	all.append_array(Progress.GENERIC_OPTIONS)
	all.append_array(Config.Chapters.CARDS.keys())
	all.append_array(Config.Chapters.Codex.CARDS.keys())
	for key in Skills.TREES:
		all.append_array(Skills.TREES[key])
		app.fire_panel.select_tree(key)
		for id in Skills.TREES[key]:
			app.fire_panel._preview(id)
			await _wait()
			_bounds(tag + "-" + id)
	for recipe in Skills.Fusion.RECIPES:
		all.append(recipe)
		all.append(Skills.Fusion.RECIPES[recipe].legend)
	for i in range(0, all.size(), 3):
		for j in 3:
			p.offer_options[j] = all[(i+j) % all.size()]
		app._show_upgrade()
		await _wait()
		_bounds(tag + "-cards-" + str(i))
	p.upgrade_stacks[&"fusion_mist"] = 1
	p.upgrade_stacks[&"fusion_crystal"] = 1
	app.fire_panel.display(p)
	app.fire_panel.show_recipes()
	await _wait()
	_bounds(tag + "-recipes")
	print(tag, " card texts ", all.size(), ", skill previews 44, two learned recipes")
	app._return_to_menu()
	await _wait()


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	for tag in ["zh", "en"]:
		app = current_scene
		await _battle_focus()
		for kind in ["next", "reroll", "cancel", "background", "drag", "reroll_pending", "track", "pause", "overlap"]:
			await _interrupt(tag, kind)
		await _layout(tag)
		if tag == "zh":
			app._switch_language()
			await scene_changed
	OS.delay_msec(150)
	print("Upgrade touch smoke finished with %d failure(s)." % failures)
	quit(int(failures > 0))
