extends "res://tests/m4_1_smoke.gd"

var steps := [
	[Vector3.ZERO, []], [Vector3.RIGHT, [KEY_D]], [Vector3.LEFT, [KEY_A]],
	[Vector3.FORWARD, [KEY_W]], [Vector3.BACK, [KEY_S]],
	[Vector3(1, 0, 1).normalized(), [KEY_D, KEY_S]],
	[Vector3(-1, 0, 1).normalized(), [KEY_A, KEY_S]],
	[Vector3(1, 0, -1).normalized(), [KEY_D, KEY_W]],
	[Vector3(-1, 0, -1).normalized(), [KEY_A, KEY_W]],
]

func _verify() -> void:
	node_added.connect(_set_benchmark_seed)
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	change_scene_to_file(scene_path)
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(FULL_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var player := run.get_node(^"Player") as Node3D
	var director := run.get_node(^"Enemies") as SpawnDirector
	var starting_spells := run.progression.equipped_spells()
	var last_lit := 0
	var altar_seconds: Array[float] = []
	var beacons: Array[int] = []
	var first_upgrade_ticks: Array[int] = []
	run.upgrade_offered.connect(func() -> void:
		if first_upgrade_ticks.is_empty():
			first_upgrade_ticks.append(run.elapsed_ticks))
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 16000:
		if paused:
			await process_frame
			_choose_card(run)
			await process_frame
			continue
		var target := Vector3.ZERO
		var holding := false
		if run.boss_spawned:
			var delta := player.position - run.boss.position
			target = run.boss.position + delta.normalized() * 3.35
		else:
			var objective := run.objective
			if not objective.carrying and objective.station.lit:
				await _hold_keys([KEY_SPACE], 1)
				continue
			if objective.carrying and objective.near_station:
				await _hold_keys([KEY_SPACE], 1)
				continue
			holding = not objective.carrying
			target = objective.lamp.position if holding else objective.station.position
		var keys: Array[Key] = []
		keys.assign(_step(run, player.position, target, holding, director.get_children(), player.move_speed))
		await _hold_keys(keys, 12)
		if run.objective.lit_count > last_lit:
			last_lit = run.objective.lit_count
			altar_seconds.append(snappedf(run.elapsed_ticks / 60.0, 0.1))
			for index in run.objective.stations.size():
				if run.objective.stations[index].lit and index + 1 not in beacons:
					beacons.append(index + 1)
			print("Lit %d/3, HP %d, time %.1f, level %d" % [
				last_lit, run.health.current_health, run.elapsed_ticks / 60.0, run.progression.level])
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BattleConfig.PATH))
	var report := {
		"scene": run.scene_file_path,
		"config_version": config.version,
		"config_fingerprint": BattleConfig.fingerprint(),
		"seed": run.run_seed,
		"starting_spells": starting_spells,
		"result": Run.Outcome.keys()[run.outcome],
		"first_upgrade_s": -1.0 if first_upgrade_ticks.is_empty() else snappedf(first_upgrade_ticks[0] / 60.0, 0.1),
		"beacons": beacons,
		"altars_s": altar_seconds,
		"elapsed_s": snappedf(run.elapsed_ticks / 60.0, 0.1),
		"defeat_source": str(run.get("defeat_source")) if run.outcome == Run.Outcome.DEFEATED else "",
	}
	print(JSON.stringify(report))
	quit(0)

func _set_benchmark_seed(node: Node) -> void:
	if node is Run:
		node.run_seed = int(OS.get_environment("ROUGUE_BENCHMARK_SEED"))

func _choose_card(run: Run) -> void:
	var offer := run.progression.offer_options
	var index := 0
	if run.health.current_health < run.health.max_health - 9 and Progression.VITALITY in offer:
		index = offer.find(Progression.VITALITY)
	_click_button(current_scene.get_node(CARDS).get_node("Option%d" % (index + 1)) as Button)

func _step(run: Run, origin: Vector3, goal: Vector3, holding: bool, enemies: Array[Node], speed: float) -> Array:
	var best := -INF
	var keys: Array
	for entry: Array in steps:
		var direction: Vector3 = entry[0]
		var ahead := origin + direction * speed * 0.48
		ahead.x = clampf(ahead.x, -12.65, 12.65)
		ahead.z = clampf(ahead.z, -7.65, 7.65)
		var score := -0.62 * ahead.distance_to(goal)
		if holding and origin.distance_to(goal) > 1.2 and ahead.distance_to(goal) < 1.17:
			score += 0.4
		for enemy: Node3D in enemies:
			if enemy is Charger and enemy.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
				var here := Vector2(ahead.x, ahead.z)
				var start := Vector2(enemy.position.x, enemy.position.z)
				var end: Vector2 = start + Vector2(enemy._heading.x, enemy._heading.z) * enemy._distance_left
				if not start.is_equal_approx(end):
					var gap := here.distance_to(Geometry2D.get_closest_point_to_segment(here, start, end))
					score -= maxf(0.0, 0.85 - gap) * 3.6
			elif not enemy is RangedEnemy and not enemy is Charger:
				var gap := ahead.distance_to(enemy.position.move_toward(ahead, enemy.move_speed * 0.38))
				score -= maxf(0.0, 0.85 - gap) * 3.5
			if enemy is Gatekeeper and enemy._circle.visible:
				var mark: Vector3 = enemy._circle.global_position
				mark.y = 0.0
				score -= maxf(0.0, 1.6 - ahead.distance_to(mark)) * 4.0
		for bolt: Node3D in run.combat.hostile_bolts.get_children():
			var here := Vector2(ahead.x, ahead.z)
			var start := Vector2(bolt.position.x, bolt.position.z)
			var end: Vector2 = start + Vector2(bolt.basis.z.x, bolt.basis.z.z) * 2.2
			var gap := here.distance_to(Geometry2D.get_closest_point_to_segment(here, start, end))
			score -= maxf(0.0, 0.47 - gap) * 4.0
		if score > best:
			best = score
			keys = entry[1]
	return keys
