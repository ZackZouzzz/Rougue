extends "res://tests/m4_1_smoke.gd"

var steps := [
	[Vector3.ZERO, []], [Vector3.RIGHT, [KEY_D]], [Vector3.LEFT, [KEY_A]],
	[Vector3.FORWARD, [KEY_W]], [Vector3.BACK, [KEY_S]],
	[Vector3(1, 0, 1).normalized(), [KEY_D, KEY_S]],
	[Vector3(-1, 0, 1).normalized(), [KEY_A, KEY_S]],
	[Vector3(1, 0, -1).normalized(), [KEY_D, KEY_W]],
	[Vector3(-1, 0, -1).normalized(), [KEY_A, KEY_W]],
]

## v1.10.0 review only. Derived from tests/m4_2_playthrough.gd. See README.md for routes.
var route := OS.get_environment("ROUGUE_REVIEW_ROUTE")
# Optional M8.3 comparison. The default route and its scoring remain unchanged.
var dodge_aim := OS.get_environment("ROUGUE_REVIEW_DODGE") == "1"
var shots := OS.get_environment("ROUGUE_REVIEW_SHOTS")
var captures := {}
var cards := 0
var refractions := 0
var junction_refracts := 0
var prev_tick := 0
var retreat_at := -1
var run_for_probe: Run

func _physics_process(_dt: float) -> bool:
	if is_instance_valid(run_for_probe) and is_instance_valid(run_for_probe.objective):
		var lamp := run_for_probe.objective
		if lamp._next_refract_tick > prev_tick:
			prev_tick=lamp._next_refract_tick
			refractions += 1
			if absf(lamp.lamp.position.x) < 0.6:
				junction_refracts += 1
	return false

func _use_normal_difficulty(app: Node) -> void:
	if OS.get_environment("ROUGUE_REVIEW_TOUCH")=="1":
		app._use_touch=true
	if not route.begins_with("easy"):
		super._use_normal_difficulty(app)

func _capture(tag: String) -> void:
	if shots.is_empty() or captures.has(tag):
		return
	captures[tag]=true
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(route+"-"+tag+".png"))

