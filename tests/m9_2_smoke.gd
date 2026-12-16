extends "res://tests/m6_3_smoke.gd"

const Charm = preload("res://game/combat/lamp_charm.gd")
const Boss = preload("res://game/world/gatekeeper.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app.select_difficulty(Config.NORMAL)
	_check(app.charm_menu.selected == 0 and app.charm_menu.visible, "Wasteland gear is optional")
	app.charm_menu.item_selected.emit(1)
	_click_button(app.entrance.actions.wasteland)
	await process_frame
	var run := app.active_run as Run
	_prepare(run)
	await physics_frame
	var original := run.run_seed
	var life := run.health
	var charm := life.charm
	_check(charm.id == Charm.COPPER and charm.stations.size() == 3, "Copper belongs to this wearer")
	run.request_lamp_toggle()
	await _wait_ticks(119)
	_check(not charm.ready and charm.inside_ticks == 119, "No early block")
	await _wait_ticks(1)
	_check(charm.ready, "Two seconds arm Copper")
	life.protection_ticks = 2
	life.take_damage(14)
	_check(charm.ready and charm.uses == 0, "Invulnerability does not spend the block")
	life.protection_ticks = 0
	life.take_damage(14)
	_check(life.current_health == life.max_health - 6 and charm.total == 8 and charm.cooldown == 480,
		"Only eight damage absorbed")
	life.protection_ticks = 0
	life.take_damage(10)
	_check(life.current_health == life.max_health - 16 and charm.uses == 1, "One block per cooldown")
	app._set_view(app.View.PAUSED)
	await _wait_ticks(100)
	_check(charm.cooldown == 480, "Pause holds the cooldown")
	app._resume()
	await _wait_ticks(479)
	_check(not charm.ready, "Copper cannot rearm early")
	await _wait_ticks(1)
	_check(charm.ready, "Continuous defense rearms after eight seconds")
	run._player.position.x += 3.2
	await _wait_ticks(1)
	_check(not charm.ready and charm.inside_ticks == 0, "Leaving clears Copper")
	run._player.position = run.objective.lamp.position
	await _wait_ticks(120)
	life.protection_ticks = 0
	_check(life.current_health == life.max_health and run.stats.beacon_rewards.healing == 16, "Beacon restores missing life once")
	life.current_health -= 16
	life.take_damage(5)
	_check(charm.total == 13 and life.current_health == life.max_health - 16 and life.protection_ticks > 0,
		"Full absorption keeps contact protection without healing")
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_click_button(app.retry_button)
	await process_frame
	_check(app.retry_charm.visible and app.retry_charm.selected == 1, "Retry carries initial choice")
	app.retry_charm.item_selected.emit(2)
	_click_button(app.confirm_retry_button)
	await process_frame
	run = app.active_run
	_prepare(run)
	_check(run.run_seed == original and run.health.charm.id == Charm.KNOT and run.health.charm.uses == 0,
		"Same seed with a fresh Return Knot")
	await _knot(run)
	app._return_to_menu()
	await process_frame
	await _beam(app)
	app.select_difficulty(Config.EASY)
	_click_button(app.entrance.actions.wasteland)
	await process_frame
	run = app.active_run
	_check(not app.charm_menu.visible and run.simple_mode and run.progression.equipped_spells() == [Config.FIRE]
		and run.health.charm.id == &"", "Easy keeps the small fireball")
	app._return_to_menu()
	await process_frame
	_check(RunSetup.player_pick(Heroes.NIGHTWATCH, &"", &"unknown").get("charm", &"") == &"", "Reject invalid gear")
	print("M9.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _prepare(run: Run) -> void:
	run._director.enabled = false
	run.combat.auto_cast = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	run._player.position = run.objective.station.position


func _knot(run: Run) -> void:
	var charm := run.health.charm
	var center := run._player.position
	run.request_lamp_toggle()
	await _wait_ticks(2)
	var edge := center + Vector3.RIGHT * 2.99
	run._player.position = edge
	run._player.impulse = Vector3.RIGHT * 5.0
	await _wait_ticks(70)
	_check(charm.away_ticks == 0, "Knockback cannot arm a return")
	run._player.position = edge
	await _wait_ticks(1)
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(1)
	run.touch_movement = Vector2.ZERO
	await _wait_ticks(58)
	run._player.position = edge
	await _wait_ticks(1)
	_check(charm.uses == 0, "Short excursion does not pull")
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(1)
	run.touch_movement = Vector2.ZERO
	await _wait_ticks(59)
	_check(charm.away_ticks == 60, "One second of intentional departure")
	run.progression.drop_experience(edge + Vector3.LEFT * 2.99, 1)
	run.progression.drop_experience(edge + Vector3.LEFT * 3.01, 2)
	run.progression.drop_experience(edge + Vector3.LEFT * 1.81, 0, true)
	run.touch_movement = Vector2.LEFT
	await _wait_ticks(1)
	run.touch_movement = Vector2.ZERO
	_check(charm.uses == 1 and charm.cooldown == 360 and charm.total == 1 and run.progression.get_child_count() == 2,
		"One real XP pickup within three meters, no relic and no remote drops")
	_check(charm.stations[0].exits == 2 and charm.stations[0].returns == 2, "Per-station excursions recorded")
	run.touch_movement = Vector2.RIGHT
	await _wait_ticks(60)
	run.touch_movement = Vector2.ZERO
	run._player.position = edge
	await _wait_ticks(1)
	_check(charm.uses == 1, "Return during cooldown has no extra pull")
	run.request_lamp_toggle()
	await _wait_ticks(370)
	run.request_lamp_toggle()
	await _wait_ticks(2)
	_check(charm.uses == 1 and charm.cooldown == 0, "Recall and replacement are not a return")


func _beam(app: Node) -> void:
	var run := await _open_ferry(Heroes.LAMPLIGHTER)
	_check(run.health.charm.id == &"", "Wasteland items never follow into Ferry")
	var obj := run.objective
	var beam := run.ferry.beam
	beam.origin = obj.stations[Ferry.TOWER].position
	var gate := Vector3(-Ferry.RIVER_HALF_WIDTH, 0, Ferry.BRIDGE_Z)
	beam.lock_lane(gate, run.ferry)
	_check(beam.end.is_equal_approx(gate) and not beam.covers(gate + (gate - beam.origin).normalized()),
		"Raised drawbridge stops the lane")
	obj.stations[Ferry.BRIDGE].lit = true
	obj.stations[Ferry.TERMINAL].lit = true
	run.ferry.sync_objective()
	beam.lock_lane(gate, run.ferry)
	_check(beam.covers(gate + (gate - beam.origin).normalized()), "Lowered drawbridge lets the ray pass")
	# Isolate the fight and let the Gatekeeper choose its own attacks.
	for enemy in run._director.get_children():
		enemy.queue_free()
	run._player.position = obj.stations[Ferry.TERMINAL].position + Vector3.BACK * 0.72
	await physics_frame
	await _wait_ticks(67)
	var boss := run.boss as Boss
	var locked := beam.end
	_check(beam.visible and beam.remaining == 84 and beam.covers(run._player.position), "1.4 second locked warning")
	app._set_view(app.View.PAUSED)
	await _wait_ticks(24)
	_check(beam.remaining == 84, "Pause freezes tower")
	app._resume()
	await _wait_ticks(57)
	_check(boss.phase == Boss.Phase.WARNING, "Natural charge telegraph overlaps the first shot")
	run.touch_movement = Vector2.DOWN
	await _wait_ticks(26)
	_check(beam.remaining == 1 and beam.end == locked and beam.shots == 0
		and not beam.covers(run._player.position), "Sidestep instead of tracking")
	var hp := run.health.current_health
	run.health.protection_ticks = 0
	await _wait_ticks(1)
	run.touch_movement = Vector2.ZERO
	_check(beam.shots == 1 and beam.interrupts == 1 and boss.phase == Boss.Phase.RECOVER
		and run.health.current_health == hp, "Lured beam stops the boss without hurting a dodging player")
	run.health.protection_ticks = 99999
	await _wait_ticks(479)
	run._player.position = boss.position + Vector3.RIGHT
	beam.lock_lane(run._player.position, run.ferry)
	_check(beam.remaining == 1, "Next shot is exactly eight seconds later")
	run.health.protection_ticks = 0
	boss.interrupt_attack()
	boss._begin_warning(Vector3.RIGHT)
	boss.phase = Boss.Phase.CHARGING
	await _wait_ticks(1)
	_check(beam.shots == 2 and beam.interrupts == 2 and run.health.current_health == hp - beam.DAMAGE,
		"Standing on line takes a single hit and an active dash is interrupted")
	obj.stations[Ferry.TOWER].lit = true
	run.ferry.sync_objective()
	run.health.protection_ticks = 99999
	await _wait_ticks(500)
	_check(not beam.visible and beam.shots == 2, "Withdrawn tower stays silent for a full cycle")
	app._return_to_menu()
	await process_frame
