extends SceneTree
## District choices, sigils and boss attacks use the production physics clock.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const Battle = Run.CityArena.Battle
var profile := "user://city-test-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true
		if node is Run and node.setup != null and node.setup.level_id == S.CITY_LAB and node.setup.seed < 0:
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


func drive(run: Run, route: Array, preview := false) -> void:
	var obj := run.objective
	var lab := run.city_lab
	var battle := run.city.battle
	var threats: Array[int] = []
	var seen := []
	var fired := {}
	var angle := 0.0
	var boss_id := -1
	for frame in 7300:
		if run.outcome != Run.Outcome.ACTIVE:
			break
		if paused:
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var goal := pos
		if not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif not run.boss_spawned:
			goal = obj.stations[route[obj.lit_count]].position
			if obj.carrying:
				if pos.distance_to(goal) < 0.12:
					run.request_lamp_toggle()
			else:
				if obj.lit_count == 1:
					threats = run.city.preview()
					if preview and not fired.has("preview") and obj.charged_ticks > 150:
						fired.preview = true
						await capture("preview")
				var theta := Vector2(pos.x-goal.x, pos.z-goal.z).angle() + 0.6
				goal += Vector3(cos(theta), 0, sin(theta)) * 1.75
		elif is_instance_valid(run.boss):
			if boss_id < 0:
				boss_id = run.boss.entity_id
			if run.boss.entity_id != boss_id:
				expect(false, "Boss spawned twice")
				break
			if battle.action in threats and battle.elapsed >= battle.warning and battle.action not in seen:
				seen.append(battle.action)
			if preview and not fired.has("lock") and run.elapsed_ticks - lab.record.start > 20:
				fired.lock = true
				await capture("lock")
			if preview and not fired.has("sigils") and lab.record.uses[0] > 0:
				fired.sigils = true
				await capture("sigils")
			if preview and not fired.has("sweep") and battle.action == Battle.SWEEP and battle.elapsed == 44:
				fired.sweep = true
				await capture("sweep")
			angle = Vector2(pos.x, pos.z).angle() + 0.34
			goal = Vector3(cos(angle), 0, sin(angle)) * 3.65
		var diff := goal - pos
		run.touch_movement = (Vector2(diff.x, diff.z) * 8.0).limit_length()
		await physics_frame
	print("CITY ", JSON.stringify({"seed": run.run_seed, "route": route, "record": lab.record,
		"ticks": run.elapsed_ticks, "hp": run.health.current_health, "preview": threats,
		"seen": seen, "result": Run.Outcome.keys()[run.outcome], "damage": run.stats.damage_by_source}))
	expect(run.outcome == Run.Outcome.WON and obj.lit_count == 2 and boss_id >= 0, "Defeat the Warden")
	expect(lab.record.allies == route and seen == threats and threats == run.city.remaining and seen.size() == 2, "Both sides match preview")
	for i in 4:
		if i in threats:
			expect(obj.stations[i].locked and lab.record.uses[i] == 0, "No enemy sigils")
		elif i != Battle.RECRUITS:
			expect(lab.record.uses[i] > 0, "Visit both allied sigils")


