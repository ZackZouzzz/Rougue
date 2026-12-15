extends "res://tests/m4_1_smoke.gd"

const ConfiguredBolt = preload("res://game/combat/configured_bolt.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	current_scene.menu_loadout.secondary_spell_menu.select(0)
	_click_button(current_scene.get_node(FULL_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	run.progression.grant_upgrade(run.progression.FireTree.ROOT)
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false
	# Rendered sessions hold the combat clock during the opening camera move.
	for frame in 240:
		if run.arrival == null:
			break
		await physics_frame
	_check(run.arrival == null, "Opening shot finished before combat checks")
	await _test_fire_and_ice(run, director)
	await _test_lightning_and_wind(run, director)
	await _test_modifiers(run, director)
	await _test_refract_and_recall(run, director)
	await _test_interrupt(run, director)
	print("Battle spells smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _test_fire_and_ice(run: Run, director: SpawnDirector) -> void:
	_place_lamp(run, Vector3.ZERO)
	var primary := _dummy(director, Vector3(0.5, 0.0, 0.0))
	var splash := _dummy(director, Vector3(0.5, 0.0, 1.9))
	var outside := _dummy(director, Vector3(0.5, 0.0, 2.55))
	_shoot(run, BattleConfig.FIRE, Vector3(-2, 0, 0), Vector3.RIGHT)
	await _wait_ticks(14)
	_check(primary.health == 82 and splash.health == 82 and outside.health == 100
		and splash.status.burn_ticks > 0, "Empowered fire checks the expanded blast radius and applies burn")
	await _wait_ticks(240)
	_check(splash.health == 58 and splash.status.burn_ticks == 0, "Fire burns for four seconds at six damage per second")
	await _clear_field(run, director)

	_place_lamp(run, Vector3.ZERO)
	var line: Array[Chaser] = []
	for index in 6:
		line.append(_dummy(director, Vector3(-2.5 + index * 0.6, 0, 0)))
	_shoot(run, BattleConfig.ICE, Vector3(-4, 0, 0), Vector3.RIGHT)
	await _wait_ticks(18)
	_check(line.slice(0, 5).all(func(enemy: Chaser) -> bool:
			return enemy.health == 84 and is_equal_approx(enemy.status.speed_factor(), 0.6))
		and line[5].health == 100, "Ice gains two pierces and a 40-percent slow on entering the lamp field")
	await _clear_field(run, director)


func _test_lightning_and_wind(run: Run, director: SpawnDirector) -> void:
	var line: Array[Chaser] = []
	for index in 7:
		line.append(_dummy(director, Vector3(1.0 + index * 0.74, 0, 0)))
	_place_lamp(run, Vector3.ZERO)
	await _wait_ticks(2)
	var battle := run.combat.elemental
	_check(battle.cast(BattleConfig.spell(BattleConfig.VOLT)), "Lightning finds an enemy in range")
	_check(line.slice(0, 6).all(func(enemy: Chaser) -> bool:
			return enemy.health in [70, 80] and enemy.status.aura == &"VOLT") and line[6].health == 100,
		"Empowered lightning hits six distinct targets with normal or critical damage")
	await _clear_field(run, director)

	var point := Vector3(0, 0, 3.5)
	_place_lamp(run, point)
	var blade := _shoot(run, BattleConfig.WIND, point, Vector3.RIGHT)
	await _wait_ticks(20)
	_check(blade.empowered and blade.position.z < point.z and blade._direction.z < 0.0,
		"Wind follows a curved trajectory and expands through the lamp field")
	await _wait_ticks(135)
	_check(is_instance_valid(blade) and blade._linger_left > 0.0, "Empowered wind lingers after its 2.5-second flight")
	var victim := _dummy(director, Vector3(blade.position.x, 0.0, blade.position.z))
	await _wait_ticks(17)
	_check(victim.health < 100 and not victim.status.impulse.is_zero_approx(), "Lingering wind damages and knocks back enemies")
	await _wait_ticks(56)
	_check(not is_instance_valid(blade), "Wind expires after its extra one-second linger")
	await _clear_field(run, director)


func _test_modifiers(run: Run, director: SpawnDirector) -> void:
	_place_lamp(run, Vector3.ZERO)
	_choose(run, &"upg_bright_lantern")
	_choose(run, &"upg_multicast")
	var target := _dummy(director, Vector3(3, 0, 0))
	await _wait_ticks(2)
	var battle := run.combat.elemental
	var before := run.combat.bolts.get_child_count()
	battle.cast(BattleConfig.spell(BattleConfig.FIRE))
	var shots := run.combat.bolts.get_children()
	_check(shots.size() == before + 2 and is_equal_approx(float(shots.back().hit_damage), 16.2),
		"Multicast adds one projectile and reduces its damage by ten percent")
	_check(is_equal_approx(run.objective.field_radius, 3.75), "Bright Lantern increases the field radius")
	battle.cooldowns[BattleConfig.ICE] = 1.0
	run.progression.add_starting_spell(BattleConfig.ICE)
	battle.advance(0.1, Vector3.ZERO, [], false, run.combat._query)
	_check(is_equal_approx(battle.cooldowns[BattleConfig.ICE], 0.88), "Casting while inside the lamp field runs cooldowns at 120 percent")
	await _clear_field(run, director)

	_choose(run, &"upg_split")
	target = _dummy(director, Vector3(1.2, 0, 0))
	_shoot(run, BattleConfig.FIRE, Vector3.ZERO, Vector3.RIGHT, run.progression.modifiers)
	await _wait_ticks(8)
	var fragments := run.combat.bolts.get_children()
	_check(target.health == 82 and fragments.size() == 2 and fragments.all(func(item: Node) -> bool:
		return is_equal_approx(float(item.hit_damage), 9.0) and not item.may_split),
		"First hit creates two half-damage split projectiles with no recursive splits")
	await _clear_field(run, director)

	_choose(run, &"upg_boomerang")
	var rule := BattleConfig.spell(BattleConfig.FIRE)
	var returning := run.combat.elemental.spawn_bolt(rule, {"enableBoomerang": true, "returnDamageRatio": 0.8},
		24.0, Vector3(0, 0.21, 0), Vector3.RIGHT, false)
	await _wait_ticks(22)
	_check(returning.returning and is_equal_approx(returning.hit_damage, 19.2), "Boomerang turns at max range with 80-percent damage")
	target = _dummy(director, Vector3(3.4, 0, 0))
	await _wait_ticks(8)
	_check(target.health == 81, "The returning projectile hits an enemy along its path")
	await _clear_field(run, director)


func _test_refract_and_recall(run: Run, director: SpawnDirector) -> void:
	_place_lamp(run, Vector3.ZERO)
	_choose(run, &"upg_refract")
	_shoot(run, BattleConfig.FIRE, Vector3(-3.5, 0, 0), Vector3.RIGHT, run.progression.modifiers, true)
	await _wait_ticks(17)
	var rays := run.combat.bolts.get_children()
	_check(rays.size() == 4 and rays.all(func(item: Node) -> bool:
		return is_equal_approx(float(item.hit_damage), 13.5) and item.empowered and not item.may_refract),
		"Refraction replaces a shot with four empowered 75-percent rays and prevents recursive refraction")
	_check(not run.objective.try_refract(), "Shared lamp refraction has its configured cooldown")
	await _clear_field(run, director)

	_place_lamp(run, Vector3(2, 0, 0))
	_choose(run, &"upg_recall_nova")
	var target := _dummy(director, Vector3(3.5, 0, 0))
	run.request_lamp_toggle()
	await _wait_ticks(2)
	_check(run.objective.carrying and target.health == 100 and target.status.chill_ticks >= 88
		and target.position.x > 3.5, "Recall Nova knocks back and slows from the original lamp position")
	await _clear_field(run, director)


func _test_interrupt(run: Run, director: SpawnDirector) -> void:
	var boss := director.add_boss(Vector3(2.5, 0, 0)) as Gatekeeper
	boss.health = 500
	boss._begin_warning(Vector3.LEFT)
	run.combat.elemental._enemies = director.get_children()
	_battle_hit(run, boss, BattleConfig.FIRE)
	_battle_hit(run, boss, BattleConfig.VOLT)
	_check(not boss._warning.visible and boss.phase == Charger.Phase.RECOVER and boss.status.stun_ticks == 36,
		"Overload cancels a boss charge warning before damage can occur")
	await _clear_field(run, director)

	_choose(run, &"upg_resonance")
	_choose(run, &"upg_resonance")
	var trigger := _dummy(director, Vector3.ZERO)
	var enlarged := _dummy(director, Vector3(4.2, 0, 0))
	run.combat.elemental._enemies = director.get_children()
	_battle_hit(run, trigger, BattleConfig.ICE)
	run.combat.elemental._apply_spell(BattleConfig.spell(BattleConfig.FIRE), trigger, 10.0, false, false,
		run.progression.modifiers, Vector3.LEFT)
	_check(trigger.health == 47 and enlarged.health == 67,
		"Two Resonance stacks increase reaction damage by 50 percent and radius by 30 percent")


func _place_lamp(run: Run, point: Vector3) -> void:
	run.objective.carrying = false
	run.objective.lamp.position = point


func _clear_field(run: Run, director: SpawnDirector) -> void:
	for child: Node in director.get_children() + run.combat.bolts.get_children():
		child.queue_free()
	run.objective.carrying = true
	await process_frame


func _choose(run: Run, id: StringName) -> void:
	var progress := run.progression
	progress.experience = progress.experience_needed()
	progress.offer_id = 999
	progress.offer_options.assign([id])
	_check(run.choose_upgrade(999, id), "%s can be applied to the build" % id)


func _shoot(run: Run, id: StringName, at: Vector3, heading: Vector3, mods: Dictionary = {},
		refract: bool = false) -> ConfiguredBolt:
	var rule := BattleConfig.spell(id)
	return run.combat.elemental.spawn_bolt(rule, mods, float(rule.baseDamage), at + Vector3.UP * 0.21,
		heading, refract)


func _dummy(director: SpawnDirector, point: Vector3) -> Chaser:
	var enemy := director.add_chaser(point)
	enemy.health = 100
	enemy.move_speed = 0.0
	enemy.contact_damage = 0
	return enemy
