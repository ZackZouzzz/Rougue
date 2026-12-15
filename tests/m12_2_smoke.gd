extends SceneTree
## Controlled clocks and outcomes, isolated from the real save.
const Profile = preload("res://game/progression/player_profile.gd")
const S = Profile.Setup
const C = S.Config
const Run = preload("res://game/run/run.gd")
const Lang = Profile.Lang
const Salt = Run.SaltArena
var failures := 0
var path := "user://contracts-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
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
			if Lang.english and node != current_scene.language_button:
				_check(not RegEx.create_from_string("[一-龥]").search(node.text), "English " + node.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _tide(run: Run, reverse: bool) -> void:
	var salt := run.salt
	var obj := run.objective
	for start in 3:
		salt.start_tick = -1
		salt._start_tide(Vector3.ZERO, start + 1)
		var normal := Salt.SOUTH if start == Salt.SOUTH else Salt.NORTH
		var side := Salt.NORTH + Salt.SOUTH - normal if reverse else normal
		_check(salt.side == side and salt.demonstration == (start == Salt.WEST), "First side for %d" % start)
		var warning := salt.start_tick + (7 * 60 if start == Salt.WEST else 0) + 8 * 60
		salt.advance(warning)
		_check(salt.phase == Salt.Phase.WARNING and salt.ticks_left == 180, "Three-second warning")
		var station := obj.stations[side]
		obj.advance(station.position, true)
		var banked := station.charged_ticks
		salt.advance(warning + 180)
		obj.advance(station.position, false)
		_check(station.submerged and station.charged_ticks == banked and not salt.threatens(Vector3.ZERO), "Flood pauses charge")
		salt.advance(warning + 420)
		obj.advance(station.position, false)
		_check(salt.side != side and not station.submerged and station.charged_ticks == banked + 1, "Ebb resumes")
		obj.advance(station.position, true)


func _light(run: Run, index: int) -> void:
	var obj := run.objective
	var altar := obj.stations[index]
	altar.charged_ticks = obj.required_ticks() - 1
	obj.advance(altar.position, true)
	_check(altar.lit, "Lit %d" % index)
	obj.advance(altar.position, true)


func _banks(run: Run, first: int) -> void:
	var obj := run.objective
	var end := obj.stations[2]
	_light(run, first)
	_check(end.locked and not run.boss_spawned, "One side keeps terminal locked")
	obj.advance(end.position, true)
	_check(not obj.charging and not end.guards_summoned and end.charged_ticks == 0, "No locked charge or guards")
	obj.advance(end.position, true)
	_light(run, 1 - first)
	_check(not end.locked and run.ferry.tower_cleared and run.ferry.bridge_open, "Both routes open")
	_light(run, 2)
	run._physics_process(1.0 / 60)
	var boss := run.boss
	run._physics_process(1.0 / 60)
	_check(run.boss_spawned and run.boss == boss and run.ferry.beam.shots == 0, "One boss and no tower")


func _shell(run: Run) -> void:
	run.combat.auto_cast = false
	run._director.add_station_guards(Vector3.ZERO, 2)
	var guards := run._director.get_children().filter(func(node): return node.config_id == C.ELITE)
	_check(guards.size() == 1, "One natural guard")
	if guards.size() != 1:
		return
	var guard = guards[0]
	guard.position = run._player.position + Vector3(2.4, 0, 0.3)
	run._physics_process(1.0 / 60)
	var shell = guard.get_node_or_null("VigilShell")
	_check(shell != null and guard.effective_damage(100) == 65, "Orange armor")
	if shell == null:
		return
	var heading: Vector3 = guard.shell_front
	guard.position = run._player.position + heading * 2.5
	shell.advance(guard, shell.next_turn - 1)
	_check(guard.effective_damage(100) == 165, "Teal flank")
	shell.advance(guard, shell.next_turn)
	_check(guard.effective_damage(100) == 65 and guard.shell_front.dot(heading) < -0.99, "Relock after two seconds")


func _legacy() -> void:
	var legacy := path.get_basename() + "-legacy.json"
	var folder := legacy.get_basename() + "-runs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var data := Profile.new(legacy)._data()
	data.erase("stamps")
	var file := FileAccess.open(legacy, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	for mode in ["weekly", "contract", "standard"]:
		var level := "salt" if mode == "weekly" else ("ferry" if mode == "contract" else "mine")
		file = FileAccess.open(folder.path_join(mode + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"mode": mode, "level_id": level, "difficulty_id": "normal",
			"outcome": "WON", "contract": S.BANKS, "elapsed_seconds": 50}))
		file.close()
	var stamps := Profile.new(legacy).stamps
	_check(stamps.size() == 2 and stamps.has(S.BANKS) and stamps.has("mine"), "Separate imported records")


func _verify() -> void:
	_legacy()
	_check(S.new(S.FERRY, 1, {}, C.EASY, &"", S.BANKS).contract.is_empty(), "No easy contract")
	_check(S.new(S.SALT, 1, {}, C.NORMAL, &"", S.BANKS).contract.is_empty(), "Reject mismatched map")
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var profile := app._profile as Profile
	var book = app.book
	await _screen(app.main_menu, "menu")
	app.entrance.actions.stamps.pressed.emit()
	for key in S.CONTRACTS:
		book.cards[Profile.STAMPS.keys().find(key)].pressed.emit()
		app._visit_stamp(key)
		_check(app.active_run == null and book.start.disabled, "Locked " + key)
		if key == S.REVERSE:
			await _screen(book, "locked")
		profile.settle(String(S.CONTRACTS[key]), C.NORMAL, true, 6000, {})
	book.back.emit()
	var codex := profile.codex.save_data().duplicate(true)
	for key in S.CONTRACTS:
		app.entrance.actions.stamps.pressed.emit()
		book.cards[Profile.STAMPS.keys().find(key)].pressed.emit()
		_check(not book.start.disabled and book.contract_difficulty == C.NORMAL, "Available " + key)
		book.difficulty_button.pressed.emit()
		_check(book.contract_difficulty == C.HARD, "Hard")
		book.difficulty_button.pressed.emit()
		_check(book.contract_difficulty == C.NIGHTMARE, "Nightmare")
		book.difficulty_button.pressed.emit()
		await _screen(book, key)
		book.start.pressed.emit()
		var run := app.active_run as Run
		run.set_physics_process(false)
		# Skip the map introduction using the same input a player would use.
		run.touch_movement = Vector2.RIGHT
		run._physics_process(1.0 / 60)
		run.touch_movement = Vector2.ZERO
		_check(run.setup.contract == key and run.setup.difficulty_id == C.NORMAL and run.progression.trees_enabled, "Start " + key)
		match key:
			S.BANKS: _banks(run, 0)
			S.REVERSE: _tide(run, true)
			S.VIGIL: _shell(run)
		app._update_objective()
		if key == S.VIGIL:
			await _screen(app.run_hud, "vigil")
			_check(app.get_node("UI/RunHUD/ObjectiveSummary/Warning").visible, "Armor reminder in compact HUD")
		var first := run.run_seed
		run.elapsed_ticks = 3600
		run._finish(Run.Outcome.DEFEATED)
		_check(not profile.stamps.has(key) and not app.chapter_return.visible, "No defeat award")
		app.retry_button.pressed.emit()
		app.confirm_retry_button.pressed.emit()
		run = app.active_run
		run.set_physics_process(false)
		_check(run.run_seed == first and run.setup.contract == key, "Same seed retry")
		if key == S.BANKS:
			_banks(run, 1)
		run.elapsed_ticks = 4800
		run._finish(Run.Outcome.WON)
		_check(profile.stamps.get(key) == 80000 and profile.stamps[String(S.CONTRACTS[key])] == 100000, "Separate record")
		_check(profile.codex.save_data() == codex, "No codex earnings")
		await _screen(app.overlay, key + "-end")
		app.restart_button.pressed.emit()
		run = app.active_run
		_check(run.setup.contract == key and run.run_seed != first, "New seed retains rule")
		run.elapsed_ticks = 5100
		run._finish(Run.Outcome.WON)
		_check(profile.stamps[key] == 80000, "Keep best")
		app._return_to_menu()
		await process_frame
	app._start_run(S.new(S.FERRY, 1))
	_light(app.active_run, 1)
	_check(not app.active_run.objective.stations[2].locked, "Standard ferry unchanged")
	app._return_to_menu()
	app._start_run(S.new(S.SALT, 1))
	_tide(app.active_run, false)
	app._return_to_menu()
	app._start_local(S.TRIAL)
	_check(app.active_run.simple_mode and app.active_run.progression.equipped_spells() == [C.FIRE], "Easy untouched")
	app._return_to_menu()
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	book = app.book
	await _screen(app.main_menu, "en-menu")
	app.entrance.actions.stamps.pressed.emit()
	for key in S.CONTRACTS:
		book.cards[Profile.STAMPS.keys().find(key)].pressed.emit()
		_check(app._profile.stamps[key] == 80000, "Record persisted")
		await _screen(book, "en-" + key)
	book.difficulty_button.pressed.emit()
	book.start.pressed.emit()
	_check(app.active_run.setup.difficulty_id == C.HARD, "Hard launch")
	app.active_run.elapsed_ticks = 3300
	app.active_run._finish(Run.Outcome.WON)
	_check(app._profile.stamps[S.VIGIL] == 55000, "Improved record")
	await _screen(app.overlay, "en-end")
	app._return_to_menu()
	await process_frame
	OS.delay_msec(150)
	print("M12.2 smoke finished with %d failure(s)." % failures)
	quit(failures)
