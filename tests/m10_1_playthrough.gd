extends "res://tests/m6_3_smoke.gd"
## Fixed-seed runs with ordinary movement, guards, damage, auto-casts and card picks.

const Salt = preload("res://game/world/salt_arena.gd")


var scenario := 8042

func _verify() -> void:
	node_added.connect(func(node: Node):
		if node is Run:
			node.run_seed = scenario)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	for seed_id in [8042, 96127, 713]:
		scenario = seed_id
		await _play(Heroes.TIDEKEEPER)
		current_scene._return_to_menu()
		await process_frame
	print("M10.1 playthrough finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _play(hero: StringName) -> bool:
	var app := current_scene
	_click_button(app.entrance.actions.tide)
	await process_frame
	var run := app.active_run as Run
	if not _check(run != null and run.salt != null and run._player.hero_id == hero, "Enter salt flats with %s" % hero):
		return false
	var salt := run.salt
	var obj := run.objective
	var banked := 0
	var returned := false
	while run.elapsed_ticks < 14400 and run.outcome == Run.Outcome.ACTIVE:
		if paused:
			if not _check(app._shown_offer > 0, "Auto-caster can select an upgrade"):
				return false
			app._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var target := pos
		if not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif obj.lit_count < 3:
			var index := obj.lit_count
			var station := obj.stations[index]
			target = station.position
			if index == salt.side and not salt.demonstration and salt.phase in [Salt.Phase.WARNING, Salt.Phase.FLOOD]:
				# A larger lamp may still cover the near edge of the causeway.
				target.z = signf(target.z) * clampf(absf(station.position.z) - obj.field_radius - 0.65, -1.1, 1.0)
				if index == Salt.NORTH and salt.phase == Salt.Phase.FLOOD and banked == 0:
					banked = station.charged_ticks
					_check(Salt.basin(pos) == Salt.WEST and banked > 0, "Walk to safety before the first real wave")
			elif obj.carrying and pos.distance_to(target) < 0.16:
				run.request_lamp_toggle()
			elif not obj.carrying:
				if index == Salt.NORTH and banked > 0 and station.charged_ticks > banked:
					returned = true
				var orbit := (pos - station.position).normalized()
				if orbit.is_zero_approx():
					orbit = Vector3.RIGHT
				target += orbit.rotated(Vector3.UP, 0.6) * 2.0
		elif is_instance_valid(run.boss):
			var path := Vector2((pos.x - 8.1) / 2.45, pos.z / 5.5)
			var angle := path.angle() - 0.32
			target = Vector3(8.1 + 2.45 * cos(angle), 0, 5.5 * sin(angle))
		var steer := target - pos
		run.touch_movement = (Vector2(steer.x, steer.z) * 6.0).limit_length()
		await _wait_ticks(4)
	print("Salt %s %s seed=%d time=%.2fs HP=%d level=%d lamps=%d banked=%d" % [
		hero, run.setup.difficulty_id, run.run_seed, run.elapsed_ticks / 60.0, run.health.current_health,
		run.progression.level, obj.lit_count, banked])
	var wake := run.combat.elemental.wake
	print("TIDE_RUN ", JSON.stringify({"seed": run.run_seed, "result": Run.Outcome.keys()[run.outcome], "hp": run.health.current_health,
		"level": run.progression.level, "ticks": run.elapsed_ticks, "casts": wake.casts, "hits": wake.hits,
		"freezes": wake.freezes, "boss_slows": wake.boss_slows, "shields": run.health.shields_earned,
		"shells": run.shells_spawned, "banked": banked, "returned": returned, "radius": obj.field_radius}))
	_check(wake.hits > 0 and wake.freezes > 0 and run.shells_spawned > 0, "Movement hits and freezes real enemies")
	_check(run.health.shields_earned > 0, "Walking back grants a shield")
	return _check(returned and obj.lit_count == 3 and run.boss_spawned and run.outcome == Run.Outcome.WON,
		"Return after ebb, charge all lamps and defeat the eastern Gatekeeper")
