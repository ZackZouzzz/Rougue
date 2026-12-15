extends SceneTree
## Controlled timeline for visual review. Use ROUGUE_SOLO_SHOTS to save frames.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const Lang = Run.Lang
var path := "user://ember-hud-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node) -> void:
		if node.name == &"App":
			node.profile_path = path
			node._use_touch = true)
	_verify.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		failures += 1


func _screen(tag: String) -> void:
	for i in 3:
		await process_frame
	var warning := current_scene.get_node("UI/RunHUD/ObjectiveSummary/Warning") as Label
	_check(warning.is_visible_in_tree() and root.get_visible_rect().encloses(warning.get_global_rect()), "Missing " + tag)
	_check(warning.get_line_count() <= 2, "Wrapped " + tag)
	if Lang.english:
		_check(not RegEx.create_from_string("[一-龥]").search(warning.text), "Translation " + tag)
	print(tag, " ", warning.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	for language in ["zh", "en"]:
		if language == "en":
			app._switch_language()
			await scene_changed
			app = current_scene
		app._arrivals_seen[S.WASTELAND] = true
		app._start_run(S.new(S.WASTELAND, 3202))
		var run := app.active_run as Run
		run.set_physics_process(false)
		run.combat.auto_cast = false
		var obj := run.objective
		var event := run.beacon_ember
		var director := run._director
		run._player.position = obj.stations[2].position
		run.request_lamp_toggle()
		run._physics_process(1.0 / 60.0)
		obj.charged_ticks = 167
		run._physics_process(1.0 / 60.0)
		await _screen(language + "-guide")
		var guide := director.enemy_at(event.carrier_id)
		var origin := guide.position
		app._set_view(app.View.PAUSED)
		run.set_physics_process(true)
		for i in 4:
			await process_frame
		_check(paused and guide.position == origin and obj.charged_ticks == 168, "Pause freezes guide and station")
		run.set_physics_process(false)
		app._resume()
		guide.position = obj.lamp.position + Vector3(-3.85, 0, -1.65)
		run.combat._resolve_hit(guide, 999)
		await _screen(language + "-ember")
		run._player.position = event.ember.position
		run._physics_process(1.0 / 60.0)
		await _screen(language + "-return")
		run._player.position = obj.lamp.position + Vector3(0.55, 0, -0.5)
		if Lang.english:
			while director.can_add_encounter_enemy(S.Config.CHARGER):
				director.add_enemy(S.Config.CHARGER, Vector3(10, 0, -6))
		else:
			for enemy in director.get_children():
				if enemy is Run.BeaconEmber.Charger:
					enemy.free()
		obj.charged_ticks = 359
		run._physics_process(1.0 / 60.0)
		_check(event.pincer_started == Lang.english, "Correct final wave")
		await _screen(language + "-impact")
		run._finish(Run.Outcome.DEFEATED)
		await process_frame
		_check(app.retry_details.text.contains(Lang.t("已拾余烬")), "Ember result")
		if not shots.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(shots.path_join(language + "-result.png"))
		app._open_retry()
		app._confirm_retry()
		var retry := app.active_run as Run
		retry.set_physics_process(false)
		retry.combat.auto_cast = false
		var next := retry.beacon_ember
		_check(retry != run and retry.run_seed == 3202 and not next.collected and next.carrier_id == 0,
			"Retry starts clean")
		retry._player.position = retry.objective.stations[2].position
		retry.request_lamp_toggle()
		retry._physics_process(1.0 / 60.0)
		retry.objective.charged_ticks = 167
		retry._physics_process(1.0 / 60.0)
		_check(retry._director.enemy_at(next.carrier_id).position.is_equal_approx(origin), "Rechallenge direction")
		app._return_to_menu()
		await process_frame
	Lang.english = false
	OS.delay_msec(160)
	print("Beacon HUD finished with %d failure(s)." % failures)
	quit(int(failures > 0))
