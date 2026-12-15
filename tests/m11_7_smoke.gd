extends SceneTree
## Run with an isolated player profile. The fixtures advance only the simulated clock.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Config = preload("res://game/content/combat_config.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Watch = Run.Watch
const Heroes = Watch.Heroes
const Lang = preload("res://game/ui/language.gd")
var failures := 0
var path := "user://watch-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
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
	var panel = current_scene.watch_panel
	if panel.visible:
		for node in panel.find_children("*", "Control", true, false):
			if node.is_visible_in_tree() and (node is Label or node is Button):
				_check(root.get_visible_rect().encloses(node.get_global_rect()), "Layout " + node.text)
				if Lang.english:
					_check(not RegEx.create_from_string("[一-龥]").search(node.text), "English " + node.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _waves(app: Node, count: int) -> void:
	var run := app.active_run as Run
	run.set_physics_process(false)
	run.combat.auto_cast = false
	var w := run.watch
	for i in count:
		var wave := w.wave
		var attacks := 0
		while w.pending.size() and attacks < 50:
			run.elapsed_ticks = w.next_tick - 1
			run._physics_process(1.0 / 60)
			attacks += 1
		_check(w.pending.is_empty() and run.enemy_count() == w.total, "Full wave %d" % wave)
		if wave == 2:
			if w._strike == 0:
				run.elapsed_ticks = w._attack_tick
				w.advance(run)
			_check(w._strike == 1, "First telegraph")
			var hp := run.health.current_health
			run.elapsed_ticks = w._attack_tick
			w.advance(run)
			_check(run.health.current_health == hp - 16 and w._strike == 2, "First strike")
			run.health.protection_ticks = 0
			run.elapsed_ticks = w._attack_tick
			w.advance(run)
			_check(run.health.current_health == hp - 24 and not w._strike, "Weaker second strike")
			if not Lang.english and w.mode == Watch.ELITE:
				w.elite.position = run._player.position + Vector3(2,0,1)
				for enemy in run._director.get_children():
					if enemy != w.elite:
						enemy.position *= 0.4
				w._attack_tick = run.elapsed_ticks
				w.advance(run)
				run.elapsed_ticks += 24
				w.advance(run)
				await _screen("zh-double")
		if wave == 3:
			var foe = w.elite
			if not Lang.english and w.mode == Watch.ELITE:
				foe.position = run._player.position + Vector3(2,0,1)
				w._attack_tick = run.elapsed_ticks
				w.advance(run)
				await _screen("zh-shell")
			foe.shell_front = foe.position.direction_to(run._player.position)
			_check(foe.effective_damage(100) == 65, "Guard front")
			foe.shell_front *= -1
			_check(foe.effective_damage(100) == 165, "Exposed back")
		if wave == 4:
			w.elite.position += Vector3.RIGHT
			w.advance(run)
			_check(not w.followers.is_empty(), "Pathfinder column")
		for enemy in run._director.get_children():
			run.combat._resolve_hit(enemy, 999999)
		await process_frame
		run._physics_process(1.0 / 60)
		var round_count := 0
		while run.progression.offer_id and round_count < 30:
			if app._shown_offer == 0:
				await process_frame
			app._choose_upgrade(0)
			round_count += 1
			if not run.progression.offer_id:
				run._physics_process(1.0 / 60)
		_check(w.cleared == wave and not run.progression.offer_id, "Cleared with no offers %d" % wave)


func _verify() -> void:
	var legacy := Profile.new(path)._data()
	legacy.erase("watch")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var panel = app.watch_panel
	var profile := app._profile as Profile
	app.entrance.actions.watch.pressed.emit()
	for b in panel.modes:
		b.pressed.emit()
		panel.start.pressed.emit()
		_check(panel.start.disabled and app.active_run == null, "Fresh lock")
	await _screen("zh-locked")
	panel.cancel.pressed.emit()
	profile.settle("mine", Config.HARD, true, 1234, {})
	app.entrance.actions.watch.pressed.emit()
	panel.modes[0].pressed.emit()
	_check(not panel.start.disabled and not profile.can_watch(Watch.MASTERY), "One map threshold")
	panel.start.pressed.emit()
	var run := app.active_run as Run
	var seed_before := run.run_seed
	_check(run.watch != null and run.time_limit_seconds == 0 and run.events.schedule.is_empty(), "Separate director")
	_check(not run._director.enabled and run.objective.stations.all(func(s): return s.locked and not s.visible), "No stations")
	await _waves(app, 3)
	_check(run.outcome == Run.Outcome.WON and profile.watch.elite_ms > 0 and not app.chapter_return.visible, "Elite clear")
	_check(profile.codex.cleared(1) == 1 and not profile.stamps.has("wasteland"), "No false completion")
	app.retry_button.pressed.emit()
	_check(app.active_run.run_seed == seed_before and app.active_run.watch.wave == 1, "Seed retry")
	app._restart_run()
	_check(app.active_run.run_seed != seed_before and app.active_run.watch.mode == Watch.ELITE, "Fresh seed")
	app._return_to_menu()
	var backup := Profile.new(path)
	_check(backup.watch.elite_ms > 0, "Best time on disk")
	profile.unlock_hero(Heroes.THUNDERCALLER)
	for key in Profile.Codex.ESSENCE:
		profile.settle(key, Config.NORMAL, true, 1234, {})
	_check(profile.can_watch(Watch.MASTERY) and not profile.can_watch(Watch.ENDLESS), "Normal completion")
	for hero in profile.unlocked_heroes:
		app.entrance.actions.watch.pressed.emit()
		panel.modes[1].pressed.emit()
		for i in 3:
			if panel.hero == hero:
				break
			panel.hero_button.pressed.emit()
		if hero == Heroes.LAMPLIGHTER:
			await _screen("zh-mastery")
		panel.start.pressed.emit()
		run = app.active_run
		_check(run.setup.specialized and run.progression.equipped_spells().size() == 1, "Mastery loadout")
		for skill in Watch.STARTERS[hero]:
			_check(run.progression.upgrade_stacks.has(skill), String(skill))
		await _waves(app, 3)
		_check(String(hero) in profile.watch.mastered, "Earned " + String(hero))
		app._return_to_menu()
	var single := Setup.player_pick(Heroes.LAMPLIGHTER, &"")
	app._start_run(Setup.new(Setup.MINE, 11017, {1: single}, Config.NORMAL))
	_check(app.active_run.progression.upgrade_stacks.has(&"fire_embers"), "Use earned mastery")
	app._return_to_menu()
	app._start_run(Setup.new(Setup.MINE, 11017, {1: Setup.player_pick(Heroes.LAMPLIGHTER, Config.VOLT)}, Config.NORMAL))
	_check(app.active_run.progression.upgrade_stacks.is_empty(), "Secondary excludes mastery")
	app._return_to_menu()
	app.select_difficulty(Config.EASY)
	app._start_local(Setup.TRIAL)
	_check(app.active_run.simple_mode and app.active_run.watch == null and app.active_run.progression.upgrade_stacks.is_empty(), "Easy trial")
	app._return_to_menu()
	for key in Profile.Codex.ESSENCE:
		profile.settle(key, Config.NIGHTMARE, true, 1234, {})
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	profile = app._profile
	panel = app.watch_panel
	app.entrance.actions.watch.pressed.emit()
	panel.modes[1].pressed.emit()
	await _screen("en-mastery")
	panel.modes[2].pressed.emit()
	await _screen("en-watch")
	_check(profile.watch.mastered.size() == 3 and not panel.start.disabled, "Restored heroes and nightmare")
	panel.start.pressed.emit()
	run = app.active_run
	run.elapsed_ticks = 721 * 60
	await _waves(app, 3)
	_check(paused and panel.visible and run.watch.waiting, "Paused at camp")
	var tick := run.elapsed_ticks
	await _screen("en-camp")
	run._physics_process(1.0 / 60)
	_check(tick == run.elapsed_ticks, "No combat drift")
	var hp := run.health.current_health
	panel.start.pressed.emit()
	_check(run.watch.wave == 4 and run.health.current_health == mini(run.health.max_health, hp + 20) and not paused, "Continue")
	await _waves(app, 3)
	panel.cancel.pressed.emit()
	await _screen("en-results")
	_check(run.outcome == Run.Outcome.WON and profile.watch.extracted == 6, "Extraction")
	app._open_retry()
	await _waves(app, 3)
	panel.start.pressed.emit()
	app.active_run.health.current_health = 0
	app.active_run._physics_process(1.0 / 60)
	_check(app.active_run.outcome == Run.Outcome.DEFEATED and Profile.new(path).watch.extracted == 6, "Keep prior extraction")
	app._return_to_menu()
	await process_frame
	OS.delay_msec(150) # Let the audio mixer release the last map track.
	print("M11.7 smoke finished with %d failure(s)." % failures)
	quit(failures)
