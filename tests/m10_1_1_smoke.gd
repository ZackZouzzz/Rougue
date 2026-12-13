extends "res://tests/m6_3_smoke.gd"
## P0 survival checks at the project's normal 60 Hz physics rate.
const MODES := [Config.EASY, Config.NORMAL, Config.HARD, Config.NIGHTMARE]
const DURATIONS := [72, 60, 51, 45]
const KINDS := [Config.CHASER, Config.CHARGER, Config.SHOOTER, Config.BOMBER, Config.ELITE]
const SPEEDS := [[1.44, 1.17, 1.08, 1.89, 0.90], [1.60, 1.40, 1.20, 2.10, 1.00],
	[1.76, 1.55, 1.35, 2.25, 1.15], [1.90, 1.70, 1.50, 2.40, 1.30]]


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	for i in MODES.size():
		current_scene._start_run(RunSetup.new(RunSetup.WASTELAND, TEST_SEED, {}, MODES[i]))
		var run := current_scene.active_run as Run
		run._director.enabled = false
		run.combat.auto_cast = false
		for j in KINDS.size():
			var rule := run._director._enemy_rule(KINDS[j])
			_check(is_equal_approx(rule.moveSpeed, SPEEDS[i][j]), "%s walk %s" % [MODES[i], KINDS[j]])
		var life := run.health
		life.take_damage(1)
		_check(life.protection_ticks == DURATIONS[i], "%s invulnerability duration" % MODES[i])
		for tick in DURATIONS[i] - 1:
			life.advance_tick()
		life.take_damage(1)
		_check(life.current_health == 99, "Last protected frame blocks damage")
		life.advance_tick()
		life.take_damage(1)
		_check(life.current_health == 98, "Damage resumes on time")
		if MODES[i] == Config.HARD:
			var director := run._director
			_check(director._enemy_rule(Config.CHASER).contactDamage == 10
				and director._enemy_rule(Config.SHOOTER).rangedConfig.projectileDamage == 12
				and director._enemy_rule(Config.BOMBER).explodeConfig.explosionDamage == 20,
				"Hard scales contact, projectile and explosion damage once")
		current_scene._return_to_menu()
		await process_frame
	await _escape()
	await _overlap()
	print("M10.1.1 smoke finished with %d failure(s)." % _failures)
	quit(_failures)


func _escape() -> void:
	current_scene._start_run(RunSetup.new(RunSetup.WASTELAND, TEST_SEED, {}, Config.HARD))
	var run := current_scene.active_run as Run
	run._director.enabled = false
	run.combat.auto_cast = false
	var actor := run._player
	var life := run.health
	life.shield = 12
	life.take_damage(12)
	_check(actor.sprint_until_tick == 0 and life.current_health == 100, "Fully shielded hits do not sprint")
	life.protection_ticks = 0
	var foe := run._director.add_chaser(actor.position - Vector3.RIGHT * 0.32)
	await _wait_ticks(2)
	var hit := actor.sprint_ready_tick - 300
	_check(life.current_health == 90 and hit > 0 and actor.sprint_until_tick == hit + 73,
		"First contact grants 72 accelerated steps and a five-second cooldown")
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(10)
	_check(is_equal_approx(actor.velocity.length(), 2.5) and actor._guard_ring.visible, "Speed and gold protection ring")
	var frozen := run.elapsed_ticks
	var left := life.protection_ticks
	current_scene._set_view(current_scene.View.PAUSED)
	await _wait_ticks(82)
	_check(run.elapsed_ticks == frozen and life.protection_ticks == left, "Pause preserves both clocks")
	current_scene._set_view(current_scene.View.PLAYING)
	# Manual pause releases touch input. Resume steering after the menu closes.
	run.touch_movement = Vector2.RIGHT
	while run.elapsed_ticks < hit + 72:
		await physics_frame
	_check(is_equal_approx(actor.velocity.length(), 2.5) and not actor._guard_ring.visible, "Last sprint frame outlasts protection")
	await physics_frame
	_check(is_equal_approx(actor.velocity.length(), 2.0), "Base speed restored at step 73")
	while run.elapsed_ticks < hit + 299:
		await physics_frame
	var gap := actor.position.distance_to(foe.position)
	_check(gap > 1.9 and life.hits_taken == 1, "Unupgraded runner escapes contact, gap %.2f m" % gap)
	life.take_damage(1)
	_check(actor.sprint_until_tick == hit + 73, "Cooldown does not refresh on another hit")
	await physics_frame
	life.protection_ticks = 0
	life.shield = 1
	life.take_damage(2)
	_check(actor.sprint_ready_tick == hit + 600, "Partial absorption triggers sprint when cooldown expires")
	current_scene._return_to_menu()
	await process_frame


func _overlap() -> void:
	var pick := RunSetup.player_pick(Heroes.NIGHTWATCH, &"")
	current_scene._start_run(RunSetup.new(RunSetup.WASTELAND, TEST_SEED, {1: pick}, Config.HARD))
	var run := current_scene.active_run as Run
	var actor := run._player
	_check(actor.sprint_until_tick == 0 and actor.sprint_ready_tick == 0, "New run clears sprint timers")
	actor.boost_until_tick = 30
	run.health.take_damage(1)
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(4)
	_check(is_equal_approx(actor.velocity.length(), 2.9), "Crossing boost wins without multiplication")
	await _wait_ticks(30)
	_check(is_equal_approx(actor.velocity.length(), 2.5), "Shorter hero boost leaves unexpired sprint intact")
	current_scene._return_to_menu()
	await process_frame