func controls(app: Node) -> void:
	for route in [[0,1], [2,3]]:
		app._start_run(S.new(S.CITY_LAB, 9413))
		var run := app.active_run as Run
		var lab := run.city_lab
		var obj := run.objective
		var battle := run.city.battle
		run._director.enabled = false
		run.combat.auto_cast = false
		obj.guards_requested.disconnect(run._director.add_station_guards)
		obj.guards_requested.disconnect(run.city.begin_district.bind(run))
		obj.add_charge(obj.stations[route[0]], obj.required_ticks())
		var other := obj.stations[(route[1]+1)%4]
		run._player.position = other.position
		run.request_lamp_toggle()
		for i in 20:
			await physics_frame
		var old := run.city.preview()
		var saved := other.charged_ticks
		run.request_lamp_toggle()
		await physics_frame
		expect(saved > 0 and run.city.preview().is_empty() and not run.boss_spawned, "Recall before lock")
		obj.add_charge(obj.stations[route[1]], obj.required_ticks())
		await physics_frame
		expect(old != run.city.remaining and other.locked and other.charged_ticks == saved and run.boss_spawned, "Changed route locks correctly")
		obj.add_charge(other, obj.required_ticks())
		expect(obj.lit_count == 2 and lab.record.allies == route, "No third district")
		if route[0] == 0:
			for wait in 56:
				await physics_frame
			run._player.position = lab.centers[0]
			var stage := battle.elapsed
			await physics_frame
			var tick := run.elapsed_ticks
			app._set_view(app.View.PAUSED)
			for wait in 5:
				await physics_frame
			expect(lab.stasis_end - tick == 120 and run.elapsed_ticks == tick and lab.ready_at[0] - tick == 600, "Pause freezes stasis and recharge")
			app._resume()
			for wait in 119:
				await physics_frame
			expect(battle.elapsed == stage and stage > 0, "Freeze active sweep")
			await physics_frame
			expect(battle.elapsed == stage + 1, "Resume original sweep")
			var hp: int = run.boss.health
			run._player.position = lab.centers[1]
			await physics_frame
			expect(run.boss.health == hp - 60 and lab.record.uses[1] == 1, "Bolt damage")
			run.elapsed_ticks = lab.ready_at[1]
			await physics_frame
			expect(lab.record.uses[1] == 1, "No auto repeat when camping")
			run._player.position = Vector3.ZERO
			await physics_frame
			run.boss.health = 1
			run._player.position = lab.centers[1]
			await physics_frame
			expect(lab.record.uses[1] == 2 and run.outcome == Run.Outcome.WON, "Re-entry and lethal bolt settle")
		else:
			run._player.position = lab.centers[3]
			await physics_frame
			expect(lab.record.uses[3] == 0, "Full health doesn't spend heal")
			run._player.position = lab.centers[2]
			await physics_frame
			run.health.take_damage(35)
			expect(run.health.current_health == 100 and run.health.protection_ticks == 180, "Ward prevents hit")
			run.health.protection_ticks = 0
			run.health.take_damage(35)
			run._player.position = lab.centers[3]
			await physics_frame
			expect(run.health.current_health == 80 and lab.record.uses[3] == 1, "Heal restores 15")
			run.elapsed_ticks = run.time_limit_seconds * 60 - 1
			await physics_frame
			expect(run.outcome == Run.Outcome.TIMED_OUT and not run.map_settled, "Timeout without stamps")
		app._return_to_menu()
		await process_frame


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await tap(app.entrance.actions.training)
	await capture("training")
	await tap(app.entrance.actions.city_lab)
	var run := app.active_run as Run
	if run == null or run.city_lab == null:
		push_error("Missing City Tactics")
		quit(1)
		return
	expect(run.setup.fixed_trial and not run.full_level and not run.simple_mode and run.time_limit_seconds == 120, "Standalone drill")
	await capture("start")
	var summary := app.get_node("UI/RunHUD/ObjectiveSummary") as Button
	var belfry := run._camera.unproject_position(run.objective.stations[0].position)
	expect(not summary.get_global_rect().grow(12).has_point(belfry), "Opening HUD clears the Belfry")
	summary.button_pressed = true
	for frame in 3:
		await process_frame
	await capture("details")
	summary.button_pressed = false
	await drive(run,[0,1],true)
	await capture("win")
	expect(app.overlay_summary.text.contains("踩阵") and not app.chapter_return.visible and not run.map_settled, "No campaign rewards")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run
	expect(run.run_seed == 9413 and run.setup.is_rechallenge and run.city_lab.record.allies.is_empty() and not run.boss_spawned, "Reset on retry")
	await drive(run,[2,3])
	app._return_to_menu()
	await process_frame
	for route in [[0,2],[0,3],[1,2],[1,3]]:
		app._start_run(S.new(S.CITY_LAB, 9413))
		await drive(app.active_run,route)
		app._return_to_menu()
		await process_frame
	await controls(app)
	expect(app.selected_difficulty() == S.Config.EASY and app._profile.stamps.is_empty(), "Keep Easy and stamps")
	app._switch_language()
	await scene_changed
	app = current_scene
	await tap(app.entrance.actions.training)
	await capture("en-training")
	await tap(app.entrance.actions.city_lab)
	await capture("en-start")
	expect(app.objective_hint.text.contains("district") and app.station_report.text.contains("Ward"), "English city")
	app._return_to_menu()
	await process_frame
	Run.Lang.english = false
	OS.delay_msec(200)
	print("City tactics finished with ", failures, " failure(s).")
	quit(int(failures > 0))
