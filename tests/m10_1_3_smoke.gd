extends "res://tests/m6_3_smoke.gd"

const Charge = preload("res://game/world/charger.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var modes := [Config.NORMAL, Config.HARD, Config.NIGHTMARE]
	for i in modes.size():
		current_scene._start_run(RunSetup.new(RunSetup.WASTELAND, TEST_SEED, {}, modes[i]))
		var run := current_scene.active_run as Run
		run.set_physics_process(false)
		var director := run._director
		var pools := director._pools
		_check(pools[1].size() == 100 and pools[1].count(Config.CHASER) == 90
			and pools[1].count(Config.CHARGER) == 10, "First beacon melee mix")
		_check(pools[2].size() == 100 and pools[2].count(Config.CHASER) == 82
			and pools[2].count(Config.CHARGER) == 8 and pools[2].count(Config.SHOOTER) == 5
			and pools[2].count(Config.BOMBER) == 5, "Second beacon mix")
		_check(pools[3].size() == 100 and pools[3].count(Config.CHASER) == 75
			and pools[3].count(Config.CHARGER) == 10 and pools[3].count(Config.HEAVY) == 5
			and pools[3].count(Config.SHOOTER) == 5 and pools[3].count(Config.BOMBER) == 5, "Final beacon mix")
		var heavy := director.add_enemy(Config.HEAVY, Vector3.LEFT)
		var plain := director.add_chaser(Vector3.RIGHT)
		_check(heavy.max_health > 1.9 * plain.max_health and heavy.move_speed < plain.move_speed
			and not heavy.drops_relic and heavy.rig.height() > plain.rig.height(), "Heavy chaser has no elite chest")
		var rushers: Array[Charge] = []
		for j in i + 2:
			var foe := director.add_enemy(Config.CHARGER, Vector3(-3, 0, j)) as Charge
			rushers.append(foe)
			foe.chase(Vector3.ZERO, 1.0 / 60.0)
			director.add_enemy(Config.SHOOTER, Vector3.RIGHT * (j + 2))
		var limit := 2 if i == 2 else 1
		_check(rushers.filter(func(foe): return foe.phase == Charge.Phase.WARNING).size() == limit,
			"Same-tick charge admission %s" % modes[i])
		rushers[0]._advance_charge(1.0)
		_check(not director._can_charge(), "Dash holds the slot until recovery")
		rushers[0].interrupt_attack()
		rushers.back().chase(Vector3.ZERO, 1.0 / 60.0)
		_check(rushers.back().phase == Charge.Phase.WARNING, "Interruption frees a slot")
		for j in i + 1:
			var moth := director.add_enemy(Config.BOMBER, Vector3(0, 0, j + 1))
			moth.apply_hit(moth.health)
		var room := director._special_room()
		_check(room[Config.CHARGER] == 0 and room[Config.SHOOTER] == 0 and room[Config.BOMBER] == 0,
			"Fixed actors and live fuses count against ambient slots")
		var start := director.get_child_count()
		for wave in 24:
			director._spawn_batch(3, Vector3.ZERO)
		var added := director.get_children().slice(start)
		_check(director.get_child_count() == [45, 70, 100][i] and added.all(
			func(enemy): return enemy.config_id in [Config.CHASER, Config.HEAVY]),
			"Blocked rolls fill with chasers up to the cap %s" % modes[i])
		rushers[0].free()
		_check(director._special_room()[Config.CHARGER] == 1, "Slot restored after despawn")
		current_scene._return_to_menu()
		await process_frame
	print("M10.1.3 smoke finished with %d failure(s)." % _failures)
	quit(_failures)
