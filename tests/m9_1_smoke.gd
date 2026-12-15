extends "res://tests/m6_3_smoke.gd"
## One volley per fixture. Count distinct victims, including any reached by both stock needles.

const Branch = preload("res://game/content/frost_branch.gd")
const Mine = preload("res://game/world/mine_arena.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var base := Config.spell(Config.ICE).duplicate(true)
	var picker = app.challenge_picker
	app.select_difficulty(Config.EASY)
	_click_button(app.entrance.actions.lone)
	await process_frame
	_check(picker.visible and app.active_run == null and paused, "A separate confirmation explains Normal challenge rules")
	_click_button(picker.cancel)
	await process_frame
	_check(app.main_menu.visible and not paused and app.selected_difficulty() == Config.EASY, "Cancel preserves Easy")
	_click_button(app.entrance.actions.lone)
	await process_frame
	var seed_value := -1
	for i in Branch.IDS.size():
		var branch: StringName = Branch.IDS[i]
		_check(root.get_visible_rect().encloses(picker.cards[i].get_global_rect())
			and root.get_visible_rect().encloses(picker.confirm.get_global_rect()), "Branch controls fit")
		_click_button(picker.cards[i])
		_click_button(picker.confirm)
		await process_frame
		var run := app.active_run as Run
		if not _check(run != null and run.setup.frost_branch == branch and run.mine != null and not run.simple_mode
			and run._player.hero_id == Heroes.NIGHTWATCH and run.progression.equipped_spells() == [Config.ICE],
			"Locked loadout for %s" % branch):
			quit(1)
			return
		if i == 0:
			seed_value = run.run_seed
		_check(run.run_seed == seed_value and run.setup.is_rechallenge == (i > 0)
			and run.progression.upgrade_stacks.is_empty() and run.objective.carrying and run.stats.refractions == 0,
			"Fresh run on the same seed")
		var rule := run.combat.elemental.frost_rule
		_check(rule.projectileCount == [2, 1, 3][i] and is_equal_approx(rule.baseDamage, [16.0, 28.8, 12.0][i])
			and rule.pierce == [2, 5, 1][i], "Base branch count, damage and pierce")
		run.combat.auto_cast = false
		run._director.enabled = false
		run.objective.guards_requested.disconnect(run._director.add_station_guards)
		await _clear(run)
		var gallery := await _fixture(run, false)
		await _clear(run)
		var fan := await _fixture(run, true)
		print("LONE %s gallery=%d fan=%d" % [branch, gallery, fan])
		_check(gallery == [3, 5, 2][i] and fan == [1, 1, 3][i], "Single-cast coverage without refraction")
		await _clear(run)
		await _verify_lamp(run)
		_check(Config.spell(Config.ICE) == base, "Global frost config is unchanged")
		run._finish(Run.Outcome.DEFEATED)
		await process_frame
		_check(app.overlay_summary.text.contains(Branch.NAMES[branch]) and app.retry_button.visible,
			"Results identify the branch")
		_click_button(app.retry_button)
		await process_frame
		_check(picker.visible and picker.cards[i].button_pressed, "Retry preselects last branch")
		if i == 2:
			_click_button(picker.cancel)
			await process_frame
			_click_button(app.restart_button)
			await process_frame
			var fresh := app.active_run as Run
			_check(fresh.setup.frost_branch == branch and not fresh.setup.is_rechallenge
				and fresh.run_seed != seed_value and fresh.progression.modifiers.is_empty(), "New seed keeps only the chosen branch")
			app._return_to_menu()
			await process_frame
	_click_button(app.entrance.actions.main)
	await process_frame
	_check(app.active_run.simple_mode and app.active_run.time_limit_seconds == 180
		and app.active_run.progression.equipped_spells() == [Config.FIRE], "Easy fireball trial still starts")
	app._return_to_menu()
	await process_frame
	app.select_difficulty(Config.NORMAL)
	app.menu_loadout.show_choices(app._profile, Heroes.NIGHTWATCH, &"")
	_click_button(app.entrance.actions.mine)
	await process_frame
	_check(not app.active_run.setup.lone_lamp and app.active_run.combat.elemental.frost_rule.is_empty()
		and Config.spell(Config.ICE) == base, "Ordinary mine remains independent")
	for level in [RunSetup.TRIAL, RunSetup.PRACTICE, RunSetup.CITY]:
		_check(not RunSetup.new(level, 5, {}, Config.NORMAL, Branch.HAIL).lone_lamp, "Ignore branch in %s" % level)
	_check(not RunSetup.new(RunSetup.MINE, 5, {}, Config.EASY, Branch.HAIL).lone_lamp,
		"Easy cannot inherit a challenge branch")
	print("M9.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _clear(run: Run) -> void:
	for node in run.combat.bolts.get_children() + run._director.get_children():
		node.queue_free()
	await _wait_ticks(2)


func _dummy(run: Run, point: Vector3) -> Node3D:
	var enemy := run._director.add_chaser(point)
	enemy.move_speed = 0.0
	return enemy


func _fixture(run: Run, fan: bool) -> int:
	var start := Vector3(0, 0, 1.2) if fan else Vector3(-9.2, 0, 0)
	run._player.position = start
	var targets := []
	if fan:
		targets.append(_dummy(run, start + Vector3.FORWARD * 2.3))
		for sign_angle in [-18.0, 18.0]:
			targets.append(_dummy(run, start + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(sign_angle)) * 2.4))
	else:
		for i in 5:
			targets.append(_dummy(run, start + Vector3.RIGHT * (0.8 + i * 0.8)))
	await _wait_ticks(3)
	var combat := run.combat.elemental
	_check(combat.cast(Config.spell(Config.ICE)), "Auto-aim has a target")
	var bolts := run.combat.bolts.get_children()
	_check(bolts.size() == combat.frost_rule.projectileCount, "One volley, correct projectile count")
	if combat.frost_branch == Branch.HAIL:
		var center: Vector3 = bolts[1]._direction
		for i in 3:
			_check(is_equal_approx(rad_to_deg(center.signed_angle_to(bolts[i]._direction, Vector3.UP)),
				18.0 * (i - 1)), "Hail angle %d" % i)
	await _wait_ticks(20)
	return targets.filter(func(enemy): return enemy.health < enemy.max_health).size()


func _verify_lamp(run: Run) -> void:
	var app := current_scene
	var combat := run.combat.elemental
	var rule := combat.frost_rule
	var obj := run.objective
	var progress := run.progression
	run._player.position = Vector3.ZERO
	run.request_lamp_toggle()
	await _wait_ticks(3)
	run._player.position = Vector3.LEFT * 3.6
	_dummy(run, Vector3.RIGHT * 0.9)
	progress.grant_upgrade(Mine.REFRACTION)
	progress.grant_upgrade(&"upg_multicast")
	progress.grant_upgrade(&"upg_split")
	await _wait_ticks(3)
	combat.cast(Config.spell(Config.ICE))
	var count := int(rule.projectileCount) + 1
	var bolts := run.combat.bolts.get_children()
	var damage := float(rule.baseDamage) * 0.9
	_check(bolts.size() == count and bolts.all(func(b): return is_equal_approx(b.hit_damage, damage))
		and bolts.any(func(b): return b._direction.is_equal_approx(Vector3.RIGHT)), "Multicast follows branch and keeps center shot")
	var frozen := run.elapsed_ticks
	var pos: Vector3 = bolts[0].position
	app._set_view(app.View.PAUSED)
	await _wait_ticks(30)
	if OS.get_environment("ROUGUE_PAUSE_PROBE") == "1" and run.setup.frost_branch == Branch.HAIL:
		var start_ms := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start_ms < 5100:
			await physics_frame
	_check(paused and run.elapsed_ticks == frozen and bolts[0].position == pos and run.stats.refractions == 0, "Pause holds projectiles")
	app._resume()
	await _wait_ticks(11)
	var live := run.combat.bolts.get_children().filter(func(b): return not b.is_queued_for_deletion())
	var children := live.filter(func(b): return not b.may_refract)
	_check(run.stats.junction_refractions == 1 and live.size() == count - 1 + 4 and children.size() == 4,
		"Only the eligible mother is replaced by four rays")
	_check(children.all(func(b): return (b.empowered and not b.may_split and is_equal_approx(b.hit_damage, damage * 0.75)
		and b._pierce_left == int(rule.pierce) + 2)), "Fragments inherit damage and lamp pierce once, without recursive splitting")
	await _wait_ticks(24)
	_check(run.stats.refractions == 1, "No recursive refraction")
	# A second needle crossing the core on the same tick must keep flying.
	await _clear(run)
	var aim := Vector3.RIGHT
	var start := Vector3.LEFT * 0.4 + Vector3.UP * 0.21
	for i in 2:
		combat.spawn_bolt(rule, progress.modifiers, damage, start, aim, true)
	await _wait_ticks(2)
	var survivors := run.combat.bolts.get_children().filter(func(b): return b.may_refract and not b.is_queued_for_deletion())
	_check(run.stats.refractions == 2 and survivors.size() == 1 and survivors[0].position.x > 0.0,
		"Cooldown lets the second matching needle pass through intact")
	await _clear(run)
	run.request_lamp_toggle()
	await _wait_ticks(2)
	_dummy(run, run._player.position + Vector3.RIGHT * 1.1)
	await _wait_ticks(2)
	combat.cast(Config.spell(Config.ICE))
	await _wait_ticks(5)
	var shards := run.combat.bolts.get_children().filter(func(b): return b.hit_damage < damage * 0.6)
	_check(shards.size() >= 2 and shards.all(func(b): return (not b.may_split and not b.may_refract
		and is_equal_approx(b.hit_damage, damage * 0.5))), "Split shards inherit the modified damage only once")
