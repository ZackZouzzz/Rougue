extends "res://tests/m3_1_smoke.gd"

const PRACTICE_BUTTON := ^"UI/MainMenu/Entrance/Pages/training/practice"
const Chaser = preload("res://game/world/chaser.gd")


func _verify() -> void:
	if not _check(change_scene_to_file("res://game/app/app.tscn") == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(START_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false
	await _verify_reactions(run, director)
	await _verify_steam_icd(run, director)
	await _verify_practice()
	print("M3.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_reactions(run: Run, director: SpawnDirector) -> void:
	var pairs := [
		[BattleConfig.ICE, BattleConfig.FIRE, 22, &"react_steam"],
		[BattleConfig.FIRE, BattleConfig.VOLT, 25, &"react_overload"],
		[BattleConfig.WIND, BattleConfig.FIRE, 0, &"react_tornado"],
		[BattleConfig.VOLT, BattleConfig.ICE, 14, &"react_supercond"],
		[BattleConfig.ICE, BattleConfig.WIND, 12, &"react_blizzard"],
		[BattleConfig.WIND, BattleConfig.VOLT, 45, &"react_storm"],
	]
	var battle := run.combat.elemental
	for index in pairs.size():
		var row: Array = pairs[index]
		var enemy := director.add_chaser(Vector3(2, 0, 0))
		enemy.health = 500
		enemy.move_speed = 0.0
		battle._enemies = director.get_children()
		battle.cooldowns[BattleConfig.ICE] = 1.0
		_battle_hit(run, enemy, row[0])
		_battle_hit(run, enemy, row[1], {"reactionDamageBonus": 0.0})
		_check(run.combat.reaction_count == index + 1 and enemy.status.aura == &""
			and enemy.health == 480 - int(row[2]), "%s matches its pair and configured damage" % row[3])
		match row[3]:
			&"react_steam":
				_check(enemy.status.blind_ticks == 90 and enemy.status.impulse.length() == 6.0,
					"Steam applies knockback and 1.5 seconds of blindness")
			&"react_overload":
				_check(enemy.status.stun_ticks == 36, "Overload applies a 0.6-second stun")
			&"react_tornado":
				enemy.position.x += 0.4
				for step in 180:
					battle._advance_zones(1.0 / 60.0)
				_check(enemy.health == 444 and enemy.status.pull_velocity.x < 0.0 and battle._zones.is_empty(),
					"Tornado applies six damage ticks and pulls toward its center")
			&"react_supercond":
				_check(enemy.status.vulnerable_ticks == 300, "Superconduct applies five seconds of vulnerability")
				run.combat._resolve_hit(enemy, 20)
				_check(enemy.health == 439, "Vulnerability increases later damage by 35 percent")
			&"react_blizzard":
				_check(enemy.status.chill_ticks == 180 and is_equal_approx(enemy.status.speed_factor(), 0.5),
					"Blizzard applies a 50-percent slow for three seconds")
		enemy.queue_free()
		await process_frame


func _verify_steam_icd(run: Run, director: SpawnDirector) -> void:
	var enemy := director.add_chaser(Vector3(2, 0, 0))
	var nearby := director.add_chaser(Vector3(2.4, 0, 0.8))
	var outside := director.add_chaser(Vector3(-3, 0, 0))
	for target in [enemy, nearby, outside]:
		target.health = 500
		target.move_speed = 0.0
	run.combat.elemental._enemies = director.get_children()
	nearby.status.apply_element(&"ICE", 180)
	run.progression.modifiers["cooldownReduceOnReaction"] = 0.3
	run.combat.elemental.cooldowns[BattleConfig.ICE] = 1.0
	var before := run.combat.steam_burst_count
	_battle_hit(run, enemy, BattleConfig.ICE)
	_battle_hit(run, enemy, BattleConfig.FIRE)
	_battle_hit(run, enemy, BattleConfig.ICE)
	_battle_hit(run, enemy, BattleConfig.FIRE)
	_check(run.combat.steam_burst_count == before + 1 and enemy.status.aura == &"ICE",
		"Same-frame hits respect per-target steam ICD and preserve the rejected aura")
	_check(nearby.health == 478 and nearby.status.aura == &"ICE" and outside.health == 500,
		"Reaction damage respects its radius and does not chain through another aura")
	_check(is_equal_approx(run.combat.elemental.cooldowns[BattleConfig.ICE], 0.7),
		"Chain Reaction reduces all active cooldowns once")
	await _wait_ticks(49)
	_battle_hit(run, enemy, BattleConfig.FIRE)
	_check(run.combat.steam_burst_count == before + 2, "Steam can trigger again when its ICD expires")


func _battle_hit(run: Run, target: Chaser, spell: StringName, mods: Dictionary = {}) -> void:
	run.combat.elemental._apply_spell(BattleConfig.spell(spell), target, 10.0, false, false, mods, Vector3.ZERO)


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
