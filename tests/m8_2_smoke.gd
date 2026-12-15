extends "res://tests/m4_1_smoke.gd"
## Use the review seeds, real movement, drops and cards. No combat or clock overrides.

const SEEDS := [96127, 3202, 713, 8042, 142]
var _seed_value: int


func _use_normal_difficulty(_app: Node) -> void:
	pass


func _verify() -> void:
	node_added.connect(func(node: Node) -> void:
		if node is Run:
			node.run_seed = _seed_value)
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	for direct in [false, true]:
		for value in SEEDS:
			_seed_value = value
			await _play(app, direct)
			if _failures > 0:
				quit(1)
				return
	app.select_difficulty(BattleConfig.NORMAL)
	_check(app.menu_loadout.visible and BattleConfig.ICE in app.menu_loadout.secondary_ids,
		"Returning to Normal offers Frost Needle to the starting hero")
	_click_button(app.entrance.main)
	await _wait_ticks(3)
	_check(app.objective_hint.visible and app.objective_bar.visible and not app.guide_arrow.visible,
		"Normal trial restores the regular objectives")
	print("M8.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _play(app: Node, direct: bool) -> void:
	_click_button(app.entrance.main)
	await _wait_ticks(3)
	var run := app.active_run as Run
	var objective := run.objective
	var progress := run.progression
	var first_card := -1
	var placed := -1
	var circled := false
	var pickup := false
	var guided := false
	_check(run.run_seed == _seed_value and run.simple_mode and run.time_limit_seconds == 180
		and app.ability_hint.text.contains("WASD") and not app.objective_hint.visible
		and not app.objective_bar.visible and not app.guide_arrow.visible,
		"Fresh trial shows only movement and automatic fire")
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 60 * 60:
		if paused:
			await process_frame
			if not _check(progress.offer_id != 0 and app.upgrade_title.text.contains("选一张")
					and not app.guide_arrow.visible and not app.ability_hint.visible, "Card prompt replaces the field guide"):
				return
			if first_card < 0:
				first_card = run.elapsed_ticks
			_click_button(app.upgrade_cards[0])
			await process_frame
			continue
		if not objective.carrying:
			await _wait_ticks(6)
			continue
		if objective.near_station:
			if not _check(app.ability_hint.text.contains("按空格放灯"), "Placing is available on arrival"):
				return
			placed = run.elapsed_ticks
			await _hold_keys([KEY_SPACE], 1)
			continue
		var target := objective.station.position
		if not direct and progress.level == 1:
			circled = circled or app.ability_hint.text.contains("绕圈")
			pickup = pickup or app.ability_hint.text.contains("晶体")
			var angle := run.elapsed_ticks / 60.0 * 0.8
			target = Vector3(cos(angle), 0.0, sin(angle)) * 2.2
			if progress.get_child_count() > 0:
				target = progress.get_child(0).position
		elif not direct:
			guided = guided or (app.guide_arrow.visible and app.ability_hint.text.contains("灯台"))
		var delta := target - run._player.position
		var keys: Array[Key] = []
		if absf(delta.x) > 0.16:
			keys.append(KEY_D if delta.x > 0 else KEY_A)
		if absf(delta.z) > 0.16:
			keys.append(KEY_S if delta.z > 0 else KEY_W)
		await _hold_keys(keys, 6)
	await process_frame
	await process_frame
	print("ROUTE %s seed=%d card=%d place=%d win=%d" % [
		"direct" if direct else "guide", run.run_seed, first_card, placed, run.elapsed_ticks])
	_check(run.outcome == Run.Outcome.WON and placed > 0 and progress.equipped_spells() == [BattleConfig.FIRE]
		and app.gear_return.visible and app.overlay_summary.text.contains("出战配置") and app.overlay_summary.text.contains("普通难度可装备霜针")
		and root.get_visible_rect().encloses(app.overlay_return.get_global_rect()),
		"Victory explains Frost Needle, including on repeat clears")
	if direct:
		_check(placed < 3 * 60 and (first_card < 0 or first_card > placed), "No upgrade gate on the direct route")
	else:
		_check(circled and pickup and guided and first_card > 0 and first_card < placed,
			"Circling, pickup and first upgrade precede the lamp")
	if direct:
		_click_button(app.overlay_return)
	else:
		_click_button(app.gear_return)
		await process_frame
		_check(app.entrance.page == "gear" and app.entrance.easy_note.text.contains("霜针")
			and app.selected_difficulty() == BattleConfig.EASY, "Victory shortcut does not change difficulty")
		_click_button(app.entrance.actions.back_gear)
	await process_frame
	await process_frame
