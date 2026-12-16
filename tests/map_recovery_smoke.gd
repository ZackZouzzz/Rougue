extends "res://tests/m12_1_smoke.gd"
## Count profile commits, intercept writes, and compare each retry with a clean run.

class TestProfile extends Profile:
	var blocked := false
	var writes := 0

	func _save() -> bool:
		writes += 1
		return not blocked and super._save()


var app: Node


func _press(button: Button, down: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.position = button.get_global_rect().get_center()
	event.index = finger
	event.pressed = down
	root.push_input(event, true)


func _tap(button: Button) -> void:
	await process_frame
	await process_frame
	_check(button.is_visible_in_tree() and not button.disabled, "Available " + button.text)
	_press(button, true, 1)
	_press(button, false, 1)
	await process_frame
	await process_frame


func _case(tag: String, setup: Setup, outcome: Run.Outcome, lit: int, blocked: bool) -> Dictionary:
	var key := path.get_basename() + "-" + tag + ("-blocked" if blocked else "-ok") + ".json"
	var p := TestProfile.new(key)
	app._profile = p
	app.profile_path = key
	app.select_difficulty(setup.difficulty_id)
	_check(p._save(), "Create isolated fixture")
	app._start_run(setup)
	var run := app.active_run as Run
	run.set_physics_process(false)
	run.elapsed_ticks = 5400
	run.objective.lit_count = lit
	if run.progression.trees_enabled:
		run.progression.grant_upgrade(&"fire_ignite")
		run.events.materials = 2
		run.combat.elemental.skills.ignited = 105
	var before := p._data().duplicate(true)
	var hash_before := FileAccess.get_sha256(key)
	p.writes = 0
	p.blocked = blocked
	run._finish(outcome)
	var save := app.watch_save as Button
	print("MAP ", tag, " blocked=", blocked, " commits=", p.writes, " retry=", save.visible)
	_check(p.writes == 1, "One profile commit " + tag)
	if blocked:
		_check(before == p._data() and hash_before == FileAccess.get_sha256(key), "Atomic rollback " + tag)
		_check(app.overlay_summary.text.contains(Lang.t("成绩未保存，重开或离开将丢失本次成绩"))
			and not app.overlay_summary.text.contains(Lang.t("已解锁英雄 · 引雷师")), "No success receipt on failure")
		_check(save.visible and save.has_focus() and not app.chapter_return.visible
			and not app.contract_return.visible, "Retry instead of premature unlock " + tag)
		if not save.visible:
			app._return_to_menu()
			await process_frame
			return {}
		await _screen(app.overlay, tag + "-failed")
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await process_frame
		_check(app.active_run == run and paused and save.has_focus(), "Back protects unsaved result")
		await _tap(app.retry_button)
		if setup.lone_lamp:
			app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
			await process_frame
		else:
			await _tap(app.cancel_retry_button)
		_check(save.visible and save.has_focus(), "Cancel preserves retry")
		await _tap(save)
		_check(p.writes == 2 and before == p._data() and save.visible and hash_before == FileAccess.get_sha256(key),
			"Second failure keeps old data")
		p.blocked = false
		_press(app.restart_button, true, 2)
		await _tap(save)
		_press(app.restart_button, false, 2)
		save.pressed.emit()
		_check(p.writes == 3 and app.active_run == run and paused and run.elapsed_ticks == 5400,
			"Retry without new run or duplicate commit")
		await _screen(app.overlay, tag + "-saved")
	var expected := p._data().duplicate(true)
	_check(not save.visible and Profile.new(key)._data() == expected
		and FileAccess.get_sha256(key) == FileAccess.get_sha256(key + ".bak"), "Reload and backup " + tag)
	var line: String = app.overlay_summary.text
	if tag.ends_with("first"):
		_check(p.expedition_unlocked and p.frost_unlocked and Profile.Heroes.THUNDERCALLER in p.unlocked_heroes
			and p.stamps.get("wasteland") == 90000 and p.codex.wallets.wasteland == 5 and p.codex.fire_charm
			and p.codex.records.ignite == 105 and app.chapter_return.visible and app.contract_return.visible,
			"All first clear rewards together")
	elif tag.ends_with("trial"):
		_check(p.frost_unlocked and not p.expedition_unlocked and p.stamps.is_empty()
			and run.progression.equipped_spells() == [Config.FIRE] and run.time_limit_seconds == 180, "Easy trial")
	elif tag.ends_with("easy"):
		_check(not p.expedition_unlocked and p.stamps.is_empty() and p.frost_unlocked
			and Profile.Heroes.THUNDERCALLER in p.unlocked_heroes, "Easy boss rewards")
	elif tag.ends_with("loss"):
		_check(not p.expedition_unlocked and p.stamps.is_empty() and p.frost_unlocked
			and p.codex.wallets.mine == 3, "Defeat materials and first lamp")
	elif tag.ends_with("lone"):
		_check(p.stamps.keys() == ["lone_lamp"] and p.codex.wallets.mine == 0, "Lone lamp stamp")
	elif tag.ends_with("contract"):
		_check(p.stamps.keys() == [Setup.BANKS] and not p.expedition_unlocked
			and not p.frost_unlocked and p.codex.wallets.ferry == 0, "Contract stamp only")
	app._return_to_menu()
	await process_frame
	return {"data": expected, "summary": line}


func _verify() -> void:
	var isolated := TestProfile.new(path.get_basename() + "-expedition.json")
	isolated.blocked = true
	isolated.unlock_expedition()
	_check(not isolated.expedition_unlocked, "No in-memory expedition unlock on failed save")
	for language in ["zh", "en"]:
		if language == "en":
			path = path.get_basename() + "-en.json"
			_check(Lang.switch_language(path) == OK, "English fixture")
		change_scene_to_file("res://game/app/app.tscn")
		await scene_changed
		app = current_scene
		for row in [
			["first", Setup.new(Setup.WASTELAND, 3202), Run.Outcome.WON, 3],
			["trial", Setup.new(Setup.TRIAL, 3202, {}, Config.EASY), Run.Outcome.WON, 1],
			["easy", Setup.new(Setup.FERRY, 3202, {}, Config.EASY), Run.Outcome.WON, 3],
			["loss", Setup.new(Setup.MINE, 3202, {}, Config.HARD), Run.Outcome.DEFEATED, 1],
			["lone", Setup.new(Setup.MINE, 3202, {}, Config.NORMAL, Setup.FrostBranch.IDS[0]), Run.Outcome.WON, 3],
			["contract", Setup.new(Setup.FERRY, 3202, {}, Config.NORMAL, &"", Setup.BANKS), Run.Outcome.WON, 3]
		]:
			var tag: String = language + "-" + String(row[0])
			var clean := await _case(tag, row[1], row[2], row[3], false)
			var recovered := await _case(tag, row[1], row[2], row[3], true)
			_check(clean == recovered, "Identical profile and receipt " + tag)
	OS.delay_msec(150)
	print("Map recovery finished with %d failure(s)." % failures)
	quit(int(failures > 0))
