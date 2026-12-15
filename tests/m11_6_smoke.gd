extends SceneTree
## Run with an isolated player profile. The fixtures advance only the simulated clock.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")
const Events = preload("res://game/run/run_events.gd")
const Lang = preload("res://game/ui/language.gd")
var failures := 0
var path := "user://events-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = path
			node._use_touch = OS.get_environment("ROUGUE_SOLO_DESKTOP") != "1")
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + label)


func _screen(tag: String) -> void:
	for i in 4:
		await process_frame
	var panel = current_scene.event_panel
	if panel.visible:
		for node in panel.find_children("*", "Control", true, false):
			if node.is_visible_in_tree() and (node is Label or node is Button):
				_check(root.get_visible_rect().encloses(node.get_global_rect()), "Layout " + node.text)
				if Lang.english:
					_check(not RegEx.create_from_string("[一-龥]").search(node.text), "English " + node.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _tick(run: Run, tick: int) -> void:
	run.elapsed_ticks = tick
	run.events.advance(run)


func _start(app: Node, difficulty: StringName) -> Run:
	var pick := Setup.player_pick(Setup.Heroes.LAMPLIGHTER, Config.VOLT)
	app._start_run(Setup.new(Setup.WASTELAND, 11016, {1: pick}, difficulty))
	var run := app.active_run as Run
	run.arrival = null
	run.set_physics_process(false)
	return run


func _contracts(app: Node) -> void:
	for diff in [Config.HARD, Config.NIGHTMARE]:
		var n: bool = diff == Config.NIGHTMARE
		for id in ["wind", "ice", "glass", "fire", "volt"]:
			var run := _start(app, diff)
			var ev := run.events
			_tick(run, 1800)
			_check("ice" not in ev.options and "fire" not in ev.options, "No unusable deals")
			var m := run.combat.elemental
			var target := run._director.add_chaser(Vector3(0.2, 0, 0))
			var other := run._director.add_chaser(Vector3(0.6, 0, 0))
			target.health = 100
			other.health = 100
			m._enemies = run._director.get_children()
			var speed := run._player.move_speed
			ev.options.assign([id])
			_check(not ev.choose(run, 8, id) and not ev.choose(run, 1, "bogus"), "Reject invalid requests")
			_check(ev.choose(run, 1, id) and not ev.choose(run, 1, id), "Apply once")
			match id:
				"wind":
					_check(run.health.max_health == (80 if n else 85) and is_equal_approx(run._player.move_speed, speed * (1.35 if n else 1.25)), "Wind")
				"glass":
					run.combat._resolve_hit(target, 10)
					_check(run.health.current_health == (65 if n else 70) and target.health == (82 if n else 84), "Glass")
				"ice":
					m.skills._freeze(target, 60)
					_check(target.status.freeze_ticks == (120 if n else 108) and is_equal_approx(run._player.move_speed, speed * (0.93 if n else 0.95)), "Ice")
				"fire":
					run.fire_trail._leave_field(Vector3.ZERO, 1801, run.combat)
					var field: Dictionary = run.fire_trail.fields[0]
					_check(is_equal_approx(field.radius, run.fire_trail._embers.radius * (2.3 if n else 2.0)), "Field radius")
					var bolt := m.spawn_bolt(Config.spell(Config.FIRE), {}, 20, Vector3.ZERO, Vector3.RIGHT, false, false)
					m._on_bolt_hit(bolt, target, target.position)
					_check(target.health == (86 if n else 85) and other.health == 80, "Direct penalty only")
				"volt":
					target.position.x = 2.6
					m._pulse_damage = 5
					m._advance_pulse()
					_check(m._next_pulse == (12 if n else 15) and target.health == 100 and other.health == 95, "Pulse cadence and reach")
			_tick(run, 245 * 60)
			_check(id not in ev.options, "No repeated pact")
			app._return_to_menu()


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var panel = app.event_panel
	var run := _start(app, Config.EASY)
	_check(run.events.schedule.is_empty(), "No beginner events")
	app._return_to_menu()
	app._start_local(Setup.TRIAL)
	_check(app.active_run.events.schedule.is_empty(), "Trial unaffected")
	app._return_to_menu()
	run = _start(app, Config.NORMAL)
	var ev := run.events
	_tick(run, 45 * 60)
	_check(ev.kind == "camp" and not ev.choose(run, 1, "heal"), "No wasted heal")
	run.health.take_damage(40)
	_check(ev.choose(run, 1, "heal") and run.health.current_health == 90, "Restore 30")
	_tick(run, 180 * 60)
	_check(ev.kind == "trial" and ev.choose(run, 2, "dodge"), "Normal job")
	run.health.hits_taken += 1
	_tick(run, run.elapsed_ticks + 1)
	_check(ev.task == "" and ev.materials == 0 and run.progression.free_upgrades == 0, "Failure has no penalty")
	app._return_to_menu()
	_contracts(app)
	await process_frame
	run = _start(app, Config.HARD)
	ev = run.events
	_tick(run, 1800)
	var offered := ev.options.duplicate()
	_check(ev.kind == "market" and "volt" in offered and offered.size() == 2, "Two legal options")
	await _screen("zh-invite")
	app.event_button.pressed.emit()
	panel.options[1].pressed.emit()
	run.set_physics_process(true)
	await _screen("zh-market")
	_check(paused and run.elapsed_ticks == 1800 and run.combat.elemental._combat_ticks == 0, "Combat frozen")
	run.set_physics_process(false)
	panel.leave.pressed.emit()
	_check(not paused and ev.options == offered and ev.contracts.is_empty(), "Later keeps offer")
	app._open_event()
	panel.skip.pressed.emit()
	_check(not paused and ev.kind == "" and ev.contracts.is_empty() and run.health.max_health == 100, "Safe decline")
	_tick(run, 95 * 60)
	app._open_event()
	panel.options[0].pressed.emit()
	await _screen("zh-job")
	panel.accept.pressed.emit()
	run.defeated_count = 16
	_tick(run, run.elapsed_ticks + 1)
	_tick(run, run.elapsed_ticks + 1)
	_check(ev.materials == 1 and run.progression.free_upgrades == 1, "Hunt grants once")
	run.progression.grant_experience(10)
	run.next_upgrade_round()
	_check(run.progression.free_offer, "Free pick before overflow")
	run.choose_upgrade(run.progression.offer_id, run.progression.offer_options[0])
	_check(run.progression.experience == 10, "XP retained")
	run._finish(Run.Outcome.WON)
	_check(app._profile.codex.wallets.wasteland == 5, "Hard win plus one material")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run
	run.set_physics_process(false)
	_tick(run, 1800)
	_check(run.events.options == offered and run.events.materials == 0 and run.run_seed == 11016, "Retry same ticket, clean state")
	_tick(run, 65 * 60)
	_check(run.events.kind == "" and not run.events.choose(run, 1, "volt"), "Expiration")
	app._return_to_menu()
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	panel = app.event_panel
	run = _start(app, Config.NIGHTMARE)
	ev = run.events
	_tick(run, 1079)
	_check(ev.kind.is_empty(), "Nightmare first 17 seconds")
	_tick(run, 1080)
	_check(ev.kind == "market", "Nightmare first market at 18s")
	app._open_event()
	panel.options[0].pressed.emit()
	await _screen("en-market")
	panel.accept.pressed.emit()
	_check(ev.contracts == ["volt"] and not paused, "Sign after preview")
	_tick(run, 95 * 60)
	ev.choose(run, ev.ticket, "dodge")
	_tick(run, ev.deadline)
	_check(ev.materials == 2 and run.progression.free_upgrades == 1, "Nightmare bonus")
	_tick(run, 160 * 60)
	app._open_event()
	panel.options[1].pressed.emit()
	await _screen("en-camp")
	panel.accept.pressed.emit()
	_check(run.progression.rerolls == 3, "Camp reroll")
	run._finish(Run.Outcome.DEFEATED)
	await _screen("en-results")
	_check(app._profile.codex.wallets.wasteland == 8 and root.get_visible_rect().encloses(app.overlay_return.get_global_rect()), "Results and bonus")
	app._return_to_menu()
	await process_frame
	OS.delay_msec(120)
	print("M11.6 smoke finished with %d failure(s)." % failures)
	quit(failures)
