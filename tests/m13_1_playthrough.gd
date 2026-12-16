extends SceneTree
## Fixed route comparison. No overrides to health, combat, spawn director or charge.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
var profile := "user://crossing-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true)
	_play.call_deferred()


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var number := int(OS.get_environment("ROUGUE_CAVE_SEED"))
	if not number:
		number = 9413
	var escort := OS.get_environment("ROUGUE_CAVE_DIRECT") != "1"
	var pick := S.player_pick(S.Heroes.LAMPLIGHTER, S.Heroes.DEFAULT_SECONDARY)
	app._arrivals_seen[S.CAVERN] = true
	app._start_run(S.new(S.CAVERN, number, {S.HOST_ID:pick}, S.Config.NORMAL))
	var run := app.active_run as Run
	var obj := run.objective
	var swarm := run.fireflies
	var choices := 0
	var ticks := []
	var valid := true
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 10800:
		while paused and run.progression.offer_id > 0 and choices < 80:
			var offer := run.progression.offer_id
			app._choose_upgrade(0)
			# Consecutive level-ups refresh the controls on the next idle frame.
			await process_frame
			if run.progression.offer_id == offer:
				push_error("Offer not accepted: %d" % offer)
				valid = false
				break
			choices += 1
		if paused:
			valid = false
			break
		var stage := obj.lit_count
		if stage > ticks.size():
			ticks.append(run.elapsed_ticks)
		var pos := run._player.position
		var time := float(run.elapsed_ticks) / 60.0
		var target := Vector3.ZERO
		if stage >= 3:
			target = Vector3(9.8 + 3.35 * cos(1.75 * time), 0, 2.45 * sin(1.75 * time))
		elif not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
			target = pos
		elif not obj.carrying:
			target = obj.station.position + Vector3(1.43 * cos(2 * time), 0, 0.88 * sin(2 * time))
		elif escort and stage > 0 and swarm.step < 2:
			target = swarm.target()
		else:
			target = obj.stations[stage].position
			if pos.distance_to(target) < 0.28:
				run.request_lamp_toggle()
		var delta := target - pos
		run.touch_movement = Vector2(delta.x, delta.z).normalized()
		await physics_frame
	var earned := int(app._profile.mastery.get("cavern", 0))
	valid = valid and earned == int(run.outcome == Run.Outcome.WON and swarm.record.deliveries == 2)
	print("CROSSING ", JSON.stringify({"seed":number,"escort":escort,"stage_ticks":ticks,"elapsed":run.elapsed_ticks,
		"hp":run.health.current_health,"kills":run.defeated_count,"picks":choices,"swarm":swarm.record, "patrol":run.stats.get("patrol", {}),
		"outcome":Run.Outcome.keys()[run.outcome],"rank":earned}))
	app._return_to_menu()
	await process_frame
	OS.delay_msec(200)
	quit(0 if valid else 1)
