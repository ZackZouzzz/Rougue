extends "res://tests/m9_1_playthrough.gd"
## Normal full rounds. No overrides to HP, enemies, timers or boss AI.

const ROUTES := ["hold", "copper", "exit", "knot", "bridge", "tower"]
const Shooter = preload("res://game/world/ranged_enemy.gd")
const Bomber = preload("res://game/world/bomber.gd")
var direct := OS.get_environment("ROUGUE_DIRECT") == "1"
var bait := OS.get_environment("ROUGUE_BAIT") == "1"
var interrupted := 0


func _verify() -> void:
	node_added.connect(func(node: Node):
		if node is Run:
			node.run_seed = _seed_value)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var clears := {}
	for value in SEEDS:
		_seed_value = value
		for route in (["bridge"] if bait else ROUTES):
			if await _route(route):
				clears[route] = int(clears.get(route, 0)) + 1
			current_scene._return_to_menu()
			await process_frame
	if bait:
		_check(interrupted > 0, "Charge interrupts in normal play %d" % interrupted)
	else:
		_check(direct or clears.size() == ROUTES.size(), "Route wins %s" % [clears])
	print("M9.2 playthrough finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _route(route: String) -> bool:
	var app := current_scene
	var ferry := route in ["tower", "bridge"]
	app.menu_loadout.show_choices(app._profile, Heroes.NIGHTWATCH if bait else Heroes.LAMPLIGHTER, Config.VOLT)
	app.charm_menu.item_selected.emit(1 if route == "copper" else (2 if route == "knot" else 0))
	_click_button(app.entrance.actions.ferry if ferry else app.entrance.actions.wasteland)
	await process_frame
	var run := app.active_run as Run
	var obj := run.objective
	var placed_at := -1
	var placements := []
	while run.elapsed_ticks < 11000 and run.outcome == Run.Outcome.ACTIVE:
		if paused:
			app._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var goal := pos
		if run.boss_spawned and is_instance_valid(run.boss):
			goal = _orbit(run, pos)
			if bait:
				var until := posmod(150 - run.elapsed_ticks + int(run.stats.boss_tick), 480)
				if until <= 200 and until > 26:
					var to_boss := (run.boss.position - obj.stations[Ferry.TOWER].position).normalized()
					goal = run.boss.position - to_boss * 2.4
					if goal.x < 2.0:
						goal = run.boss.position + to_boss * 2.4
				elif until <= 26 and run.ferry.beam.covers(pos, 0.45):
					var line := run.ferry.beam.end - run.ferry.beam.origin
					goal = pos + line.normalized().rotated(Vector3.UP, PI / 2.0 if pos.z > 0.0 else -PI / 2.0)
		elif not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif obj.carrying:
			var index := obj.lit_count
			if ferry:
				index = Ferry.TERMINAL if index > 0 else (Ferry.BRIDGE if route == "bridge" else Ferry.TOWER)
			goal = obj.stations[index].position
			if ferry and index == Ferry.TERMINAL and pos.x < 1.9:
				var lane := Ferry.BRIDGE_Z if route == "bridge" else Ferry.FORD_Z
				goal = Vector3(-2.15 if pos.x < -1.6 and absf(pos.z - lane) > 0.18 else 2.55, 0, lane)
			elif pos.distance_to(goal) < 0.08:
				placed_at = run.elapsed_ticks
				placements.append(index)
				run.request_lamp_toggle()
				goal = pos
		else:
			var time := (run.elapsed_ticks - placed_at) / 60.0
			var center := obj.lamp.position
			var side := -1.0 if center.x > 0.0 else 1.0
			var radius := (0.52 if ferry else 1.6) if direct else 2.25
			goal = center + Vector3(side * sin(time * 1.33), 0, cos(time * 1.33)) * radius
			if route in ["exit", "knot"] and time > 2.5 and time < 6.5:
				goal = center + Vector3.RIGHT * side * (obj.field_radius + 0.65)
		if not direct and not run.boss_spawned and pos.distance_to(goal) > 0.4:
			goal = _avoid(run, pos, goal)
		var direction := goal - pos
		run.touch_movement = (Vector2(direction.x, direction.z) * 10.0).limit_length()
		await _wait_ticks(4)
	var charm := run.health.charm
	if bait:
		interrupted += run.ferry.beam.interrupts
	print("ROUTE_RUN ", JSON.stringify({"seed": run.run_seed, "route": route, "hp": run.health.current_health,
		"result": Run.Outcome.keys()[run.outcome], "station_order": placements, "timing": charm.stations,
		"charge": run.stats.stations, "hits": run.stats.damage_by_source, "crossing_hp": run.stats.crossing_hp,
		"seconds": snappedf(run.elapsed_ticks / 60.0, 0.01), "boss_seconds": snappedf(run.boss_seconds(), 0.01),
		"uses": charm.uses, "total": charm.total, "shots": run.ferry.beam.shots if ferry else 0,
		"interrupts": run.ferry.beam.interrupts if ferry else 0}))
	_check(run.run_seed == _seed_value and (route != "tower" or run.ferry.beam.shots == 0), "Seed and withdrawal")
	return run.outcome == Run.Outcome.WON


func _avoid(run: Run, pos: Vector3, goal: Vector3) -> Vector3:
	var enemies := run._director.get_children()
	var bolts := run.combat.hostile_bolts.get_children()
	var best := -INF
	var choice := goal
	var direct_step := pos.move_toward(goal, 0.96)
	for i in 13:
		var next := direct_step if i == 0 else pos + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 12) * 0.96
		var edge := run._arena.half_size - Vector2.ONE * 0.28
		next.x = clampf(next.x, -edge.x, edge.x)
		next.z = clampf(next.z, -edge.y, edge.y)
		if run.ferry and absf(next.x) < 1.84 and (absf(next.z - Ferry.FORD_Z) > 0.68
				and (not run.ferry.bridge_open or absf(next.z - Ferry.BRIDGE_Z) > 0.68)):
			continue
		var score := -next.distance_to(goal)
		for enemy in enemies:
			var from: Vector3 = enemy.position
			if enemy is Bomber:
				score -= maxf(0.0, enemy.explosion_radius + 0.25 - next.distance_to(from)) * (7.0 if enemy.fuse_left > 0 else 1.3)
				continue
			var to := from
			if enemy is Charger and enemy.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
				to += enemy._heading * enemy._distance_left
			elif enemy is Shooter and enemy.aim_length() > 0.0:
				to += enemy.basis.z * enemy.aim_length()
			if from != to:
				var close := Geometry3D.get_closest_point_to_segment(next, from, to)
				score -= maxf(0.0, 0.89 - next.distance_to(close)) * 4.0
			else:
				score -= maxf(0.0, 1.52 - next.distance_to(from)) * 4.2
		for bolt in bolts:
			var end: Vector3 = bolt.position + bolt.basis.z * 2.75
			var close := Geometry3D.get_closest_point_to_segment(next, bolt.position, end)
			score -= maxf(0.0, 0.62 - next.distance_to(close)) * 5.0
		if score > best:
			best = score
			choice = next
	return choice
