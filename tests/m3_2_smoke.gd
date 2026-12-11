extends "res://tests/m3_1_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/m3_2_smoke.gd.

const PRACTICE_BUTTON := ^"UI/MainMenu/Center/Actions/Practice"


func _verify() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(scene_path) == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(START_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	await _verify_elements(run, director)
	await _verify_lethal_hit(run, director)
	await _verify_practice()
	print("M3.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_elements(run: Run, director: SpawnDirector) -> void:
	var main := director.add_chaser(Vector3(0.70, 0.0, 0.0))
	var nearby := director.add_chaser(Vector3(0.70, 0.0, 0.50))
	var outside := director.add_chaser(Vector3(0.70, 0.0, -0.70))
	for enemy in [main, nearby, outside]:
		enemy.move_speed = 0.0
	main.health = 50
	run.progression.add_starting_spell(Progression.FROST)
	run.combat._cooldown = 10.0
	await _wait_ticks(3)
	_check(main.health == 46 and nearby.health == 16 and outside.health == 20
		and main.status.chill_ticks > 0 and nearby.status.chill_ticks > 0
		and is_equal_approx(main.status.speed_factor(), 0.7),
		"Frost pulse chills only enemies in its ground radius")

	run.combat.auto_cast = false
	run.combat._launch_bolt(Vector3.ZERO, Vector3.RIGHT)
	run.combat._launch_bolt(Vector3.ZERO, Vector3.RIGHT)
	for attempt in range(12):
		if main.status.burn_ticks > 0:
			break
		await physics_frame
	_check(run.combat.steam_burst_count == 1 and main.health == 18
		and main.status.chill_ticks == 0 and main.status.burn_ticks == 120,
		"Two same-tick Fire Bolts consume the chill once, burst once and ignite")
	_check(nearby.health == 8 and nearby.status.chill_ticks > 0 and nearby.status.burn_ticks == 0
		and outside.health == 20, "Splash leaves nearby chill intact and never chains or ignites")

	await _wait_ticks(30)
	run.combat._launch_bolt(Vector3(0.65, 0.0, 0.0), Vector3.RIGHT)
	await _wait_ticks(1)
	_check(main.health == 8 and main.status.burn_ticks == 120 and run.combat.steam_burst_count == 1,
		"Another fire hit refreshes burn duration with no chill to consume")
	main.status.chill(120, 0.7)
	await _wait_ticks(28)
	_check(main.health == 8, "Refreshing burn does not tick early")
	await _wait_ticks(1)
	_check(main.health == 7 and main.status.chill_ticks > 0 and run.combat.steam_burst_count == 1,
		"First burn tick keeps its original cadence and leaves a new chill intact")
	await _wait_ticks(60)
	_check(main.health == 6, "Burn ticks once per second")
	await _wait_ticks(60)
	_check(main.health == 6 and main.status.burn_ticks == 0
		and is_equal_approx(main.status.speed_factor(), 1.0), "Expired burn and chill stop affecting the enemy")
	var moving := director.add_chaser(Vector3(4.0, 0.0, 3.0))
	moving.status.chill(120, 0.7)
	var start := moving.position.length()
	await _wait_ticks(30)
	_check(absf(start - moving.position.length() - 0.3675) < 0.01,
		"Chill actually reduces pursuit speed by 30 percent")
	moving.queue_free()



func _verify_lethal_hit(run: Run, director: SpawnDirector) -> void:
	var doomed := director.add_chaser(Vector3(-1.50, 0.0, 0.0))
	var splash := director.add_chaser(Vector3(-1.50, 0.0, 0.52))
	var beyond := director.add_chaser(Vector3(-1.50, 0.0, 1.05))
	for enemy in [doomed, splash, beyond]:
		enemy.move_speed = 0.0
	doomed.health = 10
	splash.health = 8
	doomed.status.chill(120, 0.7)
	splash.status.chill(120, 0.7)
	beyond.status.chill(120, 0.7)
	run.combat._launch_bolt(Vector3.ZERO, Vector3.LEFT)
	await _wait_ticks(15)
	_check(not is_instance_valid(doomed) and not is_instance_valid(splash)
		and beyond.health == 20 and run.combat.steam_burst_count == 2
		and run.defeated_count == 2 and run.progression.get_child_count() == 2,
		"Lethal fire still bursts at impact, grants one death per enemy and cannot chain on a lethal splash")
	var burning := director.add_chaser(Vector3(-2.50, 0.0, 0.0))
	burning.move_speed = 0.0
	burning.health = 11
	run.combat._launch_bolt(Vector3.ZERO, Vector3.LEFT)
	await _wait_ticks(80)
	_check(not is_instance_valid(burning) and run.defeated_count == 3
		and run.progression.get_child_count() == 3 and run.combat.steam_burst_count == 2,
		"Lethal burn drops exactly one crystal with no elemental reaction")


func _verify_practice() -> void:
	_click_button(current_scene.get_node(RETURN_BUTTON) as Button)
	await process_frame
	await process_frame
	_click_button(current_scene.get_node(PRACTICE_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	_check(run.practice and run.run_seed == Run.PRACTICE_SEED and run.time_limit_seconds == 180
		and run.progression.spell_level(Progression.FROST) == 1 and run.objective.charged_ticks == 360,
		"Practice starts beside the station with both spells and two seconds of charge remaining")
	await _hold_keys([KEY_SPACE], 1)
	await _wait_ticks(125)
	_check(paused and run.outcome == Run.Outcome.WON and run.combat.steam_burst_count > 0,
		"Practice shows a natural steam burst and still ends by lighting the station")
	_click_button(current_scene.get_node(RESTART) as Button)
	var replay := current_scene.get_node(RUN_PATH) as Run
	_check(replay.practice and replay.run_seed == run.run_seed and replay.combat.steam_burst_count == 0,
		"Restart repeats the fixed-seed practice setup and clears reactions")
