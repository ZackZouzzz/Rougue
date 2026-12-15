extends "res://tests/m6_3_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m8_mine_smoke.gd.

const Mine = preload("res://game/world/mine_arena.gd")
const Shooter = preload("res://game/world/ranged_enemy.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var run := await _open_mine(Heroes.NIGHTWATCH)
	if not _check(run.mine != null and run.level_id == RunSetup.MINE and run.full_level
			and run.time_limit_seconds == 720 and run._camera.projection == Camera3D.PROJECTION_ORTHOGONAL
			and run.progression.equipped_spells() == [Config.ICE], "Open the 2.5D mine with free Nightwatch and Frost Needle"):
		quit(1)
		return
	var pack := run._director.get_children()
	await _wait_ticks(20)
	_check(pack.size() == 3 and pack.all(func(enemy: Node) -> bool: return enemy.health < enemy.max_health),
		"The opening automatic volley pierces all three enemies lined up in the gallery")
	_check(current_scene.ability_hint.text.contains("霜针"), "The HUD explains the initial gallery tactic")
	_check(not run.mine.spawn_allowed(Vector3(-6, 0, -3)) and run.mine.spawn_allowed(Vector3(-6, 0, 0)),
		"Director spawns respect the mine walls")
	var path := run.mine.waypoint(Vector3(-6, 0, 0), Vector3(7, 0, -5.7))
	_check(path.is_finite() and run.mine.spawn_allowed(path), "Pursuers route around a spur through an open waypoint")
	var pursuer := pack.back() as Node3D
	run.combat.auto_cast = false
	run._player.position = Vector3(6.3, 0.0, -5.7)
	await _wait_ticks(1000)
	_check(pursuer.position.x > 5.0, "A live enemy reaches the eastern room around the rocks (%s)" % pursuer.position)
	for enemy in pack:
		enemy.queue_free()
	if (not await _drive(run, Vector3(6.3, 0, 0)) or not await _drive(run, Vector3(0, 0, 0))):
		quit(1)
		return
	run.health.current_health = 62
	if not await _light(run, run.objective.stations[Mine.GALLERY]):
		quit(1)
		return
	_check(run.progression.upgrade_stacks.get(Mine.REFRACTION) == 1 and run.progression.level == 1,
		"Lighting the gallery guarantees one refraction upgrade without a card draw")
	_check(run.health.current_health == 86 and run.health.max_health == 100,
		"The lit gallery restores 24 health up to the current maximum")
	var sentries: Array[Node] = []
	for enemy in run._director.get_children():
		if enemy is Shooter:
			sentries.append(enemy)
		else:
			enemy.queue_free()
	if not _check(sentries.size() == 2, "The junction releases one side target in each arm"):
		quit(1)
		return
	await _toggle(run)
	await _place_and_cast(run, Vector3.ZERO, Vector3(-3.55, 0.0, 0.0))
	_check(run.objective.placement_refracted and run.stats.junction_refractions > 0
		and current_scene.objective_hint.text.contains("已折射") and current_scene.objective_hint.text.contains("续充")
		and not current_scene.ability_hint.visible, "Central refraction switches to a single resume hint")
	_check(sentries.all(func(enemy: Node) -> bool: return enemy.health < enemy.max_health),
		"The center socket refracts Frost Needle into both side arms")
	var north_health: int = sentries[0].health
	var south_health: int = sentries[1].health
	await _toggle(run)
	_check(not run.objective.placement_refracted, "Retrieving the lamp clears the last socket's success")
	await _place_and_cast(run, Vector3(0, 0, -Mine.BRANCH_SOCKET_DEPTH), Vector3(3.35, 0, -Mine.BRANCH_SOCKET_DEPTH))
	_check(current_scene.objective_hint.text.contains("支路") and current_scene.ability_hint.text.contains("已折射")
		and not current_scene.objective_hint.text.contains("太远"), "Side socket reports refraction without promising charge")
	_check(sentries[0].health < north_health and sentries[1].health == south_health,
		"Moving the lamp to the north socket changes which branch the rays hit")
	await _toggle(run)
	if not await _finish_mine(run):
		quit(1)
		return
	var saved_seed := run.run_seed
	current_scene._open_retry()
	current_scene._confirm_retry()
	await process_frame
	var replay := current_scene.active_run as Run
	_check(replay.level_id == RunSetup.MINE and replay.run_seed == saved_seed and replay.objective.lit_count == 0
		and not replay.progression.upgrade_stacks.has(Mine.REFRACTION), "Same-seed retry resets the loan and lamp progress")
	current_scene._return_to_menu()
	await process_frame
	run = await _open_mine(Heroes.LAMPLIGHTER)
	run.combat.auto_cast = false
	if not await _light(run, run.objective.stations[Mine.GALLERY]):
		quit(1)
		return
	await _toggle(run)
	if not await _finish_mine(run):
		quit(1)
		return
	current_scene._return_to_menu()
	await process_frame
	current_scene.select_difficulty(Config.EASY)
	_check(current_scene.entrance.primary_action == "chapters", "Mine clear promotes chapter journey")
	_click_button(current_scene.entrance.alt)
	await physics_frame
	var trial := current_scene.active_run as Run
	_check(trial.mine == null and trial.time_limit_seconds == 180 and trial.combat.simple_mode
		and trial.objective.stations.size() == 1, "The original Easy three-minute trial remains separately playable")
	current_scene._return_to_menu()
	print("M8 mine smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _open_mine(hero: StringName) -> Run:
	var app := current_scene
	app.menu_loadout.show_choices(app._profile, hero, &"")
	_click_button(app.entrance.actions.mine)
	await process_frame
	var run := app.active_run as Run
	run._director.enabled = false
	run.health.protection_ticks = 999999
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	return run


func _toggle(run: Run) -> void:
	run.request_lamp_toggle()
	await _wait_ticks(2)


func _place_and_cast(run: Run, lamp: Vector3, caster: Vector3) -> void:
	run._player.position = lamp
	await _toggle(run)
	if lamp == Vector3.ZERO:
		_check(current_scene.objective_hint.text.contains("留在") and current_scene.ability_hint.text.contains("也可")
			and current_scene.ability_hint.text.contains("进度保留"), "Holding and leaving are clearly different choices")
	run._player.position = caster
	await _wait_ticks(2)
	var previous_refract_tick := run.objective._next_refract_tick
	_check(run.combat.elemental.cast(Config.spell(Config.ICE)), "Frost Needle finds a valid auto-aim target from outside the circle")
	await _wait_ticks(30)
	_check(run.objective._next_refract_tick > previous_refract_tick, "The bolt struck the lamp core and triggered real refraction")


func _finish_mine(run: Run) -> bool:
	for index in [Mine.JUNCTION, Mine.TERMINAL]:
		if not await _light(run, run.objective.stations[index]):
			return false
		await _toggle(run)
	var boss := run.boss
	if not _check(run.boss_spawned and boss != null and boss.position.x > 7.5,
		"Three lamps summon the Gatekeeper in the eastern chamber"):
		return false
	await _wait_ticks(3)
	_check(not current_scene.station_report.visible and not current_scene.objective_bar.visible
		and current_scene.boss_hud.visible and not current_scene.boss_hud.get_global_rect().intersects(
			current_scene.objective_label.get_parent().get_global_rect()), "Compact objective clears the boss HP bar")
	if run.progression.fire_growth:
		run.progression.grant_upgrade(run.progression.FireTree.ROOT)
	run.combat.auto_cast = true
	for tick in 5400:
		if run.outcome != Run.Outcome.ACTIVE:
			break
		if run.progression.offer_id > 0:
			current_scene._choose_upgrade(0)
			await process_frame
		if is_instance_valid(boss):
			var away := run._player.position - boss.position
			var orbit := boss.position + away.normalized().rotated(Vector3.UP, 0.65) * 3.1
			orbit.x = clampf(orbit.x, 5.65, 10.7)
			orbit.z = clampf(orbit.z, -6.5, 6.5)
			var steer := orbit - run._player.position
			run.touch_movement = Vector2(steer.x, steer.z).limit_length()
		await physics_frame
	run.touch_movement = Vector2.ZERO
	await process_frame
	var remaining := boss.health if is_instance_valid(boss) else 0
	return _check(run.outcome == Run.Outcome.WON, "The mine can be cleared with %s's automatically cast spells (boss HP %d)"
		% [run._player.hero_id, remaining])
