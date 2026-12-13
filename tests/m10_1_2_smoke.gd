extends "res://tests/m6_3_smoke.gd"
const Moth = preload("res://game/world/bomber.gd")
## Real run and spawn clock, including the boundaries of two wave cycles.


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	for difficulty in [Config.EASY, Config.NORMAL, Config.HARD, Config.NIGHTMARE]:
		current_scene._start_run(RunSetup.new(RunSetup.WASTELAND, TEST_SEED, {}, difficulty))
		var run := current_scene.active_run as Run
		run.set_physics_process(false)
		var director := run._director
		var life := run.health
		if difficulty == Config.HARD:
			_waves(run)
			_moths(run)
		if difficulty == Config.NORMAL:
			_pickup(run)
		var close := director.add_chaser(Vector3.RIGHT)
		var far := director.add_chaser(Vector3.RIGHT * 4.5)
		var elite := director.add_enemy(Config.ELITE, Vector3.LEFT)
		life.shield = 20
		life.take_damage(105)
		_check(life.current_health == 15 and not life.last_light_spent, "Shield resolves before last light")
		life.protection_ticks = 0
		life.take_damage(15)
		if difficulty in [Config.EASY, Config.NORMAL]:
			_check(life.current_health == 1 and life.last_light_spent and not life.last_light_ready
				and life.protection_ticks == 120, "%s lethal hit leaves 1 HP and two seconds" % difficulty)
			_check(close.status.impulse.length() > 0.0 and far.status.impulse.is_zero_approx()
				and elite.status.impulse.is_zero_approx(), "Pulse only pushes nearby ordinary foes")
			for tick in 119:
				life.advance_tick()
				life.take_damage(1)
			_check(life.current_health == 1, "All hits including the last protected frame are blocked")
			life.advance_tick()
			life.take_damage(1)
			_check(life.current_health == 0, "Next lethal hit ends the run")
			life.revive()
			_check(not life.last_light_ready, "Revival does not reset last light")
		else:
			_check(life.current_health == 0 and not life.last_light_spent, "%s has no last light" % difficulty)
		current_scene._return_to_menu()
		await process_frame
	print("M10.1.2 smoke finished with %d failure(s)." % _failures)
	quit(_failures)


func _waves(run: Run) -> void:
	var director := run._director
	var counts := [0, 0, 0, 0]
	var rates := [1.0, 1.2, 1.5, 0.5]
	var matched := true
	for tick in range(1, 3601):
		var phase := 0 if tick <= 1200 else (1 if tick <= 2100 else (2 if tick <= 2700 else 3))
		director.update_wave(tick, false, false)
		matched = matched and is_equal_approx(director.wave_rate, rates[phase])
		director.advance(1.0 / 60.0, run._camera)
		if director.get_child_count() > 0:
			counts[phase] += 1
			for foe in director.get_children():
				foe.free()
	_check(matched and counts[2] > counts[3] and counts[3] > 0,
		"Hard roaming batches per phase, clearing between waves: %s" % str(counts))
	director.update_wave(3601, false, false)
	_check(director.wave_rate == 1.0 and director.wave_hint.is_empty(), "Cycle repeats at 60s")
	director.update_wave(5701, false, true)
	_check(director.wave_rate == 1.0, "High tide suppresses the surge")
	director.update_wave(5702, true, false)
	director.update_wave(5881, false, false)
	_check(director.wave_rate == 0.5, "Station reprieve lasts the full three seconds")
	director.update_wave(5882, false, false)
	_check(director.wave_rate == 1.5, "Surge resumes without restarting its clock")
	director.add_station_guards(Vector3.ZERO, 1)
	var count := director.get_child_count()
	director.add_station_guards(Vector3.ZERO, 1)
	director.update_wave(5883, false, false)
	_check(count > 0 and count == director.get_child_count() and director.wave_rate == 1.0,
		"One guard wave without concurrent surge")
	for foe in director.get_children():
		foe.free()
	director.enabled = false
	director.update_wave(6350, false, false)
	_check(director.wave_hint.is_empty(), "No ambient pulse after boss arrival")


func _moths(run: Run) -> void:
	var director := run._director
	var first := director.add_enemy(Config.BOMBER, Vector3.ZERO) as Moth
	var second := director.add_enemy(Config.BOMBER, Vector3.FORWARD) as Moth
	first._arm()
	first.advance_hazard(0.3)
	second._arm()
	var a := first._circle.mesh.surface_get_material(0) as ShaderMaterial
	var b := second._circle.mesh.surface_get_material(0) as ShaderMaterial
	_check(a != b and a.get_shader_parameter("fuse_progress") > b.get_shader_parameter("fuse_progress"),
		"Independent warning fronts for simultaneous moths")
	_check(is_equal_approx(second.fuse_left, 0.9) and is_equal_approx(second.explosion_radius, 2.1),
		"Hard danger area has 0.9 seconds of warning")
	run._player.position = Vector3.RIGHT * 2.11
	first.advance_hazard(0.61)
	_check(run.health.current_health == 100, "Outside the circle is safe")
	run._player.position = second.position + Vector3.RIGHT * 2.09
	second.advance_hazard(0.91)
	_check(run.health.current_health == 80, "Inside the circle still deals full damage")
	run._player.position = Vector3.ZERO
	run.health.restore_health(20)
	run.health.protection_ticks = 0


func _pickup(run: Run) -> void:
	var p := run.progression
	var pos := Vector3.RIGHT * 0.95
	p.drop_experience(pos, 3)
	p.drop_experience(pos, 0, true)
	p.collect_near(Vector3.ZERO, 0.0, false, p.crystal_bonus())
	_check(p.experience == 3 and p.free_upgrades == 0 and p.get_child_count() == 1,
		"First-level pickup bonus only collects crystals")
	p.level = 2
	_check(is_equal_approx(p.crystal_bonus(), 0.25), "Level two reduces the bonus")
	p.level = 3
	_check(is_zero_approx(p.crystal_bonus()) and is_equal_approx(p.pickup_radius, 0.48),
		"Permanent pickup radius is unchanged")
