extends "res://tests/m4_1_smoke.gd"


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	_click_button(app.entrance.actions.mine)
	await _wait_ticks(3)
	var run := app.active_run as Run
	run.set_physics_process(false)
	run._player.position = Vector3(-5, 0, 0)
	run._update_camera()
	var charger := run._director.add_enemy(BattleConfig.CHARGER, Vector3(-5, 0, 0)) as Charger
	var shooter := run._director.add_enemy(BattleConfig.SHOOTER, Vector3(-4, 0, 0)) as RangedEnemy
	var boss := run._director.add_boss(Vector3(-3, 0, 0)) as Gatekeeper
	await _wait_ticks(2)
	charger._begin_warning(Vector3.FORWARD)
	boss._begin_warning(Vector3.BACK)
	shooter._cooldown = 0.0
	shooter.chase(Vector3(-4, 0, 2), 0.0)
	_check(is_equal_approx(charger.visible_warning_length(), 1.4)
		and is_equal_approx(boss.visible_warning_length(), 1.4)
		and is_equal_approx(shooter.aim_length(), 1.4), "Three lanes stop at the first gallery wall")
	var direction := shooter._aim
	shooter.chase(Vector3(-1, 0, 0), 0.01)
	_check(shooter._aim == direction and is_equal_approx(shooter.aim_length(), 1.4),
		"The shooter warning stays on the committed heading")
	shooter.interrupt_attack()
	charger.interrupt_attack()
	boss.interrupt_attack()
	_check(not shooter._aim_mark.visible and shooter.aim_length() == 0.0 and not charger._warning.visible
		and not boss._warning.visible, "Interrupt clears warnings")
	var lamp := run.objective
	lamp.advance(lamp.station.position, true)
	run._damage_actor(run._player, 8, &"ranged_projectile")
	run._damage_actor(run._player, 8, &"ranged_projectile")
	_check(run.stats.stations[0].charge_damage == 8 and run.stats.hits_by_source.ranged_projectile == 1
		and run.stats.damage_by_source.ranged_projectile == 8, "Only actual HP loss counts while charging")
	lamp.charged_ticks = lamp.required_ticks() - 1
	lamp.advance(lamp.station.position, false)
	run.progression.grant_experience(1)
	_check(run.stats.stations[0].lit_tick == run.elapsed_ticks and run.stats.pickups == 1,
		"Station time and pickup counters are recorded")
	await process_frame
	await process_frame
	var cues = app.cues
	_check(cues._voices.size() == 4 and cues._voices.all(func(voice): return voice.stream.get_length() > 0.1)
		and cues._seen == [1, 1, 0, 1], "Each cue has a nonempty clip, damage and pickup coalesce")
	cues.update_events(300, 2, 2, 1, 2)
	var ready := int(cues._ready_at[2])
	cues.update_events(301, 8, 7, 4, 2)
	_check(cues._ready_at[2] == ready and cues._seen[2] == 4, "Bursts are consumed without delayed audio spam")
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	var dir: String = app.PlaytestLog.directory_for(app.profile_path)
	var path := dir.path_join(DirAccess.get_files_at(dir)[0])
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(saved.combat.stations[0].charge_damage == 8 and saved.combat.first_card_tick == -1
		and saved.combat.boss_tick == -1, "The on-disk report distinguishes missing events from tick zero")
	app._restart_run()
	await _wait_ticks(2)
	_check(app.cues._seen == [0, 0, 0, 0] and app.active_run.stats.damage_by_source.is_empty()
		and not app.active_run.objective.placement_refracted, "Retry has no stale combat events")
	app._return_to_menu()
	await process_frame
	_click_button(app.entrance.actions.ferry)
	await _wait_ticks(2)
	run = app.active_run
	run.set_physics_process(false)
	var ferry := run.ferry
	ferry.advance_encounter([Vector3(-1.2, 0, ferry.FORD_Z)], run._director)
	_check(not ferry._ford_patrol_released, "Normal ford waits during the approach")
	ferry.advance_encounter([Vector3(0.1, 0, ferry.FORD_Z)], run._director)
	var count := run.enemy_count()
	ferry.advance_encounter([Vector3(0.8, 0, ferry.FORD_Z)], run._director)
	_check(ferry._ford_patrol_released and count == run.enemy_count(), "The patrol triggers once after midstream")
	_verify_dense_battle(run)
	print("M8.3 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_dense_battle(run: Run) -> void:
	var crowd: Array[Node] = []
	for i in 64:
		crowd.append(run._director.add_chaser(Vector3(-9.0 + i % 8 * 0.5, 0, -4.0 + floori(i / 8.0) * 0.5)))
	for i in 32:
		run.combat._launch_bolt(Vector3(-10, 0, -3), Vector3.RIGHT)
	var combat := run.combat
	combat.auto_cast = false
	var actual: Array = []
	# One bolt hits this tick. Replay the same blast query without the cache.
	combat.bolts.get_child(0).position = Vector3(-9.3, 0.21, -3)
	combat.advance(1.0 / 60.0, Vector3.ZERO, crowd)
	if not _check(not combat.feedback_events.is_empty(), "Dense volley produces a real area hit"):
		return
	var blast := combat.feedback_events.back() as Array
	var expected := combat.elemental._nearby(blast[2], blast[4])
	for enemy in crowd:
		if enemy.health < enemy.max_health:
			actual.append(enemy)
	_check(actual.size() > 1 and actual == expected and combat.elemental._ground_points.is_empty(),
		"Dense and normal queries hit the same enemies and release the tick's position cache")
