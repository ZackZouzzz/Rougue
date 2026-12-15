extends "res://tests/m6_3_smoke.gd"
## Boundary cases and effect checks. Full unmodified clears live in m8_5_playthrough.gd.

const Battle = preload("res://game/world/city_battle.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	_click_button(app.entrance.actions.city)
	await process_frame
	var run := app.active_run as Run
	var obj := run.objective
	var city := run.city
	var battle := city.battle
	var hz := Engine.physics_ticks_per_second
	run._director.enabled = false
	run.combat.auto_cast = false
	obj.guards_requested.disconnect(run._director.add_station_guards)
	var requests := []
	obj.guards_requested.connect(func(_point, number): requests.append(number))
	_check(run.setup.level_id == RunSetup.CITY and obj.stations.size() == 4 and not city.locked_in()
		and obj.required_ticks() == 7 * hz, "Four selectable districts at spawn")
	var camera := root.get_camera_3d()
	for station in obj.stations:
		var point := camera.unproject_position(station.position)
		_check(root.get_visible_rect().has_point(point) and not app.objective_label.get_parent().get_global_rect().has_point(point),
			"District outside the objective panel: " + station.display_name)
	await _place(run, Battle.BELL)
	var frozen := battle.elapsed
	app._set_view(app.View.PAUSED)
	await _wait_ticks(12)
	_check(battle.elapsed == frozen and battle.action == Battle.BELL, "Pause freezes the three-count warning")
	app._resume()
	run.progression.grant_experience(run.progression.experience_needed())
	await _wait_ticks(2)
	frozen = battle.elapsed
	await _wait_ticks(15)
	_check(paused and battle.elapsed == frozen, "Offer freezes bell and lamp")
	app._choose_upgrade(0)
	await _wait_ticks(7 * hz)
	_check(obj.lit_count == 1 and not run.boss_spawned and city.remaining == [1, 2, 3], "One completion disables just its support")
	await _recall(run)
	await _place(run, Battle.RECRUITS)
	_check(city.preview() == [1, 2] and app.objective_hint.text.contains("射线 + 护甲"), "Second lamp previews live support pair")
	await _wait_ticks(20)
	await _recall(run)
	var saved := obj.stations[3].charged_ticks
	_check(city.preview().is_empty() and saved > 0, "Recall cancels preview but banks progress")
	await _place(run, Battle.BEAM)
	_check(city.preview() == [2, 3] and app.objective_hint.text.contains("护甲 + 援军"), "Different district changes preview")
	_check(battle._on_beam(obj.station.position, Battle.BEAM_WIDTH)
		and not battle._on_beam(obj.station.position + battle.direction * 1.2, Battle.BEAM_WIDTH),
		"The blue street barricade stops the introductory beam")
	run._player.position = Vector3.ZERO
	await _wait_ticks(4)
	var held := obj.station.charged_ticks
	await _wait_ticks(12)
	_check(city.preview() == [2, 3] and obj.station.charged_ticks == held and not city.locked_in(), "Leaving the circle cannot lock a route")
	run._player.position = obj.station.position
	await _wait_ticks(7 * hz)
	var boss := run.boss as Battle.Boss
	if not _check(run.boss_spawned and is_instance_valid(boss) and city.remaining == [2, 3] and obj.lit_count == 2
			and obj.stations[2].locked and obj.stations[3].locked and requests == [1, 4, 2], "Second completion closes both other districts and summons one boss"):
		quit(1)
		return
	_check(app.boss_hud.visible and not app.station_report.visible and app.boss_label.text.contains("长夜司灯官")
		and not app.boss_hud.get_global_rect().intersects(app.objective_label.get_parent().get_global_rect()), "Clear central boss HUD")
	await _recall(run)
	await _place(run, Battle.RECRUITS)
	_check(not obj.charging and obj.stations[3].charged_ticks == saved and requests.size() == 3 and run.boss == boss,
		"Revisiting a closed station gives no third charge, guard wave or boss")
	run.set_physics_process(false)
	await _effects(run, boss)
	run.combat._resolve_hit(boss, 50000)
	run._physics_process(1.0 / hz)
	await process_frame
	_check(run.outcome == Run.Outcome.WON and app.overlay_summary.text.contains("护甲 + 援军"), "Victory includes the actual support pair")
	app._open_retry()
	app._confirm_retry()
	await process_frame
	var fresh := app.active_run as Run
	_check(fresh != run and fresh.run_seed == TEST_SEED and fresh.city.remaining == [0, 1, 2, 3]
		and fresh.objective.lit_count == 0 and not fresh.boss_spawned and fresh.city.battle.action == Battle.REST
		and fresh.objective.stations.all(func(s): return not s.locked and s.charged_ticks == 0), "Same-seed restart reopens all districts")
	fresh.combat.auto_cast = false
	await _place(fresh, Battle.ARMOR)
	var guards := fresh._director.get_children().filter(func(e): return e.armor_source != null)
	if _check(guards.size() == 1 and guards[0].effective_damage(100) == 70, "The armorer protects a brute"):
		fresh.combat._resolve_hit(guards[0].armor_source, 10000)
		_check(guards[0].effective_damage(100) == 100, "Killing the armorer removes protection")
	app._return_to_menu()
	await process_frame
	# Give the audio mixer real time to release both city loops after rapid retry.
	OS.delay_msec(100)
	await process_frame
	print("M8.5 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _place(run: Run, index: int) -> void:
	run._player.position = run.objective.stations[index].position
	run.request_lamp_toggle()
	await _wait_ticks(3)


func _recall(run: Run) -> void:
	run.request_lamp_toggle()
	await _wait_ticks(2)


func _effects(run: Run, boss: Battle.Boss) -> void:
	var battle := run.city.battle
	boss.position = Vector3.ZERO
	run._player.position = Vector3(-3, 0, 1.935)
	var hp := boss.health
	battle._begin(run, Battle.ARMOR, boss.position, run._player.position)
	for _i in battle.warning:
		run.city.advance(run)
	run.combat._resolve_hit(boss, 100)
	_check(boss.armored and hp - boss.health == 70, "Workshop applies 30% reduction to real hits")
	for _i in 4 * Engine.physics_ticks_per_second:
		run.city.advance(run)
	_check(not boss.armored and battle.spark_visible(1), "Armor expires after four seconds and drops a spark")
	run.health.current_health = 50
	run._player.position = battle.spark
	for _i in 3:
		run.city.advance(run)
	_check(run.health.current_health == 56 and not battle.spark_visible(1), "Spark heals exactly six once")
	run._player.position = Vector3(-3, 0, 1.935)
	battle._begin(run, Battle.BEAM, boss.position, run._player.position)
	run._player.position += Vector3.FORWARD * 1.5
	for _i in battle.warning:
		run.city.advance(run)
	_check(battle.interrupted and boss.status.stun_ticks > 0 and run.health.current_health == 56, "Side-stepping a locked ray can stun the boss")
	battle._begin(run, Battle.BELL, boss.position, run._player.position)
	run._player.position = battle.direction * 3
	var chaser := run._director.add_chaser(-battle.direction * 3)
	for _i in battle.warning + battle.duration:
		run.city.advance(run)
	_check(run.health.current_health == 56 and chaser.status.impulse.length() > 0, "The gap is safe while the wave pushes a pursuing enemy")
	var count := run.enemy_count()
	battle._begin(run, Battle.RECRUITS, boss.position, run._player.position)
	for _i in battle.warning:
		run.city.advance(run)
	_check(run.enemy_count() == count + 4, "Inn calls four ordinary chasers")
	boss.health = boss.max_health / 2
	boss.advance_control(1.0 / Engine.physics_ticks_per_second)
	run.city.advance(run)
	_check(battle.incoming in run.city.remaining, "Half-health marker points toward an enabled district")
	for kind in [Battle.SWEEP, Battle.MARK]:
		run.health.protection_ticks = 0
		var before := run.health.current_health
		run._player.position = Vector3.RIGHT * 2
		battle._begin(run, kind, boss.position, run._player.position)
		for _i in battle.warning:
			run.city.advance(run)
		_check(run.health.current_health < before, "Standing in the telegraph takes damage: %d" % kind)
	await process_frame
