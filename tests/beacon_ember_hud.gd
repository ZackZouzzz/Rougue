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
	var action := current_scene.get_node("UI/RunHUD/ObjectiveSummary/Action") as Label
	var width := action.get_theme_font("font").get_string_size(action.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		action.get_theme_font_size("font_size")).x
	_check(width <= action.size.x, "Clipped progress " + tag)
	if tag.ends_with("-impact") or tag.ends_with("-return"):
		_check(action.text.contains("(+20%)"), "Missing gain " + tag)
	if tag.ends_with("-guide"):
		_check(warning.text.contains("+20%"), "Explain the reward before leaving the circle")
	if tag.ends_with("-return"):
		_check(current_scene.guide_arrow.is_visible_in_tree(), "Missing return arrow " + tag)
	if tag.ends_with("-impact"):
		_check(not current_scene.guide_arrow.visible, "Avoid steering into the warning " + tag)
	_check(warning.is_visible_in_tree() and root.get_visible_rect().encloses(warning.get_global_rect()), "Missing " + tag)
	_check(warning.get_line_count() <= 2, "Wrapped " + tag)
	if Lang.english:
		_check(not RegEx.create_from_string("[一-龥]").search(warning.text), "Translation " + tag)
		_check(not RegEx.create_from_string("[一-龥]").search(action.text), "Progress translation " + tag)
	print(tag, " ", warning.text)
	await _capture(tag)


func _result_screen(tag: String) -> void:
	for i in 3:
		await process_frame
	var app := current_scene
	for control: Control in [app.overlay_title.get_parent().get_parent(), app.overlay_title, app.overlay_summary, app.retry_details, app.retry_button,
			app.restart_button, app.overlay_return]:
		_check(control.is_visible_in_tree() and root.get_visible_rect().encloses(control.get_global_rect()),
			"Result control clipped " + tag + " " + str(control.name))
	if Lang.english:
		_check(not RegEx.create_from_string("[一-龥]").search(app.retry_details.text), "Result translation " + tag)
	print(tag, " ", app.retry_details.text)
	await _capture(tag)


func _capture(tag: String) -> void:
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
		run._player.position = obj.lamp.position + Vector3(-3.25, 0, -0.5)
		run._physics_process(1.0 / 60.0)
		_check(guide.intercept_multiplier == 4 and event.hint(run._player.position).contains("×4"), "Visible intercept")
		await _screen(language + "-intercept")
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
		var first := event.summary()
		_check(first.contains(Lang.t("已拾余烬")) and first.contains(Lang.t("未点亮")) and event.record.exits == 1
			and app.retry_details.text.contains(Lang.t("本局  %s") % first), "First result")
		await _result_screen(language + "-result")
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
		retry.elapsed_ticks = 479
		retry.objective.charged_ticks = 479
		retry._physics_process(1.0 / 60.0)
		retry._finish(Run.Outcome.DEFEATED)
		var details: String = app.retry_details.text
		_check(details.contains(Lang.t("上局  %s") % first) and details.contains(Lang.t("本局  %s") % next.summary())
			and next.summary().contains(Lang.t("%.1f 秒") % 8.0) and next.summary().contains(Lang.t("未拾余烬"))
			and next.record.exits == 0, "Previous attempt, current attempt and elapsed charge time")
		await _result_screen(language + "-compare")
		app._open_retry()
		app._cancel_retry()
		_check(app.retry_details.text == details, "Cancel keeps the comparison intact")
		var second := next.summary()
		app._open_retry()
		app._confirm_retry()
		var third := app.active_run as Run
		third.set_physics_process(false)
		third.combat.auto_cast = false
		third._player.position = third.objective.stations[0].position
		third.request_lamp_toggle()
		third._physics_process(1.0 / 60.0)
		third.objective.charged_ticks = 167
		third._physics_process(1.0 / 60.0)
		# Controlled first-clear layout with event rewards and a different first station.
		third.elapsed_ticks = 540
		for station in third.objective.stations:
			third.objective.add_charge(station, 480)
		third.events.materials = 2
		third.health.charm.id = app.Charm.COPPER
		third.health.charm.uses = 12
		third.health.charm.total = 120
		app._profile.frost_unlocked = false
		third._finish(Run.Outcome.WON)
		_check(app.retry_details.text.contains(Lang.t("上局  %s") % second) and not app.retry_details.text.contains(first),
			"Only the immediately previous attempt is retained")
		await _result_screen(language + "-clear")
		app._restart_run()
		_check(app._previous_ember.is_empty(), "Fresh seed has no history")
		app._return_to_menu()
		await process_frame
	Lang.english = false
	OS.delay_msec(160)
	print("Beacon HUD finished with %d failure(s)." % failures)
	quit(int(failures > 0))
