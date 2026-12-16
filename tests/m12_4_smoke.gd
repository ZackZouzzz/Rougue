extends SceneTree
## Exercise the actual training menu, normal movement, spell cooldowns and both win paths.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
var profile := "user://rail-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0
var seed_id := 9413


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true
		if node is Run and node.setup != null and node.setup.level_id == S.MINE_LAB:
			node.run_seed = seed_id)
	_play.call_deferred()


func expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + message)


func capture(tag: String) -> void:
	for frame in 3:
		await process_frame
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func check_sockets(app: Node) -> void:
	# Controlled geometry, with real cooldowns, movement of bolts and collision checks.
	app._start_run(S.new(S.MINE_LAB, 9413))
	var run := app.active_run as Run
	var lab := run.mine_lab
	var obj := run.objective
	run._director.enabled = false
	obj.guards_requested.disconnect(run._director.add_station_guards)
	run._player.position = Vector3.ZERO
	run.request_lamp_toggle()
	await physics_frame
	await physics_frame
	run._player.position = Vector3(1.7, 0, 3.0)
	for frame in 110:
		await physics_frame
	expect(lab.record.refractions > 0 and lab.record.hits == 0, "Off-axis fragments miss both crystals")
	run._player.position = Vector3(-2.2, 0, 0)
	await capture("preview")
	run.request_lamp_toggle()
	await physics_frame
	await physics_frame
	var saved := obj.charged_ticks
	for side in [-1, 1]:
		run._player.position = Vector3(0, 0, side * Run.MineArena.BRANCH_SOCKET_DEPTH)
		run.request_lamp_toggle()
		await physics_frame
		await physics_frame
		run._player.position = Vector3(0, 0, side * 2.1)
		for frame in 150:
			await physics_frame
		var count := 1 if side < 0 else 2
		expect(lab.record.hits == count and obj.charged_ticks == saved + count * 180,
			"Each wing adds exactly 25 percent once, including repeated fire")
		expect(not obj.aligned and not obj.charging, "Side sockets never charge directly")
		run.request_lamp_toggle()
		await physics_frame
		await physics_frame
	run._player.position = Vector3.ZERO
	run.request_lamp_toggle()
	for frame in 12:
		await physics_frame
	expect(obj.charging and obj.charged_ticks > saved + 360 and lab.record.hits == 2, "Return to center after both wings")
	app._return_to_menu()
	await process_frame


func tap(button: Button) -> void:
	await process_frame
	expect(button.is_visible_in_tree(), "Missing " + button.name)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 1
		event.pressed = down
		event.position = button.get_global_rect().get_center()
		root.push_input(event, true)
	for frame in 3:
		await process_frame


func drive(run: Run, chase: bool) -> void:
	var obj := run.objective
	var place := -1
	var held := false
	for i in 950:
		if run.outcome != Run.Outcome.ACTIVE:
			break
		if paused:
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var goal := Vector3.ZERO
		if obj.carrying and run._player.position.length() < 0.06 and place < 0:
			place = run.elapsed_ticks
			run.request_lamp_toggle()
		elif not obj.carrying and chase and run.mine_lab.record.hits < 2:
			goal = Vector3(-3.55, 0, 0)
		var heading := goal - run._player.position
		run.touch_movement = Vector2(heading.x, heading.z).normalized() if heading.length() > 0.05 else Vector2.ZERO
		if chase and not held and run.mine_lab.record.hits == 2:
			held = true
			current_scene._set_view(current_scene.View.PAUSED)
			var tick := run.elapsed_ticks
			var charge := obj.charged_ticks
			for frame in 4:
				await physics_frame
			expect(run.elapsed_ticks == tick and charge == obj.charged_ticks, "Paused lab")
			current_scene._resume()
		await physics_frame
	print("LAB ", run.run_seed, " chase=", chase, " ", run.mine_lab.record, " placed=", place, " ticks=", run.elapsed_ticks, " health=", run.health.current_health)
	expect(run.outcome == Run.Outcome.WON and not run.boss_spawned, "Light the only fork beacon")
	expect(run.mine_lab.record.hits == (2 if chase else 0), "Expected prism count")
	expect(run.elapsed_ticks - place < obj.required_ticks() if chase else run.elapsed_ticks - place == obj.required_ticks(), "Time saved by refraction")


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await tap(app.entrance.actions.training)
	await capture("training")
	await tap(app.entrance.actions.mine_lab)
	var run := app.active_run as Run
	if run == null or run.mine_lab == null:
		push_error("Missing lab")
		quit(1)
		return
	expect(run.setup.fixed_trial and not run.full_level and not run.simple_mode and run.time_limit_seconds == 90, "Independent 90s training")
	expect(run.progression.equipped_spells() == [S.Config.ICE] and run.progression.upgrade_stacks.has(Run.MineArena.REFRACTION), "Fixed frost build")
	await capture("fork")
	await drive(run, true)
	await capture("win")
	expect(app.overlay_summary.text.contains("2/2") and not app.chapter_return.visible, "Summary and no stamp")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run
	expect(run.mine_lab.record.hits == 0 and run.run_seed == 9413 and run.setup.is_rechallenge, "Fresh same seed retry")
	await drive(run, false)
	app._return_to_menu()
	await process_frame
	expect(app.selected_difficulty() == S.Config.EASY and app._profile.stamps.is_empty(), "Keep Easy selection, no stamps")
	for value in [3202, 1729, 8042, 251216]:
		for chase in [false, true]:
			seed_id = value
			app._start_run(S.new(S.MINE_LAB, value))
			await drive(app.active_run, chase)
			app._return_to_menu()
			await process_frame
	await check_sockets(app)
	app._switch_language()
	await scene_changed
	app = current_scene
	await tap(app.entrance.actions.training)
	await capture("en-training")
	await tap(app.entrance.actions.mine_lab)
	await capture("en-fork")
	expect(app.active_run.mine_lab != null and app.ability_hint.text.contains("gold ring")
		and app.objective_hint.text.contains("Gems"), "English lab instructions")
	app._return_to_menu()
	await process_frame
	Run.Lang.english = false
	OS.delay_msec(200)
	print("Mine lab finished with ", failures, " failure(s).")
	quit(int(failures > 0))
