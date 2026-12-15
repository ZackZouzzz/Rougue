extends SceneTree
## Also runs externally with --main-pack against each export. Always use a disposable profile.
const Setup = preload("res://game/run/run_setup.gd")
const Lang = preload("res://game/ui/language.gd")
const Config = preload("res://game/content/combat_config.gd")
const Run = preload("res://game/run/run.gd")
var failures := 0
var profile := "user://solo-check-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var mobile := OS.get_environment("ROUGUE_SOLO_DESKTOP") != "1"
var han := RegEx.create_from_string("[一-龥]")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = mobile)
	_verify.call_deferred()


func _check(ok: bool, message: String) -> void:
	print("PASS | " if ok else "FAIL | ", message)
	failures += int(not ok)


func _inspect(node: Node) -> void:
	if node is Label or node is Label3D or node is Button:
		if node.is_visible_in_tree() and node != current_scene.language_button:
			var value: String = node.text
			if han.search(value) or value.contains("Co-op") or value.contains("Lobby"):
				_check(false, str(node.get_path()) + " " + value)
			if node is OptionButton or node is MenuButton:
				var popup: PopupMenu = node.get_popup()
				for index in popup.item_count:
					if han.search(popup.get_item_text(index)):
						_check(false, "Untranslated item " + popup.get_item_text(index))
	for child in node.get_children():
		_inspect(child)


func _screen(tag: String) -> void:
	for frame in 4:
		await process_frame
	if Lang.english:
		_inspect(current_scene)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	await _screen("cn")
	_check(not Lang.english and app.entrance.actions.main.text == "三分钟试玩", "Chinese first launch")
	_check(app.lan == null and not app.has_node("LanSession") and not app.in_match, "No lobby or network session")
	app.select_difficulty(Config.NORMAL)
	var hash_before := Config.fingerprint()
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	await _screen("en")
	_check(Lang.english and app.entrance.actions.main.text == "3-Minute Trial" and app.selected_difficulty() == Config.NORMAL, "English with profile intact")
	_check(Config.fingerprint() == hash_before, "Language does not invalidate expedition saves")
	reload_current_scene()
	await scene_changed
	app = current_scene
	_check(Lang.english and app.language_button.text == "简体中文", "Language persisted across scene restart")
	app.entrance.actions.stamps.pressed.emit()
	await _screen("stamps")
	app.book.back.emit()
	app.entrance.actions.lone.pressed.emit()
	await _screen("challenge")
	app._close_challenge()
	app._profile.unlock_expedition()
	app.entrance.actions.trip.pressed.emit()
	await _screen("trip")
	app._close_itinerary()
	app.select_difficulty(Config.EASY)
	app.entrance.actions.main.pressed.emit()
	await _screen("trial")
	var run := app.active_run as Run
	_check(run.simple_mode and run.party == null and run.progression.equipped_spells() == [Config.FIRE], "Solo fireball")
	run.progression.grant_experience(3)
	await _screen("level")
	_check(paused and app._shown_offer > 0, "Upgrade pauses play")
	app._choose_upgrade(0)
	await process_frame
	app.pause_button.pressed.emit()
	await _screen("pause")
	_check(app.overlay_title.text == "Paused", "Pause overlay")
	app._return_to_menu()
	await process_frame
	app.select_difficulty(Config.NORMAL)
	for id in [&"wasteland", &"ferry", &"mine", &"salt", &"city", &"cavern", &"echo_mine", &"salt_lab"]:
		app._start_local(id)
		run = app.active_run as Run
		run.touch_movement = Vector2.RIGHT
		await _screen(String(id))
		_check(run.elapsed_ticks > 0 and run.party == null and not run.is_replica, "Solo " + String(id))
		run.touch_movement = Vector2.ZERO
		app._toggle_lamp()
		await _screen(String(id) + "-placed")
		if mobile:
			_check(not app.objective_hint.text.contains("Space"), "Touch hint " + String(id))
		if id == &"wasteland":
			await _fire_tree(app, "en-tree")
		if id == &"echo_mine":
			for card in Config.upgrade_ids():
				var content: String = app._describe_upgrade(card)
				_check(not han.search(content) and not content.contains("{recall}"), "English " + String(card))
			run.progression.grant_experience(6)
			await _screen("cards")
			while paused and app._shown_offer > 0:
				app._choose_upgrade(0)
				await process_frame
			run._finish(Run.Outcome.DEFEATED)
			await _screen("results")
			app._open_retry()
			await _screen("retry")
			app._confirm_retry()
			await process_frame
			_check(app.active_run.setup.echo_trial and not app.in_match, "Solo retry")
		app._return_to_menu()
		await process_frame
	await _dual(app, "en")
	await _fusion(app, "en")
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	_check(not Lang.english and app.entrance.actions.main.text == "三分钟试玩" and app._profile.expedition_unlocked, "Switch back to Chinese with unlocks")
	app.select_difficulty(Config.NORMAL)
	app._start_local(&"wasteland")
	await _screen("zh-map")
	await _fire_tree(app, "zh-tree")
	app._return_to_menu()
	await process_frame
	await _dual(app, "zh")
	await _fusion(app, "zh")
	OS.delay_msec(160)
	print("Solo language smoke finished with %d failure(s)." % failures)
	quit(failures)


