extends SceneTree
## Movement, bridge collision and tower fire use the production physics clock.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const F = Run.FerryArena
var profile := "user://ferry-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true
		if node is Run and node.setup != null and node.setup.level_id == S.FERRY_LAB and node.setup.seed < 0:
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


func drive(run: Run, route: String, preview := false) -> void:
	var obj := run.objective
	var ferry := run.ferry
	var lab := run.ferry_lab
	var bridge := route != "tower"
	var start := obj.stations[F.BRIDGE if bridge else F.TOWER]
	var terminal := obj.stations[F.TERMINAL]
	var lane := F.BRIDGE_Z if bridge else F.FORD_Z
	if route == "bypass":
		lane += 0.65
	var stage := 0
	var warning := false
	var paused_beam := false
	var bonus := -1
	var dodged := false
	for i in 2000:
		if run.outcome != Run.Outcome.ACTIVE:
			break
		if paused:
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var goal := start.position
		if not start.lit:
			if obj.carrying and pos.distance_to(goal) < 0.07:
				run.request_lamp_toggle()
		else:
			if not obj.carrying and obj.station == start:
				run.request_lamp_toggle()
				if preview:
					await capture("opened")
			if stage == 0:
				goal = Vector3(-2.2, 0, lane)
				if pos.distance_to(goal) < 0.05:
					stage = 1
			elif stage == 1:
				goal = Vector3(2.28, 0, lane)
				if pos.distance_to(goal) < 0.06:
					stage = 2
			else:
				goal = terminal.position
				if obj.carrying and pos.distance_to(goal) < 0.08:
					bonus = terminal.charged_ticks
					run.request_lamp_toggle()
			if lab._warning() and stage == 1:
				goal = Vector3(-0.74, 0, F.BRIDGE_Z + 0.64)
				if not warning and preview:
					await capture("lure")
				warning = true
			if ferry.beam.remaining > 0:
				goal = terminal.position + Vector3.FORWARD * 0.95
				if not paused_beam:
					paused_beam = true
					if preview:
						await capture("beam")
					var timer := ferry.beam.remaining
					var tick := run.elapsed_ticks
					current_scene._set_view(current_scene.View.PAUSED)
					for frame in 4:
						await physics_frame
					expect(timer == ferry.beam.remaining and tick == run.elapsed_ticks, "Pause freezes tower warning")
					current_scene._resume()
				if ferry.beam.remaining < 8 and not ferry.beam.covers(pos):
					dodged = true
		var diff := goal - pos
		run.touch_movement = Vector2(diff.x, diff.z).normalized() if diff.length() > 0.04 else Vector2.ZERO
		await physics_frame
	var record := lab.record
	print("FERRY ", JSON.stringify({"seed": run.run_seed, "route": route, "encounter": record,
		"bonus": bonus, "hp": run.health.current_health, "ticks": run.elapsed_ticks, "damage": run.stats.damage_by_source}))
	expect(run.outcome == Run.Outcome.WON and terminal.lit and obj.lit_count == 2 and not run.boss_spawned, "Terminal wins")
	expect(ferry.bridge_open == bridge and ferry.tower_cleared != bridge, "Route choice")
	expect(obj.stations[F.TOWER if bridge else F.BRIDGE].locked, "Other route closed")
	expect((route == "bridge") == warning, "Only baiting triggers charger")
	expect(record.shots == int(bridge) and dodged == bridge, "Only active tower fires")
	expect(bonus == (144 if route == "bridge" else 0), "Actual collision earns one 40 percent bonus")
	if route == "bridge":
		expect(record.break_tick > record.lure_tick and record.lure_tick > 0, "Board breaks after warning")
	else:
		expect(record.break_tick == -1, "No phantom bonus")


func check_clocks(app: Node) -> void:
	# Isolate the lane from roaming hits. The unassisted routes above cover live combat.
	app._start_run(S.new(S.FERRY_LAB, 3202))
	var run := app.active_run as Run
	var obj := run.objective
	run._director.enabled = false
	obj.guards_requested.disconnect(run._director.add_station_guards)
	for enemy in run._director.get_children():
		enemy.free()
	run._player.position = obj.stations[F.TERMINAL].position
	run.request_lamp_toggle()
	for frame in 5:
		await physics_frame
	expect(obj.charged_ticks == 0 and not obj.charging, "Early crossing cannot skip a route")
	obj.add_charge(obj.stations[F.BRIDGE], obj.required_ticks())
	for frame in 80:
		await physics_frame
	expect(obj.charging and run.ferry.beam.remaining > 0, "Active tower targets the terminal")
	var saved := obj.charged_ticks
	run.request_lamp_toggle()
	for frame in 90:
		await physics_frame
	expect(obj.carrying and obj.stations[F.TERMINAL].charged_ticks == saved, "Recall preserves charge")
	expect(run.ferry.beam.shots == 1 and run.health.current_health == 100 - F.FerryBeam.DAMAGE,
		"Recall cannot cancel the shot, and standing in the lane takes exactly one hit")
	run.elapsed_ticks = run.time_limit_seconds * Engine.physics_ticks_per_second - 1
	for frame in 3:
		await physics_frame
	expect(run.outcome == Run.Outcome.TIMED_OUT and not run.map_settled, "Timeout gives no first clear")
	app._return_to_menu()
	await process_frame


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await tap(app.entrance.actions.training)
	await capture("training")
	await tap(app.entrance.actions.ferry_lab)
	var run := app.active_run as Run
	if run == null or run.ferry_lab == null:
		push_error("Missing ferry drill")
		quit(1)
		return
	expect(run.setup.fixed_trial and not run.full_level and not run.simple_mode and run.time_limit_seconds == 120, "Separate exercise")
	expect(run.objective.stations[F.TERMINAL].locked and run.ferry.bridge_shield.active, "Locked terminal")
	await capture("fork")
	await drive(run,"bridge",true)
	await capture("win")
	expect(app.overlay_summary.text.contains("+40%") and not app.chapter_return.visible, "Summary and no stamp")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run
	expect(run.ferry_lab.record.choice.is_empty() and run.run_seed == 9413 and run.setup.is_rechallenge and run.ferry.bridge_shield.active, "Same seed retry restores board")
	await drive(run, "tower")
	app._return_to_menu()
	await process_frame
	expect(app.selected_difficulty() == S.Config.EASY and app._profile.stamps.is_empty(), "Keep Easy selection, no stamps")
	for value in [9413,3202,1729,8042,251216]:
		for route in ["bridge","tower","bypass"]:
			if value == 9413 and route != "bypass":
				continue
			app._start_run(S.new(S.FERRY_LAB, value))
			await drive(app.active_run,route)
			app._return_to_menu()
			await process_frame
	await check_clocks(app)
	app._switch_language()
	await scene_changed
	app = current_scene
	await tap(app.entrance.actions.training)
	await capture("en-training")
	await tap(app.entrance.actions.ferry_lab)
	await capture("en-fork")
	expect(app.ability_hint.text.contains("Bridge") and app.objective_hint.text.contains("route"), "English choices")
	app._return_to_menu()
	await process_frame
	Run.Lang.english = false
	OS.delay_msec(200)
	print("Ferry lab finished with ", failures, " failure(s).")
	quit(int(failures > 0))
