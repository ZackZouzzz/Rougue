extends "res://tests/m4_1_smoke.gd"

const Mine = preload("res://game/world/mine_arena.gd")
const Heroes = preload("res://game/content/hero_catalog.gd")
const REACTIONS := [&"upg_chain_react", &"upg_resonance"]
const PROJECTILES := [&"upg_split", &"upg_boomerang", &"upg_refract"]


func _verify() -> void:
	for spell in [BattleConfig.ICE, BattleConfig.VOLT]:
		_verify_solo(spell)
	_verify_party()
	_verify_rewards()
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	app._profile.unlock_hero(Heroes.THUNDERCALLER)
	app.menu_loadout.show_choices(app._profile, Heroes.THUNDERCALLER, &"")
	_click_button(app.entrance.actions.mine)
	await process_frame
	var run := app.active_run as Run
	run._director.enabled = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	run._player.position = run.objective.stations[Mine.GALLERY].position
	run.objective.charge_seconds = 0.1
	run.request_lamp_toggle()
	await _wait_ticks(10)
	_check(run.progression.upgrade_stacks.get(Mine.LIGHT) == 1 and run.progression.level == 1
		and not run.progression.upgrade_stacks.has(Mine.REFRACTION)
		and app.ability_hint.text.contains("中继") and not app.ability_hint.text.contains("折射"),
		"Pure lightning earns a usable lantern tier and sees relay guidance")
	run.progression.grant_experience(8)
	await _wait_ticks(3)
	var first_round := run.progression.offer_options.duplicate()
	_check(paused and first_round.size() == 3, "First draft opens with combat paused")
	for touch in [false, true]:
		app._use_touch = touch
		await _verify_layout(app, run)
	run.progression.offer_options.assign(first_round)
	app._show_upgrade()
	for index in 2:
		_click_button(app.upgrade_cards[0])
		await process_frame
		await process_frame
	_check(not paused and run.progression.level == 3 and run.progression.experience == 1,
		"Both lightning rounds resume with the gallery XP carried over")
	print("M8.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_solo(spell: StringName) -> void:
	var banned := REACTIONS.duplicate()
	if spell == BattleConfig.VOLT:
		banned.append_array(PROJECTILES)
	for value in range(1, 10001):
		var build := Progression.new()
		build.set_starting_spell(spell)
		build.set_run_seed(value)
		build.grant_experience(3)
		build.open_next_offer()
		var cards := build.offer_options
		var valid := cards.size() == 3 and _unique(cards)
		for card in cards:
			valid = valid and card not in banned and not BattleConfig.upgrade(card).is_empty()
		build.free()
		if not valid:
			_check(false, "Invalid %s seed %d: %s" % [spell, value, cards])
			return
	_check(true, "%s: 10000 first drafts contain three usable options" % spell)


func _verify_party() -> void:
	var build := Progression.new()
	build.set_starting_spell(BattleConfig.VOLT)
	build.set_run_seed(8042)
	build.grant_relics(1)
	build.open_next_offer([&"ICE"])
	var old := build.offer_id
	var former := build.offer_options.duplicate()
	_check(former.has(&"upg_resonance") and not build.refresh_team_offer([&"ICE"]),
		"A second element enables reaction cards without rolling again")
	_check(build.refresh_team_offer([&"VOLT"]) and build.offer_id != old and build.free_offer
		and not build.accept_choice(old, former[0]) and _unique(build.offer_options),
		"Lost teammate invalidates the offer ID without spending the relic")
	for index in 3:
		var option := build.offer_options[index]
		_check(option not in PROJECTILES and option not in REACTIONS
			and (former[index] in REACTIONS or former[index] == option), "Legal slot %d preserved" % index)
	_check(build.accept_choice(build.offer_id, build.offer_options[0]) and build.free_upgrades == 0,
		"Replacement can be claimed exactly once")
	build.free()


func _verify_rewards() -> void:
	var build := Progression.new()
	build.set_starting_spell(BattleConfig.VOLT)
	for id in [Mine.LIGHT, &"upg_multicast"]:
		for i in int(BattleConfig.upgrade(id).maxStacks):
			build.grant_upgrade(id)
	Mine.reward_gallery(build)
	var radius := build.pickup_radius
	Mine.reward_gallery(build)
	build.grant_experience(3)
	build.open_next_offer()
	_check(build.upgrade_stacks[Mine.LIGHT] == 3 and build.upgrade_stacks[Mine.NOVA] == 1
		and build.pickup_radius > radius and _unique(build.offer_options)
		and build.offer_options.all(func(id): return id in Progression.GENERIC_OPTIONS),
		"Capped lightning build falls back to Nova, pickup range and three generic choices")
	build.free()


func _verify_layout(app: Node, run: Run) -> void:
	var all := BattleConfig.upgrade_ids()
	all.append_array(Progression.GENERIC_OPTIONS)
	for offset in range(0, all.size(), 3):
		for i in 3:
			run.progression.offer_options[i] = all[(offset + i) % all.size()]
		app._show_upgrade()
		await process_frame
		await process_frame
		var panel := app.get_node("UI/UpgradeOverlay/Center/Panel") as Control
		_check(root.get_visible_rect().grow(1).encloses(panel.get_global_rect()),
			"All three cards fit the viewport (touch %s, group %d)" % [app._use_touch, offset])
		for i in 3:
			var card: Button = app.upgrade_cards[i]
			var text := card.text
			var id := run.progression.offer_options[i]
			var valid := text.count("\n") <= 2 and not text.contains("{recall}")
			if id == &"upg_chain_react":
				valid = valid and text.contains("0.3 秒")
			if id == &"upg_resonance":
				valid = valid and text.contains("+15%")
			if id == Mine.NOVA:
				valid = valid and text.contains("1.5 秒") and text.contains("点按「收灯」" if app._use_touch else "按空格收灯")
			if app._use_touch:
				valid = valid and not text.contains("空格")
			_check(valid, "Readable %s description" % id)
