extends "res://tests/m4_1_smoke.gd"


var _touch_profile := "user://touch-profile-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _use_normal_difficulty(app: Node) -> void:
	# Reloading after a language change must use the same disposable profile.
	app.profile_path = _touch_profile
	app._use_touch = true
	super(app)


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	_tap_control(app.entrance.actions.options)
	await process_frame
	_tap_control(app.quality_menu)
	await process_frame
	_check(app.quality_menu.get_popup().visible, "Show quality popup")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(app.entrance.page == "options" and not app.quality_menu.get_popup().visible,
		"Back dismisses only the foreground popup")
	if not await _choose_option(app.entrance.volume_menus[app.Preferences.MUSIC], 4):
		quit(1)
		return
	if not await _choose_option(app.entrance.volume_menus[app.Preferences.EFFECTS], 1):
		quit(1)
		return
	if not await _choose_option(app.entrance.actions.camera, 1):
		quit(1)
		return
	for english in [true, false]:
		if not app.language_button.is_visible_in_tree():
			_tap_control(app.entrance.actions.options)
		await process_frame
		_tap_control(app.language_button)
		await scene_changed
		await process_frame
		app = current_scene
		_check(app.Lang.english == english and app.preferences.volume(app.Preferences.MUSIC) == 0
			and app.preferences.volume(app.Preferences.EFFECTS) == 75 and app.preferences.reduced_motion(), "Touch language switch retains sound and camera")
	_tap_control(app.entrance.actions.watch)
	await process_frame
	await process_frame
	_tap_control(app.watch_panel.modes[2])
	await process_frame
	_check(app.watch_panel.visible and app.watch_panel.mode == "endless" and app.watch_panel.start.disabled, "Watch touch preview")
	var previous: Dictionary = app._profile.codex.ranks.duplicate()
	for key in previous:
		app._profile.codex.ranks[key] = 3
	_tap_control(app.watch_panel.hero_button)
	await process_frame
	_tap_control(app.watch_panel.start)
	await process_frame
	var watch_run := app.active_run as Run
	_check(watch_run._player.hero_id == Run.Heroes.NIGHTWATCH, "Touch changes watch hero")
	watch_run.set_physics_process(false)
	for wave in [3, 6]:
		watch_run.watch.wave = wave
		watch_run.watch.pending.clear()
		watch_run.watch.after_combat(watch_run)
		await process_frame
		await process_frame
		_check(paused and app.watch_panel.visible, "Camp holds combat")
		var exit_point: Vector2 = app.watch_panel.cancel.get_global_rect().get_center()
		_touch(2, exit_point, true)
		app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		app.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		_touch(2, exit_point, false)
		if not _check(paused and app.watch_panel.visible and watch_run.outcome == Run.Outcome.ACTIVE,
				"Returning to the camp does not extract on an old release"):
			quit(1)
			return
		if wave == 3:
			_tap_control(app.watch_panel.start)
			_check(not paused and watch_run.watch.wave == 4, "Continue at wave four")
		else:
			_tap_control(app.watch_panel.cancel)
			_check(watch_run.outcome == Run.Outcome.WON and app._profile.watch.extracted == 6, "Tap to extract")
		await process_frame
	_tap_control(app.overlay_return)
	await process_frame
	app._profile.codex.ranks = previous
	app.select_difficulty(BattleConfig.HARD)
	await process_frame
	_tap_control(app.entrance.actions.wasteland)
	await process_frame
	var event_run := app.active_run as Run
	event_run._shake()
	_check(event_run.arrival == null and event_run._shake_left == 0.0, "Steady camera skips both pan and shake")
	event_run.elapsed_ticks = 1799
	var held: Vector2 = app.touch_controls._move_center() + Vector2.RIGHT * 57.0
	_touch(0, held, true)
	await _wait_ticks(4)
	await process_frame
	_check(app.event_button.visible, "Touch event invitation")
	_tap_control(app.event_button)
	await process_frame
	_check(paused and app.event_panel.visible and app.event_panel.accept.disabled, "No default acceptance")
	_tap_control(app.event_panel.options[0])
	await process_frame
	_check(paused and event_run.events.contracts.is_empty(), "Tap only previews")
	var accept: Vector2 = app.event_panel.accept.get_global_rect().get_center()
	_touch(2, accept, true)
	_tap_control(app.event_panel.options[1])
	_touch(2, accept, false)
	_check(paused and event_run.events.contracts.is_empty(), "A new preview needs a fresh confirmation")
	_tap_control(app.event_panel.options[0])
	_tap_control(app.event_panel.accept)
	await _wait_ticks(3)
	_check(not paused and event_run.events.contracts.size() == 1 and event_run.touch_movement.x > 0.7, "Pact resumes held stick")
	_touch(0, held, false)
	_tap_control(app.return_button)
	await process_frame
	if not await _choose_option(app.difficulty_menu, 0):
		quit(1)
		return
	_tap_control(app.entrance.actions.codex)
	await process_frame
	await process_frame
	_tap_control(app.codex_panel.tabs[1])
	_check(app.codex_panel.visible and app.codex_panel.page == 1 and app.codex_panel.confirm.disabled, "Touch opens codex feats")
	_tap_control(app.codex_panel.cancel)
	await process_frame
	_tap_control(app.entrance.actions.journey)
	await process_frame
	await process_frame
	_tap_control(app.chapters.cards.city)
	_check(app.chapters.start.disabled, "Locked chapter can preview its reward")
	_tap_control(app.chapters.cards.wasteland)
	_tap_control(app.chapters.start)
	await process_frame
	_check(app.active_run != null and not app.active_run.simple_mode, "Touch starts a Normal chapter")
	_tap_control(app.return_button)
	await process_frame
	_tap_control(app.entrance.actions.main)
	await process_frame
	await process_frame
	var easy := app.active_run as Run
	_check(easy.setup.difficulty_id == BattleConfig.EASY and app.touch_controls.visible
		and easy.progression.equipped_spells() == [BattleConfig.FIRE] and app.ability_hint.text.contains("摇杆"),
		"The difficulty dropdown and beginner trial both work with touch")
	var stick: Vector2 = app.touch_controls._move_center()
	_touch(0, stick + Vector2.RIGHT * 57.0, true)
	await _wait_ticks(38)
	_check(app.ability_hint.text.contains("绕圈") and not app.objective_hint.visible, "Touch shows just the circling goal")
	easy.progression.grant_experience(3)
	await _wait_ticks(3)
	_check(paused and app.upgrade_title.text.contains("选一张") and not app.ability_hint.visible,
		"Only the card picker prompts during a draft")
	_choose_card_with_touch(app)
	await _wait_ticks(5)
	_check(easy.touch_movement.x > 0.7 and app.guide_arrow.visible and app.ability_hint.text.contains("灯台"),
		"The held stick resumes and the goal changes to the lamp")
	_touch(0, stick, false)
	easy._player.position = easy.objective.station.position
	await _wait_ticks(3)
	_check(app.ability_hint.text.contains("点按「放灯」"), "Touch explains placing at the station")
	var button: Vector2 = app.touch_controls._lamp_center()
	_touch(1, button, true)
	_touch(1, button, false)
	await _wait_ticks(3)
	_check(easy.objective.charging and app.ability_hint.text.contains("绕行充能")
		and not app.ability_hint.text.contains("空格"), "Touch switches straight to charging guidance")
	_tap_control(app.return_button)
	await process_frame
	if not await _choose_option(app.difficulty_menu, 1):
		quit(1)
		return
	_tap_control(app.get_node(FULL_BUTTON) as Button)
	await process_frame
	var run := app.active_run as Run
	var controls: Control = app.touch_controls
	var center: Vector2 = controls._move_center()

	_touch(0, center, true)
	_drag(0, center + Vector2.RIGHT * 7.0)
	_check(run.touch_movement.is_zero_approx(), "Small touches stay inside the dead zone")
	_drag(0, center + Vector2.RIGHT * 26.0)
	_check(run.touch_movement.x > 0.4 and run.touch_movement.x < 0.6, "Partial tilt retains fine control")
	for heading in [Vector2.RIGHT, Vector2(1, -1).normalized(), Vector2.LEFT]:
		for distance in [48.0, 57.0, 81.0]:
			_drag(0, center + heading * distance)
			await _wait_ticks(2)
			_check(run.touch_movement.is_equal_approx(heading)
				and is_equal_approx(run._player.velocity.length(), run._player.move_speed),
				"Joystick reaches full actual speed at %.0f px in direction %s" % [distance, heading])

	run.progression.grant_experience(8)
	await _wait_ticks(3)
	var stopped := run._player.position
	_check(paused and not controls.visible and run.touch_movement.is_zero_approx(), "Upgrade holds movement and hides the joystick")
	_choose_card_with_touch(app)
	await process_frame
	_check(paused and run.progression.level == 2, "Second finger chooses while the movement finger stays held")
	_drag(0, center + Vector2.DOWN * 57.0)
	_choose_card_with_touch(app)
	await _wait_ticks(6)
	_check(not paused and run.progression.level == 3, "Overflow offers resume after the final card")
	_check(run.touch_movement.is_equal_approx(Vector2.DOWN) and run._player.position.z > stopped.z, "Held joystick resumes in its updated direction")

	run.progression.grant_experience(7)
	await _wait_ticks(3)
	_touch(0, center + Vector2.DOWN * 57.0, false)
	_choose_card_with_touch(app)
	await _wait_ticks(6)
	_check(not paused and run.touch_movement.is_zero_approx(), "A finger lifted during a card stays released")

	_touch(0, center + Vector2.RIGHT * 57.0, true)
	await _wait_ticks(3)
	var lamp: Vector2 = controls._lamp_center()
	_touch(1, lamp, true)
	_touch(1, lamp, false)
	await _wait_ticks(3)
	_check(not run.objective.carrying and run.touch_movement.x > 0.7, "Second finger can still drop the lamp while moving")
	app._set_view(app.View.PAUSED)
	app._resume()
	_check(run.touch_movement.is_zero_approx(), "Manual pause clears the touch")

	_click_button(app.return_button)
	await process_frame
	_check(root.get_visible_rect().encloses(app.entrance.actions.ferry.get_global_rect()), "Ferry selection fits the touch viewport")
	if not await _choose_option(app.menu_loadout.hero_menu, 1):
		quit(1)
		return
	_tap_control(app.entrance.actions.ferry)
	await process_frame
	run = app.active_run
	_check(run.ferry != null and controls.visible and run.progression.spell_level(BattleConfig.ICE) == 1,
		"Touch selects Nightwatch and loads Ferry with touch controls")
	run._player.position = run.objective.stations[0].position
	await _wait_ticks(2)
	_touch(0, controls._lamp_center(), true)
	_touch(0, controls._lamp_center(), false)
	await _wait_ticks(3)
	_check(run.objective.charging and app.objective_hint.text.contains("桥头灯")
		and app.objective_hint.text.contains("点按「收灯」") and not app.objective_hint.text.contains("空格"),
		"Touch begins charging the branch and the HUD names the actual recall button")
	_touch(0, controls._lamp_center(), true)
	_touch(0, controls._lamp_center(), false)
	await _wait_ticks(3)
	_check(run.objective.carrying and not run.objective.charging, "Touch recalls the placed branch lamp")
	var seed_value := run.run_seed
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_tap_control(app.retry_button)
	await process_frame
	_check(app.retry_loadout.visible and root.get_visible_rect().encloses(app.confirm_retry_button.get_global_rect()),
		"The retry equipment screen opens within the touch viewport")
	var picker = app.retry_loadout
	if not await _choose_option(picker.hero_menu, 0) or not await _choose_option(picker.secondary_spell_menu, 0):
		quit(1)
		return
	_tap_control(app.confirm_retry_button)
	await process_frame
	var retry := app.active_run as Run
	_check(retry != run and retry.run_seed == seed_value and retry.setup.is_rechallenge
		and retry.progression.equipped_spells() == [BattleConfig.FIRE] and controls.visible,
		"Touch starts the same seed with the chosen hero and empty secondary")

	_tap_control(app.return_button)
	await process_frame
	_tap_control(app.entrance.actions.salt)
	await process_frame
	var salt_run := app.active_run as Run
	if _check(salt_run != null and salt_run.salt != null, "Touch opens Salt Flats"):
		salt_run._player.position = salt_run.objective.stations[0].position
		await _wait_ticks(3)
		_check(app.objective_hint.text.contains("点按") and not app.objective_hint.text.contains("空格"),
			"Salt Flats uses the touch action label")
		_touch(0, controls._lamp_center(), true)
		_touch(0, controls._lamp_center(), false)
		await _wait_ticks(3)
		_check(salt_run.salt.demonstration and salt_run.objective.charging, "Touch starts the safe tide preview")

	_tap_control(app.return_button)
	await process_frame
	_tap_control(app.entrance.actions.city)
	await process_frame
	var city_run := app.active_run as Run
	if _check(city_run != null and city_run.city != null, "Touch opens Long Night City"):
		city_run.objective.charge_seconds = 0.25
		for district in [2, 0]:
			city_run._player.position = city_run.objective.stations[district].position
			await _wait_ticks(2)
			_touch(0, controls._lamp_center(), true)
			_touch(0, controls._lamp_center(), false)
			await _wait_ticks(3)
			if district == 0:
				_check(app.objective_hint.text.contains("射线 + 援军") and city_run.city.preview() == [1, 3],
					"Mobile previews the right pair before locking")
			else:
				await _wait_ticks(15)
				_check(app.ability_hint.text.contains("点按「收灯」"), "City uses the touch recall hint")
			_touch(0, controls._lamp_center(), true)
			_touch(0, controls._lamp_center(), false)
			await _wait_ticks(3)
		_check(city_run.city.preview().is_empty() and city_run.objective.lit_count == 1, "Touch can change the second pick")

	_tap_control(app.return_button)
	await process_frame
	await _touch_charms(app)
	if not await _choose_option(app.echo_button, 2):
		quit(1)
		return
	await process_frame
	var echo_run := app.active_run as Run
	if not _check(echo_run != null and echo_run.setup.echo_trial and echo_run.mine != null,
			"Touch starts the echo trial in the mine"):
		quit(1)
		return
	_tap_control(app.return_button)
	await process_frame
	_tap_control(app.entrance.actions.tide)
	await process_frame
	_check(app.active_run != null and app.active_run.tide_trial and app.active_run.combat.elemental.wake != null, "Touch starts the Salt trial")
	_tap_control(app.return_button)
	await process_frame
	_tap_control(app.entrance.actions.stamps)
	await process_frame
	_check(app.book.visible, "Touch opens map stamps")
	_tap_control(app.book.cards[5])
	_tap_control(app.book.start)
	await process_frame
	_check(app.challenge_picker.visible, "Touch opens the Lone Lamp contract from stamps")
	_tap_control(app.challenge_picker.cancel)
	await process_frame
	_check(app.book.visible and app.book.selected == 5, "Cancel returns to the selected stamp")
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(app.entrance.page == "trials" and app.entrance.actions.trip.is_visible_in_tree(),
		"Android Back closes stamps and restores trial actions")
	await _touch_expedition(app)
	await _touch_lone_lamp(app)
	print("Android touch smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _touch_expedition(app: Node) -> void:
	app._profile.unlock_expedition()
	_tap_control(app.entrance.actions.trip)
	await process_frame
	var panel = app.itinerary
	if not await _choose_option(panel.hero, 1):
		return
	_tap_control(panel.cards[1])
	_tap_control(panel.confirm)
	await _wait_ticks(3)
	var run := app.active_run as Run
	_check(run.setup.journey and run.ferry != null and run._player.hero_id == &"nightwatch", "Touch starts Ferry expedition")
	run._finish(Run.Outcome.WON)
	await process_frame
	_tap_control(panel.cards[1])
	_tap_control(panel.confirm)
	await process_frame
	_tap_control(panel.cancel)
	await process_frame
	_tap_control(app.entrance.actions.trip)
	await process_frame
	_check(panel.mode == "ready" and root.get_visible_rect().encloses(panel.confirm.get_global_rect()), "Touch reopens claimed camp")
	_tap_control(panel.confirm)
	await _wait_ticks(3)
	run = app.active_run
	_check(run.salt != null and run.combat.elemental.frost_branch == &"hail" and run.health.charm.id == &"copper",
		"Touch restores Hail and Copper before entering Salt")
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_tap_control(app.overlay_return)
	await process_frame


func _touch_charms(app: Node) -> void:
	app.select_difficulty(BattleConfig.NORMAL)
	await process_frame
	if not await _choose_option(app.charm_menu, 1):
		return
	_tap_control(app.entrance.actions.wasteland)
	await _wait_ticks(3)
	var run := app.active_run as Run
	_check(run.health.charm.id == &"copper" and app.station_report.text.contains("铜漏"),
		"Touch starts Wasteland with Copper")
	var original := run.run_seed
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_tap_control(app.retry_button)
	await process_frame
	_check(root.get_visible_rect().encloses(app.confirm_retry_button.get_global_rect()), "Charm retry fits on screen")
	if not await _choose_option(app.retry_charm, 2):
		return
	_tap_control(app.confirm_retry_button)
	await _wait_ticks(3)
	run = app.active_run
	_check(run.run_seed == original and run.health.charm.id == &"return_knot", "Touch changes charm on the same seed")
	_tap_control(app.return_button)
	await process_frame


func _touch_lone_lamp(app: Node) -> void:
	_tap_control(app.entrance.actions.lone)
	await process_frame
	var picker = app.challenge_picker
	_tap_control(picker.cards[2])
	_tap_control(picker.confirm)
	await _wait_ticks(4)
	var run := app.active_run as Run
	if not _check(run != null and run.setup.frost_branch == &"hail" and app.spells_label.text.contains("霰雨"),
			"Touch starts Hail without editing a normal loadout"):
		return
	var seed_value := run.run_seed
	var stick: Vector2 = app.touch_controls._move_center()
	_touch(0, stick + Vector2.RIGHT * 57.0, true)
	run.progression.grant_experience(run.progression.experience_needed())
	await _wait_ticks(3)
	_choose_card_with_touch(app)
	await _wait_ticks(4)
	_check(run.touch_movement.x > 0.7 and run.setup.frost_branch == &"hail"
		and run.progression.level == 2, "Hail and held joystick survive upgrade")
	_touch(0, stick, false)
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_tap_control(app.retry_button)
	await process_frame
	_tap_control(picker.cards[1])
	_tap_control(picker.confirm)
	await process_frame
	var retry := app.active_run as Run
	_check(retry.run_seed == seed_value and retry.setup.frost_branch == &"ice_shuttle"
		and retry.progression.level == 1 and retry.touch_movement.is_zero_approx(), "Touch changes to Ice Shuttle on the same seed")


func _choose_card_with_touch(app: Node) -> void:
	var position: Vector2 = app.upgrade_cards[0].get_global_rect().get_center()
	_touch(1, position, true)
	_touch(1, position, false)


func _tap_control(control: Control) -> void:
	_navigate_to(control, _tap_control)
	var point := control.get_global_rect().get_center()
	_touch(1, point, true)
	_touch(1, point, false)


func _choose_option(button: BaseButton, index: int) -> bool:
	_navigate_to(button, _tap_control)
	await process_frame
	await process_frame
	_tap_control(button)
	await process_frame
	var popup: PopupMenu = button.get_popup()
	if not _check(popup.visible, "Touch opens the %s dropdown" % button.name):
		return false
	var row_height := float(popup.size.y) / popup.item_count
	var local_point := Vector2(popup.position) + Vector2(popup.size.x * 0.5, row_height * (index + 0.5))
	var point := root.get_final_transform() * local_point
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
	if button is MenuButton:
		return _check(not popup.visible, "Touch launches an echo pairing")
	return _check(button.selected == index and not popup.visible,
		"Touch selects %s row %d (selected %d)" % [button.name, index + 1, button.selected + 1])


func _touch(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	root.push_input(event, true)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	root.push_input(event, true)
