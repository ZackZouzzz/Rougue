extends "res://tests/m8_4_smoke.gd"

const Wake = preload("res://game/combat/frost_wake.gd")
const Shell = preload("res://game/world/tide_shell.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app.select_difficulty(Config.EASY)
	var before: Dictionary = app._profile._data().duplicate(true)
	_click_button(app.entrance.actions.tide)
	await process_frame
	var run := app.active_run as Run
	if not _check(run != null and run.tide_trial and run.salt != null and not run.simple_mode,
			"Trial starts in Salt on Normal without changing menu preference"):
		quit(1)
		return
	run._director.enabled = false
	_check(run._player.hero_id == Heroes.TIDEKEEPER and run.progression.equipped_spells() == [Config.WAKE, Config.ICE],
		"Trial equipment")
	_check(Config.WAKE not in Config.spell_ids() and not Heroes.allows_secondary(Heroes.LAMPLIGHTER, Config.WAKE, true)
		and not Heroes.DEFINITIONS.has(Heroes.TIDEKEEPER), "Trial content excluded from permanent loadouts")
	run.progression.set_starting_spell(Config.WAKE)
	_check(not run.progression.has_projectile(), "Wake is not a projectile")
	run.progression.add_starting_spell(Config.ICE)
	_check(run.progression.has_projectile() and not run.progression._can_react([]), "Dual ice allows piercing cards but not reaction cards")
	# A thin test wall splits both the history and the reach of the ice sheet.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.04, 1, 3)
	shape.shape = box
	wall.add_child(shape)
	run.add_child(wall)
	await _wait_ticks(4)
	app._set_view(app.View.PAUSED)
	var wake := run.combat.elemental.wake
	for i in 17:
		wake.sample(Vector3(-5 + i * 0.25, 0, 1), true)
	wake.lay(false)
	var path: PackedVector3Array = wake.tracks[0].points
	_check(is_equal_approx(path[0].distance_to(path[-1]), 3.0) and wake.tracks[0].life == 120
		and wake.tracks[0].radius == 0.4, "Three metre wake with 0.8 m width lasts two seconds")
	wake.sample(Vector3(-0.2, 0, 0), true)
	wake.sample(Vector3(0.2, 0, 0), true)
	wake.lay(true)
	_check(wake.tracks[-1].points.size() == 1 and wake.tracks[-1].life == 180, "Wall breaks history, lamp adds one second")
	var blocked := run._director.add_chaser(Vector3(-0.2, 0, 0))
	var target := run._director.add_chaser(Vector3(0.36, 0, 0))
	var damage := run.combat.elemental._apply_spell
	for i in 10:
		wake.advance(run._director.get_children(), damage)
	_check(target.health == target.max_health - 14 and blocked.health == blocked.max_health
		and is_equal_approx(target.status.speed_factor(), 0.7), "One hit per sheet, wall blocks nearby target")
	var other := Wake.new(run.combat)
	other.register_hit(target, Config.ICE)
	_check(target.status.freeze_ticks == 0, "Another caster cannot finish the combo")
	wake.register_hit(target, Config.ICE)
	_check(target.status.freeze_ticks == 36 and not target.advance_control(1.0 / 60.0)
		and run.combat.reaction_count == 0, "Freeze stops pursuit without any reaction")
	for i in 179:
		target.status.advance_tick()
		wake.sample(Vector3(0.2, 0, 0), true)
		wake.register_hit(target, Config.ICE)
		wake.register_hit(target, Config.WAKE)
	_check(target.status.freeze_ticks == 0 and wake.freezes == 1, "Three-second lockout")
	wake.sample(Vector3(0.2, 0, 0), true)
	wake.register_hit(target, Config.ICE)
	wake.register_hit(target, Config.WAKE)
	_check(wake.freezes == 2, "Both hit orders work after cooldown")
	wake.lay(false)
	_check(wake.tracks[-1].points.size() == 1 and wake.tracks[-1].radius == 0.6, "Stationary fallback")
	var late := run._director.add_chaser(Vector3(2, 0, 2))
	wake.register_hit(late, Config.WAKE)
	for i in 121:
		wake.sample(Vector3(0.2, 0, 0), true)
	wake.register_hit(late, Config.ICE)
	_check(late.status.freeze_ticks == 0, "Two-second combination window expires")
	var boss := run._director.add_boss(Vector3(6, 0, 0))
	wake.register_hit(boss, Config.ICE)
	wake.register_hit(boss, Config.WAKE)
	_check(boss.status.freeze_ticks == 0 and boss.status.frost_slow_ticks == 60
		and is_equal_approx(boss.status.speed_factor(), 0.85), "Boss gets 15 percent slow instead of freeze")
	for i in 60:
		boss.status.advance_tick()
	_check(boss.status.speed_factor() == 1.0, "Boss recovers")
	_test_guard(run)
	_test_shell(run)
	var snapshot := [run.elapsed_ticks, wake.tracks[0].life, run.health.shield, run.salt.ticks_left, run.combat.elemental.cooldowns.duplicate()]
	await create_timer(5.2 if OS.get_environment("ROUGUE_PAUSE_PROBE") == "1" else 0.1, true).timeout
	_check(snapshot == [run.elapsed_ticks, wake.tracks[0].life, run.health.shield, run.salt.ticks_left, run.combat.elemental.cooldowns], "Pause freezes trail, shield, tide and cooldowns")
	var original := run.run_seed
	run._finish(Run.Outcome.WON)
	_check(before == app._profile._data(), "Trial victory does not unlock or stamp the formal map")
	app._open_retry()
	app._confirm_retry()
	await process_frame
	run = app.active_run
	_check(run.tide_trial and run.run_seed == original and run.health.shield == 0 and run.combat.elemental.wake.hits == 0, "Same seed clears trial state")
	app._return_to_menu()
	await process_frame
	_click_button(app.entrance.actions.main)
	await process_frame
	run = app.active_run
	_check(run.simple_mode and run.progression.equipped_spells() == [Config.FIRE] and run.combat.elemental.wake == null, "Easy keeps its single fireball")
	print("M10.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _test_guard(run: Run) -> void:
	var actor := run._player
	var life := run.health
	var lamp := run.objective
	lamp.advance(Vector3.ZERO, true)
	actor.position = Vector3.RIGHT * 3.01
	actor.impulse = Vector3.LEFT * 2
	actor.apply_movement(Vector2.LEFT, lamp, 1, 1.0 / 60)
	_check(not actor.entered_field and not actor.left_field, "Forced displacement cannot count as walking")
	actor.position = Vector3.RIGHT * 3.2
	actor.left_field = true
	life.advance_tide(actor, lamp, 2)
	actor.left_field = false
	actor.position = Vector3.ZERO
	actor.entered_field = true
	_check(not life.advance_tide(actor, lamp, 91), "Returning one frame early gives nothing")
	life.outside_since = 2
	lamp.advance(Vector3.ZERO, true)
	_check(not life.advance_tide(actor, lamp, 92) and life.outside_since == -1, "Lamp recall cancels the pending shield")
	lamp.advance(Vector3.ZERO, true)
	life.current_health = 0
	life.outside_since = 2
	_check(not life.advance_tide(actor, lamp, 93) and life.outside_since == -1, "No shield on incapacitation")
	life.current_health = 100
	life.outside_since = 4
	_check(life.advance_tide(actor, lamp, 94) and life.shield == 12 and life.shield_until == 274 and life.shield_ready == 574, "Active return at exactly 90 ticks")
	life.take_damage(7)
	_check(life.current_health == 100 and life.shield == 5, "Shield absorbs incoming damage first")
	life.protection_ticks = 0
	life.take_damage(8)
	_check(life.current_health == 97 and life.shield == 0, "Damage overflow reaches HP")
	life.outside_since = 200
	_check(not life.advance_tide(actor, lamp, 573), "Cooldown blocks early re-entry")
	life.outside_since = 200
	_check(life.advance_tide(actor, lamp, 574), "Cooldown expires")
	life.advance_tide(actor, lamp, 754)
	_check(life.shield == 0, "Unused shield expires")


func _test_shell(run: Run) -> void:
	var shell := run._director.add_enemy(Config.SHELL, Vector3(0, 0, -4)) as Shell
	var salt := run.salt
	salt.phase = Salt.Phase.FLOOD
	salt.ticks_left = 120
	shell.advance_tide(salt, 100)
	_check(shell.effective_damage(20) == 10, "Low-ground plating halves damage")
	shell.position = Vector3.ZERO
	shell.advance_tide(salt, 110)
	_check(shell.state == Shell.State.OPEN and shell.effective_damage(20) == 20, "High ground opens shell early")
	salt.phase = Salt.Phase.CALM
	shell.advance_tide(salt, 220)
	shell.advance_tide(salt, 399)
	_check(shell.state == Shell.State.OPEN, "Shell remains exposed after ebb")
	shell.advance_tide(salt, 400)
	_check(shell.state == Shell.State.REST, "Shell closes after three seconds")