func _verify() -> void:
	if route not in ["easydirect", "normaldirect", "easycircle", "easyfull", "full", "ferrybridge",
			"ferrytower", "mine", "mineback", "directmine"] or not OS.get_environment("ROUGUE_BENCHMARK_SEED").is_valid_int():
		push_error("Set ROUGUE_REVIEW_ROUTE and ROUGUE_BENCHMARK_SEED per the review README.")
		quit(1)
		return
	node_added.connect(_set_benchmark_seed)
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	change_scene_to_file(scene_path)
	await scene_changed
	await process_frame
	var app := current_scene

	var hero := StringName(OS.get_environment("ROUGUE_BENCHMARK_HERO"))
	if hero == &"thundercaller":
		app._profile.unlock_hero(hero)
	if hero != &"":
		app.menu_loadout.show_choices(app._profile, hero, &"")
	await process_frame
	await _capture("menu")
	if route.contains("mine"):
		_click_button(app.mine_button)
	elif route.contains("full"):
		_click_button(app.full_button)
	elif route.contains("ferry"):
		_click_button(app.ferry_button)
	else:
		_click_button(app.start_button)
	var run := current_scene.get_node(RUN_PATH) as Run
	run_for_probe=run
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
			await _capture("pick")
			cards += 1
			_choose_card(run)
			await process_frame
			continue
		var t := run.elapsed_ticks / 60.0
		if not shots.is_empty():
			if t >= 0.4: _capture("start")
			if t >= 6: _capture("6")
			if t >= 16: _capture("16")
			if t >= 12: _capture("12")
			if t >= 24: _capture("24")
			if retreat_at>0 and run.elapsed_ticks>=retreat_at+8: _capture("at")
			if junction_refracts>0: _capture("refract")
			if retreat_at>0 and run.elapsed_ticks>=retreat_at+132: _capture("out")
			if t >= 26: _capture("26")
			if t >= 34: _capture("34")
			if run.boss_spawned: _capture("boss")
			if t >= 72: _capture("72")
		if not shots.is_empty() and run.mine!=null and run.elapsed_ticks%60<13:
			print("t=%.1f x=%.2f z=%.2f hp=%s" % [t, player.position.x, player.position.z, run.health.current_health])
		var target := Vector3.ZERO
		var holding := false
		if route == "easycircle" and t < 32:
			target = Vector3(2.2 * cos(t * 0.8), 0, 2.2 * sin(t * 0.8))
		elif run.boss_spawned and run.mine==null:
			target = run.boss.position + (player.position - run.boss.position).normalized() * 3.35
		elif run.boss_spawned:
			var delta := player.position - run.boss.position
			if run.boss.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
				target = player.position + run.boss._heading.rotated(Vector3.UP, PI / 2.0) * 2.3
				if target.x < 5.45 or target.x > 10.65 or absf(target.z) > 6.55:
					target = 2.0 * player.position - target
			else:
				target = run.boss.position + delta.normalized().rotated(Vector3.UP, 0.67) * 3.0
				target.x = clampf(target.x, 5.5, 10.65)
				target.z = clampf(target.z, -6.55, 6.55)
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
			if route=="mineback" and holding and objective.station == objective.stations[1]:
				if retreat_at<0:
					retreat_at=run.elapsed_ticks
				if run.elapsed_ticks-retreat_at<246 and junction_refracts==0:
					target=objective.lamp.position + Vector3.LEFT * (objective.field_radius+0.65)
					holding=false
			if run.ferry!=null and not holding:
				var bridge := route=="ferrybridge"
				var depth := -1.85 if bridge else 3.10
				if objective.lit_count==0:
					target = objective.stations[0 if bridge else 1].position
				elif player.position.x < -1.6 and absf(player.position.z-depth) > 0.44:
					target = Vector3(-2.16,0,depth)
				elif player.position.x < 1.83:
					target = Vector3(2.45,0,depth + (0.57 if bridge else 0.0))
				else:
					target = objective.stations[2].position
		var keys: Array[Key] = []
		keys.assign(_step(run, player.position, target, holding, director.get_children(), player.move_speed))
		if (route=="mineback" and retreat_at>0 and run.elapsed_ticks-retreat_at<246 and junction_refracts==0) or route.contains("direct") or (route=="easycircle" and t<32):
			keys.clear()
			var d := target-player.position
			if absf(d.x)>0.22: keys.append(KEY_D if d.x>0 else KEY_A)
			if absf(d.z)>0.22: keys.append(KEY_S if d.z>0 else KEY_W)
		await _hold_keys(keys, 12)
		if run.objective.lit_count > last_lit:
			last_lit = run.objective.lit_count
			altar_seconds.append(snappedf(run.elapsed_ticks / 60.0, 0.1))
			for index in run.objective.stations.size():
				if run.objective.stations[index].lit and index + 1 not in beacons:
					beacons.append(index + 1)
			print("Lit %d/%d, HP %d, time %.1f, level %d" % [
				last_lit, run.objective.stations.size(), run.health.current_health, run.elapsed_ticks / 60.0, run.progression.level])
	await process_frame
	await process_frame
	await _capture("end")
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BattleConfig.PATH))
	var report := {
		"scene": run.scene_file_path,
		"route": route, "difficulty": run.setup.difficulty_id, "cards":cards, "level":run.progression.level,
		"interrupt":run.objective.charge_interruptions,"kills":run.defeated_count,"react":run.combat.reaction_count,
		"refractions":refractions,"junction":junction_refracts,
		"crossing":run.ferry.first_crossing if run.ferry!=null else "",
		"hero": run._player.hero_id,
		"remaining_hp": run.health.current_health,
		"boss_hp": run.boss.health if is_instance_valid(run.boss) else -1,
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
	if "stats" in run:
		report["stats"] = run.stats
		report["dodge_aim"] = dodge_aim
	print(JSON.stringify(report))
	quit(1 if run.outcome == Run.Outcome.ACTIVE else 0)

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
		if run.mine != null and not run.mine._clear(Vector2(origin.x, origin.z), Vector2(ahead.x, ahead.z)):
			score -= 4.0
		if holding and origin.distance_to(goal) > 1.2 and ahead.distance_to(goal) < 1.17:
			score += 0.4
		for enemy: Node3D in enemies:
			if dodge_aim and enemy is RangedEnemy and enemy.aim_length() > 0.0:
				var start := Vector2(enemy.position.x, enemy.position.z)
				var end: Vector2 = start + Vector2(enemy.basis.z.x, enemy.basis.z.z) * enemy.aim_length()
				var here := Vector2(ahead.x, ahead.z)
				var distance := here.distance_to(Geometry2D.get_closest_point_to_segment(here, start, end))
				score -= maxf(0.0, 0.65 - distance) * 3.0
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
				score -= maxf(0.0, (enemy.slam_radius + 0.32 if run.mine!=null else 1.6) - ahead.distance_to(mark)) * 4.0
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
