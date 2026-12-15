extends "res://tests/m6_3_smoke.gd"
## Real movement and combat. Complete all six choices with the two starting heroes, then Easy.

const City = preload("res://game/world/city_arena.gd")


func _verify() -> void:
	node_added.connect(func(node: Node):
		if node is Run:
			node.run_seed = 8052)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var index := 0
	for first in 3:
		for second in range(first + 1, 4):
			var hero := Heroes.LAMPLIGHTER if index % 2 == 0 else Heroes.NIGHTWATCH
			await _play(hero, [first, second])
			index += 1
	current_scene.select_difficulty(Config.EASY)
	for first in 3:
		for second in range(first + 1, 4):
			await _play(Heroes.LAMPLIGHTER, [second, first])
	print("M8.5 playthrough finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _play(hero: StringName, route: Array) -> void:
	var app := current_scene
	app.menu_loadout.show_choices(app._profile, hero, Heroes.DEFAULT_SECONDARY)
	_click_button(app.entrance.actions.city)
	await process_frame
	var run := app.active_run as Run
	if not _check(run != null and run.city != null and run._player.hero_id == hero, "Enter with %s" % hero):
		return
	var obj := run.objective
	var preview: Array[int] = []
	var seen := []
	while run.elapsed_ticks < 10800 and run.outcome == Run.Outcome.ACTIVE:
		if paused:
			if app._shown_offer <= 0:
				break
			app._choose_upgrade(0)
			await process_frame
			continue
		var pos := run._player.position
		var target := pos
		if not obj.carrying and obj.station.lit:
			run.request_lamp_toggle()
		elif obj.lit_count < 2:
			var station := obj.stations[route[obj.lit_count]]
			target = station.position
			if obj.carrying:
				if pos.distance_to(target) < 0.16:
					run.request_lamp_toggle()
			else:
				if obj.lit_count == 1:
					preview = run.city.preview()
				var orbit := (pos - target).normalized()
				if orbit.is_zero_approx():
					orbit = Vector3.RIGHT
				target += orbit.rotated(Vector3.UP, 0.58) * 2.15
		elif is_instance_valid(run.boss):
			var kind := run.city.battle.action
			if kind in run.city.remaining and kind not in seen and run.city.battle.elapsed >= run.city.battle.warning:
				seen.append(kind)
			var angle := Vector2(pos.x, pos.z).angle() + 0.42
			target = Vector3(cos(angle), 0, sin(angle)) * 3.85
		var steer := target - pos
		run.touch_movement = (Vector2(steer.x, steer.z) * 6.0).limit_length()
		await _wait_ticks(4)
	print("City %s %s route=%s preview=%s seen=%s seed=%d time=%.2f HP=%d level=%d lamps=%d result=%s" % [
		hero, run.setup.difficulty_id, route, preview, seen, run.run_seed, run.elapsed_ticks / 60.0,
		run.health.current_health, run.progression.level, obj.lit_count, Run.Outcome.keys()[run.outcome]])
	if run.simple_mode:
		_check(run.progression.equipped_spells() == [Config.FIRE], "Easy uses the small fireball alone")
	_check(run.outcome == Run.Outcome.WON and obj.lit_count == 2 and preview == run.city.remaining and seen == preview,
		"Both previewed supports appeared and the selected districts stayed disabled")
	app._return_to_menu()
	await process_frame
