extends SceneTree
## Use a rendered window to cover menu entry as well as the camera timeline.
const Setup = preload("res://game/run/run_setup.gd")
const Arrival = preload("res://game/run/arrival.gd")
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, msg: String) -> void:
	if not ok:
		push_error(msg)
		failures += 1


func _verify() -> void:
	var app = load("res://game/app/app.tscn").instantiate()
	app.profile_path = "user://art-check-%d.json" % OS.get_process_id()
	root.add_child(app)
	await process_frame
	var hud = app.run_hud.get_node("ObjectiveSummary")
	var rendered := DisplayServer.get_name() != "headless"
	for level in Arrival.SHOTS:
		app._start_run(Setup.new(level, 90210))
		var run = app.active_run
		run.set_physics_process(false)
		if not rendered:
			run.arrival = Arrival.new(run._camera, level)
		_check(run.arrival != null, "Missing establishing shot: " + level)
		var normal_size: float = run.arrival._size
		var original: Transform3D = run.arrival._pose
		var start_count: int = run.enemy_count()
		for i in 32:
			run._physics_process(1./60.)
		_check(run.elapsed_ticks == 0 and run.enemy_count() == start_count, "Clock or spawns advanced")
		if level == Setup.WASTELAND:
			for i in 41:
				run._physics_process(1./60.)
			_check(run.elapsed_ticks in [1,2], "Opening duration")
		elif level == Setup.FERRY:
			run.request_lamp_toggle()
			run._physics_process(1./60.)
			_check(not run.objective.carrying, "First input lost")
		else:
			run.touch_movement = Vector2.RIGHT
			var x: float = run._player.position.x
			run._physics_process(1./60.)
			_check(run._player.position.x > x, "Touch skip lost movement")
			run.touch_movement = Vector2.ZERO
		_check(run.arrival == null and is_equal_approx(run._camera.size, normal_size), "Wrong combat size")
		_check(run._camera.basis.is_equal_approx(original.basis), "Wrong combat pitch")
		await process_frame
		await process_frame
		_check(not app.arrival_title.visible and app.run_hud.modulate.a == 1., "HUD fade did not end")
		_check(hud.visible and not hud.button_pressed, "Summary should start collapsed")
		hud.button_pressed = true
		_check(hud._details.visible, "Could not expand")
		hud.button_pressed = false
		_check(not hud._details.visible, "Could not collapse")
		if run.salt:
			var salt = run.salt
			salt.sync_start(0, salt.NORTH, true, 240)
			_check(salt._surface.get_shader_parameter("demonstration") and not salt.damage_due(), "Demo must be safe")
			salt.sync_start(0, salt.NORTH, false, 720)
			_check(not salt._surface.get_shader_parameter("demonstration") and salt.damage_due(), "Live tide")
			_check(is_equal_approx(salt._surface.get_shader_parameter("front"),absf(salt._spray.position.z)), "Tide edge")
		if run.ferry:
			run.objective.stations[run.ferry.TOWER].lit = true
			run.ferry.sync_objective()
			_check(not run.ferry._sweep.visible, "Tower still sweeping")
		if run.mine:
			run.progression.grant_upgrade(run.mine.REFRACTION)
			run.mine._process(.1)
			_check(run.mine._tracks.get_shader_parameter("refract_ready") == true, "Refraction markers")
		if run.cavern:
			for i in 3:
				run.objective.stations[i].lit = true
				run.objective.lit_count += 1
				run.objective.station_lit.emit(run.objective.stations[i])
			await create_timer(2.).timeout
			_check(run.cavern._eyes.visible, "Altar eyes")
			_check(run.cavern._deck.get_shader_parameter("awakened") == 1., "Bridge trim")
			_check(run.cavern._brook.get_shader_parameter("wake") == 1., "Brook ripple")
		app._playtest_saved = true
		app._return_to_menu()
		await process_frame
	app._start_local(Setup.WASTELAND)
	_check(app.active_run.arrival == null, "Duplicate opening")
	app._return_to_menu()
	app.queue_free()
	await process_frame
	OS.delay_msec(180)
	await process_frame
	print("Scene polish finished with %d failure(s)." % failures)
	quit(failures)
