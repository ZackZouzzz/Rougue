extends SceneTree
## Tides, pad progress and return rewards use the production physics clock.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const Salt = Run.SaltArena
var profile := "user://surf-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true
		if node is Run and node.setup != null and node.setup.level_id == S.SURF_LAB and node.setup.seed < 0:
			node.run_seed = 9413)
	_play.call_deferred()


func expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + message)


func capture(tag: String) -> void:
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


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


func drive(run: Run, route: String, preview := false, south_first := false) -> void:
	var obj := run.objective
	var salt := run.salt
	var lab := run.surf_lab
	var snapped := {}
	var waited := false
	var record := lab.record
	for frame in 3600:
		if run.outcome != Run.Outcome.ACTIVE:
			break
		if paused:
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var goal := obj.stations[(int(south_first) + obj.lit_count) % 2].position
		if not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif obj.carrying and pos.distance_to(goal) < 0.07:
			run.request_lamp_toggle()
		if obj.carrying and obj.lit_count == 1 and salt.threatens(goal):
			waited = true
			expect(lab.guide_target(pos) == lab.CENTER, "No beacon arrow into an incoming flood")
		if salt.threatens(goal) and route != "stay":
			if obj.carrying or salt.phase == Salt.Phase.FLOOD or salt.ticks_left < 150:
				goal = lab.CENTER
				if route == "bank":
					goal += Vector3.RIGHT * 2.0
		if preview:
			var tag := ""
			if salt.phase == Salt.Phase.WARNING and salt.ticks_left == 104:
				tag = "warning"
			if lab._held == 56:
				tag = "rally"
			if lab._deadline > 0 and pos.distance_to(lab.CENTER) > 0.6:
				tag = "return"
			if tag != "" and not snapped.has(tag):
				snapped[tag] = true
				await capture(tag)
				if tag == "rally":
					var saved := [run.elapsed_ticks, salt.ticks_left, lab._held]
					current_scene._set_view(current_scene.View.PAUSED)
					for wait in 5:
						await physics_frame
					expect(saved == [run.elapsed_ticks, salt.ticks_left, lab._held], "Pause freezes rally and tide")
					current_scene._resume()
		var diff := goal - pos
		run.touch_movement = Vector2(diff.x, diff.z).normalized() if diff.length() > 0.04 else Vector2.ZERO
		await physics_frame
	print("SURF ", JSON.stringify({"seed": run.run_seed, "route": route, "record": record, "hp": run.health.current_health,
		"ticks": run.elapsed_ticks, "damage": run.stats.damage_by_source, "south_first": south_first}))
	expect(run.outcome == Run.Outcome.WON and obj.lit_count == 2 and not run.boss_spawned, "Both lamps win")
	expect(record.shells == 2 and salt.first_side == (Salt.SOUTH if south_first else Salt.NORTH), "One shell per warning, chosen side first")
	expect(record.returns == (2 if route == "rally" else 0) and record.holds == record.returns, "Only teal pad awards")
	expect(record.extra_ticks == record.returns * 225, "25 percent once per flood")
	if route == "bank":
		expect(waited, "Bank detour encounters the second warning while carrying")
	expect((record.wet_ticks > 0) == (route == "stay"), "Only staying in the water counts")


func boundaries(app: Node) -> void:
	app._start_run(S.new(S.SURF_LAB, 3202))
	var run := app.active_run as Run
	var obj := run.objective
	var lab := run.surf_lab
	run._director.enabled = false
	obj.guards_requested.disconnect(run._director.add_station_guards)
	var north := obj.stations[0]
	run._player.position = north.position
	run.request_lamp_toggle()
	for frame in 5:
		await physics_frame
	var hz := Engine.physics_ticks_per_second
	run.elapsed_ticks = run.salt.start_tick + 11 * hz - 1
	run._player.position = lab.CENTER
	var saved := north.charged_ticks
	for frame in 75:
		await physics_frame
	expect(north.submerged and not obj.stations[1].submerged and north.charged_ticks == saved, "Wet progress frozen")
	run._player.position.x += 1.5
	await physics_frame
	expect(lab._held == 0, "Interrupted hold resets")
	run._player.position = lab.CENTER
	for frame in 100:
		await physics_frame
	expect(lab.record.holds == 1, "Second hold succeeds")
	for frame in 310:
		await physics_frame
	expect(lab._deadline == -1 and north.charged_ticks == saved, "Four seconds expire")
	run._player.position = north.position
	await physics_frame
	expect(north.charged_ticks == saved + 1 and lab.record.returns == 0, "Late return only resumes charge")
	run.elapsed_ticks = run.salt.start_tick + 41 * hz - 1
	run._player.position = lab.CENTER
	for frame in 100:
		await physics_frame
	expect(lab.record.holds == 2, "Later flood can be held again")
	run.request_lamp_toggle()
	await physics_frame
	expect(obj.carrying and lab._held == 0, "Recall cancels hold")
	run._player.position = north.position
	run.request_lamp_toggle()
	for frame in 145:
		await physics_frame
	expect(obj.charging and lab.record.returns == 0, "No duplicate on re-placement")
	run.elapsed_ticks = run.time_limit_seconds * hz - 1
	for frame in 3:
		await physics_frame
	expect(run.outcome == Run.Outcome.TIMED_OUT and not run.map_settled, "No timeout rewards")
	app._return_to_menu()
	await process_frame


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await tap(app.entrance.actions.training)
	await capture("training")
	await tap(app.entrance.actions.surf_lab)
	var run := app.active_run as Run
	if run == null or run.surf_lab == null:
		push_error("Missing tide rally")
		quit(1)
		return
	expect(run.setup.fixed_trial and not run.full_level and not run.simple_mode and not run.tide_trial and run.time_limit_seconds == 120, "Separate drill")
	await capture("start")
	await drive(run, "rally", true)
	await capture("win")
	expect(app.overlay_summary.text.contains("返阵 2") and not app.chapter_return.visible, "Results without campaign")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run
	expect(run.run_seed == 9413 and run.setup.is_rechallenge and run.salt.phase == Salt.Phase.IDLE and run.surf_lab.record.holds == 0, "Retry resets tide")
	await drive(run, "bank")
	app._return_to_menu()
	await process_frame
	expect(app.selected_difficulty() == S.Config.EASY and app._profile.stamps.is_empty(), "Preserve Easy and stamps")
	for value in [9413,3202,1729,8042,251216]:
		for route in ["rally", "bank", "stay"]:
			if value == 9413 and route != "stay":
				continue
			app._start_run(S.new(S.SURF_LAB, value))
			await drive(app.active_run, route, false, value in [3202,8042])
			app._return_to_menu()
			await process_frame
	await boundaries(app)
	app._switch_language()
	await scene_changed
	app = current_scene
	await tap(app.entrance.actions.training)
	await capture("en-training")
	await tap(app.entrance.actions.surf_lab)
	await capture("en-start")
	expect(app.ability_hint.text.contains("North") and app.objective_hint.text.contains("Pick"), "English instructions")
	app._return_to_menu()
	await process_frame
	Run.Lang.english = false
	OS.delay_msec(200)
	print("Tide rally finished with ", failures, " failure(s).")
	quit(int(failures > 0))
