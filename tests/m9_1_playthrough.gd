extends "res://tests/m6_3_smoke.gd"
## Identical starting equipment, walk targets, station centers and upgrade policy. No combat overrides.

const Branch = preload("res://game/content/frost_branch.gd")
const Mine = preload("res://game/world/mine_arena.gd")
const Charger = preload("res://game/world/charger.gd")
const Gatekeeper = preload("res://game/world/gatekeeper.gd")
const SEEDS := [96127, 3202, 713, 8042, 142]
var _seed_value: int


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
		for index in Branch.IDS.size():
			var branch: StringName = Branch.IDS[index]
			if await _play(index):
				clears[branch] = int(clears.get(branch, 0)) + 1
			current_scene._return_to_menu()
			await process_frame
	_check(clears.size() == 3, "Full combat clears by branch %s" % [clears])
	print("M9.1 playthrough finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _play(index: int) -> bool:
	var app := current_scene
	_click_button(app.entrance.actions.lone)
	await process_frame
	_click_button(app.challenge_picker.cards[index])
	_click_button(app.challenge_picker.confirm)
	await process_frame
	var run := app.active_run as Run
	var obj := run.objective
	var retreat := -1
	var picks := []
	var placements := []
	while run.elapsed_ticks < 18000 and run.outcome == Run.Outcome.ACTIVE:
		if paused:
			if not _check(app._shown_offer > 0, "Upgrade available"):
				return false
			picks.append(run.progression.offer_options[0])
			app._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var goal := pos
		if run.boss_spawned and is_instance_valid(run.boss):
			goal = _orbit(run, pos)
		elif not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif obj.carrying:
			goal = obj.station.position
			if pos.distance_to(goal) < 0.05:
				placements.append(obj.stations.find(obj.station))
				run.request_lamp_toggle()
				goal = pos
		else:
			goal = obj.lamp.position
			var time := obj.charged_ticks / 60.0
			if obj.station == obj.stations[Mine.JUNCTION]:
				if retreat < 0:
					retreat = run.elapsed_ticks
				if run.elapsed_ticks - retreat < 244 and run.stats.junction_refractions == 0:
					goal += Vector3.LEFT * (obj.field_radius + 0.60)
			elif obj.station == obj.stations[Mine.GALLERY]:
				goal.x += 1.7 * sin(time * 1.35)
			else:
				goal += Vector3(1.65 * cos(time), 0, 1.65 * sin(time))
		var steer := goal - pos
		run.touch_movement = (Vector2(steer.x, steer.z) * 10.0).limit_length()
		await _wait_ticks(4)
	var combat := run.combat.elemental
	print("LONE_RUN ", JSON.stringify({"seed": run.run_seed, "branch": run.setup.frost_branch,
		"outcome": Run.Outcome.keys()[run.outcome], "hp": run.health.current_health,
		"hits": combat.frost_hits, "casts": combat.frost_casts, "junction": run.stats.junction_refractions,
		"seconds": snappedf(run.elapsed_ticks / 60.0, 0.01), "boss_seconds": snappedf(run.boss_seconds(), 0.01),
		"picks": picks, "placed": placements, "lamps": obj.lit_count, "damage": run.stats.damage_by_source}))
	_check(run.run_seed == _seed_value and run.setup.frost_branch == Branch.IDS[index]
		and run.progression.equipped_spells() == [Config.ICE], "Fixed seed and single Frost Needle")
	return run.outcome == Run.Outcome.WON


func _orbit(run: Run, pos: Vector3) -> Vector3:
	var boss := run.boss as Gatekeeper
	var orbit := boss.position + (pos - boss.position).normalized().rotated(Vector3.UP, 0.5) * 3.7
	var best := -INF
	var goal := pos
	var enemies := run._director.get_children()
	var shots := run.combat.hostile_bolts.get_children()
	# Compare reachable steps, prioritizing red circles and locked lanes.
	var edge := run._arena.half_size - Vector2.ONE * 0.38
	for i in 12:
		var step := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12)
		var next := pos + step * 1.05
		if run.mine != null:
			next.x = clampf(next.x, 5.36, 10.84)
			next.z = clampf(next.z, -6.82, 6.82)
		else:
			next.x = clampf(next.x, 1.9 if run.ferry != null else -edge.x, edge.x)
			next.z = clampf(next.z, -edge.y, edge.y)
		var score := -next.distance_to(orbit)
		if run.ferry != null and run.ferry.beam.remaining > 0 and run.ferry.beam.covers(next, 0.35):
			score -= 7.0
		if boss._circle.visible:
			score -= maxf(0.0, boss.slam_radius + 0.45 - next.distance_to(boss._circle.global_position)) * 9.0
		for enemy in enemies:
			if enemy is Charger and enemy.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
				var lane: Vector3 = enemy.position + enemy._heading * enemy._distance_left
				var close := Geometry3D.get_closest_point_to_segment(next, enemy.position, lane)
				score -= maxf(0.0, enemy.hit_radius + 0.4 - next.distance_to(close)) * 7.0
			else:
				score -= maxf(0.0, 1.32 - next.distance_to(enemy.position)) * 3.5
		for bolt in shots:
			var end: Vector3 = bolt.position + bolt.basis.z * 3.2
			var close := Geometry3D.get_closest_point_to_segment(next, bolt.position, end)
			score -= maxf(0.0, 0.61 - next.distance_to(close)) * 4.0
		if score > best:
			best = score
			goal = next
	return goal
