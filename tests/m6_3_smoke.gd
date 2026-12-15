extends "res://tests/m1_1_smoke.gd"

const Ferry = preload("res://game/world/ferry_arena.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	await _check_locked_crossings(await _open_ferry(Heroes.LAMPLIGHTER))
	for route in [[Ferry.BRIDGE], [Ferry.TOWER], [Ferry.BRIDGE, Ferry.TOWER], [Ferry.TOWER, Ferry.BRIDGE]]:
		var hero := Heroes.NIGHTWATCH if route == [Ferry.TOWER] else Heroes.LAMPLIGHTER
		var run := await _open_ferry(hero)
		if not await _verify_route(run, route):
			quit(1)
			return
		_click_button(current_scene.restart_button)
		await process_frame
		var reset := current_scene.active_run as Run
		_check(reset.setup.level_id == RunSetup.FERRY and reset._player.hero_id == hero
			and reset.objective.lit_count == 0 and reset.objective.stations[Ferry.TERMINAL].locked
			and not reset.ferry.bridge_open and not reset.ferry.tower_cleared and not reset.boss_spawned
			and reset.ferry._tower_shooters.size() == 2, "Retry resets each crossing, both tower guards and the boss")
		_click_button(current_scene.return_button)
		await process_frame
	var path: String = current_scene.profile_path
	for saved_path in [path, path + ".bak"]:
		if FileAccess.file_exists(saved_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))
	print("M6.3 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _open_ferry(hero: StringName) -> Run:
	var app := current_scene
	var index: int = app._profile.unlocked_heroes.find(hero)
	app.menu_loadout.hero_menu.select(index)
	app.menu_loadout.hero_menu.item_selected.emit(index)
	_click_button(app.entrance.actions.ferry)
	await process_frame
	var run := app.active_run as Run
	run.health.protection_ticks = 999999
	run.combat.auto_cast = false
	run._director.enabled = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	_check(run.ferry != null and run.setup.level_id == RunSetup.FERRY and run.full_level
		and run.time_limit_seconds == 720, "Menu opens the selected hero on the dedicated Ferry level")
	return run


func _check_locked_crossings(run: Run) -> void:
	var goal := run.objective.stations[Ferry.TERMINAL]
	var sentry = run._director.enemy_at(1)
	var tower = run.ferry._tower_shooters[0]
	var bridge_west := Vector3(-2.36, 0.0, Ferry.BRIDGE_Z)
	var ford_west := Vector3(-2.36, 0.0, Ferry.FORD_Z)
	_check(root.get_visible_rect().has_point(root.get_camera_3d().unproject_position(goal.position)),
		"The terminal beacon is visible from the opening camera")
	_check(not sentry._has_clear_shot(bridge_west) and tower._has_clear_shot(ford_west),
		"The raised bridge blocks the bridge sentry's ray while the ford stays exposed")
	await _drive(run, bridge_west)
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(68)
	run.touch_movement = Vector2.ZERO
	_check(run._player.position.x <= -Ferry.RIVER_HALF_WIDTH, "The player collides with the raised bridge")

	var chaser := run._director.add_chaser(Vector3(2.55, 0.0, Ferry.BRIDGE_Z))
	for tick in 900:
		if chaser.position.x < -Ferry.RIVER_HALF_WIDTH:
			break
		await physics_frame
	_check(chaser.position.x < -Ferry.RIVER_HALF_WIDTH and absf(chaser.position.z - Ferry.FORD_Z) < Ferry.CHANNEL_HALF_WIDTH,
		"A pursuer detours through the ford instead of walking into the raised bridge (ended at %s)" % chaser.position)
	await _drive(run, Vector3(-2.5, 0.0, 0.12))
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(75)
	run.touch_movement = Vector2.ZERO
	_check(run._player.position.x < -Ferry.RIVER_HALF_WIDTH, "Deep water blocks walking away from crossings")
	await _cross(run, Ferry.FORD_Z)
	await _drive(run, goal.position)
	run.request_lamp_toggle()
	await _wait_ticks(24)
	_check(goal.locked and goal.charged_ticks == 0 and not goal.guards_summoned and not run.boss_spawned
		and current_scene.objective_hint.text.contains("末台锁定"), "The terminal rejects charge, guards and boss before either branch")
	_click_button(current_scene.return_button)
	await process_frame


func _verify_route(run: Run, route: Array) -> bool:
	var objective := run.objective
	var ferry := run.ferry
	for index: int in route:
		if not await _light(run, objective.stations[index]):
			return false
		run.request_lamp_toggle()
		await _wait_ticks(2)
	var bridge := Ferry.BRIDGE in route
	var tower := Ferry.TOWER in route
	var sentry = run._director.enemy_at(1)
	_check(ferry.bridge_open == bridge and ferry.tower_cleared == tower
		and not objective.stations[Ferry.TERMINAL].locked, "Branch lamps open the matching route and unlock the terminal")
	_check(sentry._has_clear_shot(Vector3(-2.36, 0.0, Ferry.BRIDGE_Z)) == bridge,
		"The bridge sentry gains a real firing line only with the bridge lowered")
	_check(ferry._tower_shooters.all(func(shooter) -> bool: return is_instance_valid(shooter) != tower),
		"Tower branch withdraws the two ford shooters independently of the bridge guard")
	var patrol_started := ferry._ford_patrol_released
	if not await _cross(run, Ferry.BRIDGE_Z if bridge else Ferry.FORD_Z):
		return false
	if not bridge:
		_check(ferry._ford_patrol_released and not patrol_started,
			"Approaching the ford releases the pursuit encounter even after tower withdrawal")
	if not await _light(run, objective.stations[Ferry.TERMINAL]):
		return false
	_check(run.boss_spawned and is_instance_valid(run.boss) and objective.lit_count == route.size() + 1
		and run.boss.position.x > Ferry.RIVER_HALF_WIDTH, "Exactly the chosen branches and terminal summon the east-bank boss")
	var boss := run.boss
	await _wait_ticks(20)
	_check(run.boss == boss and run._director.get_children().filter(
		func(enemy) -> bool: return enemy.config_id == Config.GATEKEEPER).size() == 1,
		"The terminal summons only one Gatekeeper")
	run.combat.auto_cast = true
	for tick in 3300:
		if run.outcome != Run.Outcome.ACTIVE:
			break
		if run.progression.offer_id > 0:
			current_scene._choose_upgrade(0)
			await process_frame
		await physics_frame
	await process_frame
	return _check(run.outcome == Run.Outcome.WON and paused and current_scene.overlay_title.text == "守门兽已击败",
		"Route %s reaches the victory screen after the automatically cast spells kill the boss" % str(route))


func _light(run: Run, station: Node3D) -> bool:
	if not await _drive(run, station.position):
		return false
	run.request_lamp_toggle()
	for tick in range(run.objective.required_ticks() + 18):
		if station.lit:
			return true
		await physics_frame
	return _check(false, "Failed to charge " + station.display_name)


func _cross(run: Run, z: float) -> bool:
	if not await _drive(run, Vector3(-2.32, 0.0, z)):
		return false
	return await _drive(run, Vector3(2.24, 0.0, z))


func _drive(run: Run, point: Vector3) -> bool:
	for tick in 400:
		var offset := point - run._player.position
		if offset.length_squared() < 0.018:
			run.touch_movement = Vector2.ZERO
			return true
		run.touch_movement = Vector2(offset.x, offset.z).normalized()
		await physics_frame
	run.touch_movement = Vector2.ZERO
	return _check(false, "Could not walk to %s from %s" % [point, run._player.position])
