extends "res://tests/m4_2_playthrough.gd"
## Copy this same script to the baseline checkout. No forced damage, XP or positions.
const Setup = preload("res://game/run/run_setup.gd")
var avoid_bombs := "--avoid-bombs" in OS.get_cmdline_user_args()
const SEEDS := [8042, 96127, 713, 1729, 42042]


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var modes := [BattleConfig.HARD, BattleConfig.NORMAL, BattleConfig.NIGHTMARE, BattleConfig.EASY]
	var seeds := SEEDS
	if "--high" in OS.get_cmdline_user_args():
		modes = [BattleConfig.HARD, BattleConfig.NIGHTMARE]
	if "--validation" in OS.get_cmdline_user_args():
		seeds = range(20001, 20011)
	for mode in modes:
		for seed_id in seeds:
			await _measure(mode, seed_id)
			current_scene._return_to_menu()
			await process_frame
	quit(_failures)


func _measure(mode: StringName, seed_id: int) -> void:
	var level := Setup.TRIAL if mode == BattleConfig.EASY else Setup.WASTELAND
	var pick := Setup.player_pick(&"lamplighter", BattleConfig.VOLT)
	current_scene.select_difficulty(mode)
	current_scene._start_run(Setup.new(level, seed_id, {1: pick}, mode))
	var run := current_scene.active_run as Run
	var player := run._player
	var objective := run.objective
	var damage := {}
	var choices := []
	var first_hit := []
	var trace := []
	if "--trace" in OS.get_cmdline_user_args():
		objective.guards_requested.connect(func(_point: Vector3, number: int):
			trace.append([run.elapsed_ticks, "charge", number, run.health.current_health]))
		objective.station_lit.connect(func(station: Node3D):
			trace.append([run.elapsed_ticks, "lit", objective.stations.find(station) + 1, run.health.current_health]))
		run.health.damaged.connect(func(amount: int, source: StringName):
			var phase := "boss" if run.boss_spawned else ("charge" if objective.charging else "travel")
			trace.append([run.elapsed_ticks, phase, source, amount, run.health.current_health]))
	run.health.damaged.connect(func(amount: int, source: StringName):
		if first_hit.is_empty():
			first_hit.append(run.elapsed_ticks)
		damage[source] = damage.get(source, 0) + amount)
	var loops := 0
	while run.outcome == Run.Outcome.ACTIVE and loops < 4000:
		loops += 1
		if paused:
			await process_frame
			var options := run.progression.offer_options
			var index := options.find(Progression.VITALITY) if run.health.current_health < run.health.max_health - 9 else -1
			if index < 0:
				for i in options.size():
					if options[i] != Progression.HASTE and options[i] != BattleConfig.ICE:
						index = i
						break
			if index < 0 or run.progression.offer_id == 0:
				push_error("Unexpected offer or pause")
				quit(1)
				return
			choices.append([run.elapsed_ticks, options[index]])
			current_scene._choose_upgrade(index)
			await process_frame
			continue
		var target: Vector3
		var holding := false
		if run.boss_spawned:
			target = run.boss.position + (player.position - run.boss.position).normalized() * 3.35
		elif (objective.carrying and objective.near_station) or (not objective.carrying and objective.station.lit):
			await _hold_keys([KEY_SPACE], 1)
			continue
		else:
			holding = not objective.carrying
			target = objective.lamp.position if holding else objective.station.position
		if avoid_bombs:
			# Start moving when a moth approaches the lamp. Waiting for the fuse alone
			# leaves too little time to cross its full radius from the middle.
			var closest := 3.5
			for foe in run._director.get_children():
				if foe.config_id != BattleConfig.BOMBER:
					continue
				var gap := player.position.distance_to(foe.position)
				if gap < closest:
					closest = gap
					target = player.position + (player.position - foe.position).normalized() * 2.0
					holding = false
		var keys: Array[Key] = []
		keys.assign(_step(run, player.position, target, holding, run._director.get_children(), player.move_speed))
		await _hold_keys(keys, 12)
	if run.outcome == Run.Outcome.ACTIVE:
		_failures += 1
	if not trace.is_empty():
		print("TRACE ", JSON.stringify({"seed": seed_id, "mode": mode, "events": trace,
			"boss": run.stats.boss_tick, "interruptions": objective.charge_interruptions}))
	print("BALANCE ", JSON.stringify({"avoid_bombs":avoid_bombs, "mode":mode, "seed":run.run_seed, "config":BattleConfig.fingerprint(),
		"result":Run.Outcome.keys()[run.outcome], "ticks":run.elapsed_ticks, "lit":objective.lit_count,
		"hp":run.health.current_health, "level":run.progression.level, "hits":run.health.hits_taken,
		"first_hit":first_hit.front() if first_hit else -1, "damage":damage, "choices":choices}))
