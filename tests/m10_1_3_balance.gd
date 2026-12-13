extends "res://tests/m10_1_1_balance.gd"
## Run unchanged on both builds. Pass -- --orbit to walk a fixed loop for one minute.
const LOOP := [Vector3(4,0,0), Vector3(3,0,3), Vector3(0,0,4), Vector3(-3,0,3),
	Vector3(-4,0,0), Vector3(-3,0,-3), Vector3(0,0,-4), Vector3(3,0,-3)]
var census: Dictionary
var previous: Vector3


func _measure(mode: StringName, seed_id: int) -> void:
	census = {"mode":mode, "seed":seed_id, "samples":0, "moving":0, "chase":0, "rear":0,
		"peak":0, "peak_rear":0, "special":0, "busy":0, "max_busy":0, "at_least_20":0}
	previous = Vector3.ZERO
	if "--orbit" in OS.get_cmdline_user_args():
		await _orbit(mode, seed_id)
	else:
		await super._measure(mode, seed_id)
	var run := current_scene.active_run as Run
	census.ticks = run.elapsed_ticks
	census.hp = run.health.current_health
	census.hits = run.health.hits_taken
	census.config = BattleConfig.fingerprint()
	print("PACK ", JSON.stringify(census))


func _orbit(mode: StringName, seed_id: int) -> void:
	var pick := Setup.player_pick(&"lamplighter", BattleConfig.VOLT)
	current_scene.select_difficulty(mode)
	var level := Setup.TRIAL if mode == BattleConfig.EASY else Setup.WASTELAND
	current_scene._start_run(Setup.new(level, seed_id, {1: pick}, mode))
	var run := current_scene.active_run as Run
	var waypoint := 0
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 3600:
		if paused:
			await process_frame
			current_scene._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		if pos.distance_to(LOOP[waypoint]) < 0.95:
			waypoint = (waypoint + 1) % LOOP.size()
		var keys: Array[Key] = []
		keys.assign(_step(run, pos, LOOP[waypoint], false, [], run._player.move_speed))
		await _hold_keys(keys, 12)


func _hold_keys(keys: Array[Key], ticks: int) -> void:
	var run := current_scene.active_run as Run
	if ticks == 12 and not run.boss_spawned:
		var pos := run._player.position
		var movement := pos - previous
		previous = pos
		var moving := movement.length() > 0.1
		var chase := 0
		var rear := 0
		var busy := 0
		for foe: Chaser in run._director.get_children():
			if foe.health <= 0:
				continue
			if foe.config_id in [BattleConfig.CHASER, &"enemy_heavy_chaser"]:
				chase += 1
				var offset := foe.position - pos
				if moving and offset.length_squared() <= 49 and movement.dot(offset) < 0:
					rear += 1
			elif foe.config_id in [BattleConfig.CHARGER, BattleConfig.SHOOTER, BattleConfig.BOMBER]:
				census.special += 1
				if foe is Charger and foe.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
					busy += 1
		census.samples += 1
		census.moving += int(moving)
		census.chase += chase
		census.peak = maxi(census.peak, chase)
		census.at_least_20 += int(chase >= 20)
		census.rear += rear
		census.peak_rear = maxi(census.peak_rear, rear)
		census.busy += busy
		census.max_busy = maxi(census.max_busy, busy)
	await super._hold_keys(keys, ticks)