func _fire_tree(app: Node, tag: String) -> void:
	while app.active_run.elapsed_ticks == 0:
		await physics_frame
	var p = app.active_run.progression
	p.grant_experience(80)
	await _screen(tag + "-root")
	_check(paused and app.fire_panel.visible and p.offer_options[0] == Config.FireTree.ROOT, "First fire card")
	app.fire_panel.refresh.pressed.emit()
	_check(paused and p.rerolls == 1 and p.experience == 80, "Reroll stays paused")
	for i in 7:
		app._choose_upgrade(0)
		await process_frame
		await process_frame
		if i == 2:
			await _screen(tag)
	_check(p.offer_options[0] == Config.FireTree.ULT, "Evolution available")
	app.fire_panel._nodes[Config.FireTree.ULT].pressed.emit()
	await _screen(tag + "-ult")
	var panel: Control = app.get_node("UI/UpgradeOverlay/Center/Panel")
	_check(not panel.get_global_rect().intersects(app.fire_panel.get_global_rect()) and
		root.get_visible_rect().encloses(app.fire_panel.get_global_rect()) and
		root.get_visible_rect().encloses(panel.get_global_rect()), "Both panels fit")
	app._choose_upgrade(0)
	await process_frame
	_check(not paused and p.upgrade_stacks.has(Config.FireTree.ULT), "Evolution resumes combat")
	app.active_run.progression.grant_experience(19)
	await _screen(tag + "-cap")
	app.fire_panel.tabs[1].pressed.emit()
	await _screen(tag + "-volt")
	_check(app.fire_panel._nodes.has(&"volt_avatar"), "Switch to Volt after fire evolution")
	app._choose_upgrade(0)
	await process_frame


func _fusion(app: Node, tag: String) -> void:
	var pick := Setup.player_pick(Setup.Heroes.LAMPLIGHTER, Config.ICE)
	app._start_run(Setup.new(Setup.WASTELAND, 9413, {1: pick}, Config.NORMAL))
	var run := app.active_run as Run
	run.touch_movement = Vector2.RIGHT
	await _screen(tag + "-entry2")
	var p := run.progression
	p.grant_experience(3)
	await _screen(tag + "-offer")
	var ui = app.fire_panel
	ui.fusion_tab.pressed.emit()
	await _screen(tag + "-recipes")
	ui.guide_buttons[&"fusion_mist"].pressed.emit()
	await _screen(tag + "-track")
	_check(p.tracked_recipe == &"fusion_mist" and p.rerolls == 2 and paused, "Track mist without spending a reroll")
	app._choose_upgrade(p.offer_options.find(&"fire_ignite"))
	await process_frame
	for id in [&"fire_embers", &"ice_chill", &"ice_steps"]:
		p.grant_upgrade(id)
	p.grant_relics(1)
	await _screen(tag + "-fusion")
	_check(p.offer_options[1] == &"fusion_mist" and ui._recipes.visible, "Eligible fusion")
	app._choose_upgrade(1)
	await process_frame
	for id in [&"fire_spread", &"ice_pierce", &"ice_shuttle", &"ice_split", &"fusion_crystal"]:
		p.grant_upgrade(id)
	p.grant_relics(1)
	await _screen(tag + "-legend")
	_check(p.offer_options[1] == &"legend_mist" and root.get_visible_rect().encloses(ui.get_global_rect()), "Legend ready, both recipes fit")
	app._choose_upgrade(1)
	await process_frame
	_check(not paused and p.upgrade_stacks.has(&"legend_mist") and not p.can_learn(&"legend_crystal"), "Evolution budget respected")
	app._return_to_menu()
	await process_frame


func _dual(app: Node, tag: String) -> void:
	var pick := Setup.player_pick(Setup.Heroes.NIGHTWATCH, Config.WIND)
	app._start_run(Setup.new(Setup.WASTELAND, 9413, {1: pick}, Config.HARD))
	var run := app.active_run as Run
	run.touch_movement = Vector2.RIGHT
	await _screen(tag + "-entry")
	run.progression.grant_experience(15)
	await _screen(tag + "-ice")
	_check(run.progression.offer_options.slice(0, 2) == [&"ice_chill", &"wind_pressure"], "Dual skill draft")
	app.fire_panel.tabs[1].pressed.emit()
	app.fire_panel._nodes[&"wind_eye"].pressed.emit()
	await _screen(tag + "-wind")
	var panel: Control = app.get_node("UI/UpgradeOverlay/Center/Panel")
	_check(root.get_visible_rect().encloses(app.fire_panel.get_global_rect()) and root.get_visible_rect().encloses(panel.get_global_rect()), "Dual panels fit")
	app._choose_upgrade(1)
	await _screen(tag + "-orbit")
	_check(run.progression.offer_options[0] == &"wind_orbit", "Follow the chosen branch")
	app._choose_upgrade(0)
	await _screen(tag + "-blades")
	app._choose_upgrade(0)
	await _screen(tag + "-play")
	_check(not paused and run.progression.upgrade_stacks.has(&"wind_blades"), "Dual draft resumed")
	app._return_to_menu()
	await process_frame
