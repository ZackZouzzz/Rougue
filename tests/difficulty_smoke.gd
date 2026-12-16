extends "res://tests/m4_1_smoke.gd"
## Run with Godot --headless --fixed-fps 60 --script res://tests/difficulty_smoke.gd.

const APP := "res://game/app/app.tscn"
const Heroes = preload("res://game/content/hero_catalog.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const PlaytestLog = preload("res://game/run/playtest_log.gd")
const DIFFICULTIES := [BattleConfig.EASY, BattleConfig.NORMAL, BattleConfig.HARD, BattleConfig.NIGHTMARE]

var _profile_path := "user://smoke-difficulty-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _isolate_profile(node: Node) -> void:
	if node.name == &"App" and "profile_path" in node:
		node.profile_path = _profile_path


func _verify() -> void:
	change_scene_to_file(APP)
	await scene_changed
	await process_frame
	var app := current_scene
	var picker: OptionButton = app.difficulty_menu
	var menu_modes: Array[StringName] = []
	for index in picker.item_count:
		menu_modes.append(StringName(picker.get_item_metadata(index)))
	_check(menu_modes == DIFFICULTIES and app.selected_difficulty() == BattleConfig.EASY
		and picker.get_selected_metadata() == BattleConfig.EASY,
		"The menu offers all four modes and defaults a fresh profile to Easy")

	_pick_difficulty(BattleConfig.NORMAL)
	var hero_index: int = app._profile.unlocked_heroes.find(Heroes.NIGHTWATCH)
	app.menu_loadout.hero_menu.select(hero_index)
	app.menu_loadout.hero_menu.item_selected.emit(hero_index)
	_pick_difficulty(BattleConfig.EASY)
	_click_button(app.entrance.actions.main)
	var easy := app.active_run as Run
	_check(easy.setup.difficulty_id == BattleConfig.EASY and easy.time_limit_seconds == 180
		and easy._player.hero_id == Heroes.LAMPLIGHTER and easy.progression.equipped_spells() == [BattleConfig.FIRE],
		"Easy uses the three-minute trial and opens with only Fire Bolt despite the saved Nightwatch")
	await process_frame
	await process_frame
	_check(app.ability_hint.visible and app.ability_hint.text.contains("WASD")
		and app.ability_hint.text.contains("小火球"), "Easy first teaches movement and the automatic attack")
	await _verify_easy_battle(easy)
	await _verify_easy_charge(app, easy)
	await _verify_easy_replay(app, easy)

	var roster_stats: Array[Vector3] = []
	for difficulty: StringName in DIFFICULTIES.slice(1):
		_pick_difficulty(difficulty)
		_click_button(app.entrance.actions.wasteland)
		var run := app.active_run as Run
		_check(run.setup.difficulty_id == difficulty and run.time_limit_seconds == 720
			and run.objective.stations.size() == 3 and run._player.hero_id == Heroes.NIGHTWATCH
			and run.progression.equipped_spells().has(BattleConfig.ICE),
			"%s loads the full arena with the saved loadout" % difficulty)
		roster_stats.append(await _verify_roster(run))
		_click_button(app.return_button)
		await process_frame
	_check(roster_stats[0].x < roster_stats[1].x and roster_stats[1].x < roster_stats[2].x
		and roster_stats[0].y < roster_stats[1].y and roster_stats[1].y < roster_stats[2].y
		and roster_stats[0].z < roster_stats[1].z and roster_stats[1].z < roster_stats[2].z,
		"Normal, Hard and Nightmare progressively raise enemy HP, speed and density")

	change_scene_to_file(APP)
	await scene_changed
	await process_frame
	app = current_scene
	_check(app.selected_difficulty() == BattleConfig.NIGHTMARE
		and app.difficulty_menu.get_selected_metadata() == BattleConfig.NIGHTMARE,
		"A new application scene restores the last selected difficulty")
	_click_button(app.entrance.actions.practice)
	var practice := app.active_run as Run
	_check(practice.run_seed == Run.PRACTICE_SEED and practice.setup.difficulty_id == BattleConfig.NORMAL
		and practice.progression.equipped_spells() == [BattleConfig.FIRE, BattleConfig.ICE]
		and app.selected_difficulty() == BattleConfig.NIGHTMARE,
		"Practice keeps its preset seed and loadout without changing the saved difficulty")
	_clean_profile()
	print("Difficulty smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_easy_battle(run: Run) -> void:
	var director := run._director
	run.set_physics_process(false)
	director.set_run_seed(TEST_SEED)
	director.advance(2.2, run._camera, run.objective)
	_check(director.get_child_count() == 0, "Easy gives a beginner longer before the first wave")
	director.advance(1.7, run._camera, run.objective)
	_check(director.get_child_count() == 1 and director.get_child(0).config_id == BattleConfig.CHASER,
		"Easy opens with one regular chaser")
	_check(director.trial_kiting and director.get_child(0).contact_damage == 6 and
		is_equal_approx(run.progression.crystal_bonus(), 0.35), "Easy trial contact damage and first pickup")
	var initial := director._interval(0)
	var guards := director._interval(1)
	director.update_wave(20 * 60, false, false)
	_check(is_equal_approx(director._interval(0), initial * 2) and is_equal_approx(director._interval(1), guards),
		"Pairs have twice the interval without delaying guards")
	director.update_wave(120 * 60, false, false)
	_check(is_equal_approx(director.wave_rate, 0.85), "Final minute eases roaming pressure")
	for index in 35:
		director.advance(4.0, run._camera, run.objective)
	_check(director.get_child_count() <= 10 and director.get_children().all(func(enemy: Chaser) -> bool:
		return enemy.config_id == BattleConfig.CHASER and enemy.move_speed < run._player.move_speed),
		"Easy roaming caps the crowd and lets the player outrun every chaser")
	await _clear_enemies(director)

	director.enabled = false
	run.combat.auto_cast = false
	var circuit_start := Vector3(2.3, 0.0, 2.3)
	run._player.position = circuit_start
	var pursuer := director.add_chaser(Vector3.ZERO)
	run.set_physics_process(true)
	for key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		await _hold_keys([key], 138)
	_check(run._player.position.distance_to(circuit_start) < 0.15 and pursuer.position.length() > 0.4
		and run.health.current_health == run.health.max_health,
		"A four-direction loop circles the chasing enemy without taking contact damage (HP %d)" % run.health.current_health)
	_check(current_scene.ability_hint.text.contains("绕圈移动"), "After movement, Easy teaches how to keep distance")
	await _clear_enemies(director)

	run._player.position = Vector3.ZERO
	var origin := run._player.position
	var target := director.add_chaser(origin + Vector3(1.45, 0.0, 0.0))
	var neighbor := director.add_chaser(origin + Vector3(1.7, 0.0, 0.70))
	target.move_speed = 0.0
	neighbor.move_speed = 0.0
	run.request_lamp_toggle()
	run.combat.auto_cast = true
	await _wait_ticks(22)
	var damage := int(BattleConfig.spell(BattleConfig.FIRE).simpleDamage)
	_check(target.health == target.max_health - damage and target.health > 0
		and target.status.burn_ticks == 0 and neighbor.health == neighbor.max_health and not run.objective.carrying,
		"Even inside a dropped lantern, the small fireball needs repeat hits and damages only its target")
	var cooldown := float(BattleConfig.spell(BattleConfig.FIRE).cooldown)
	await _wait_ticks(ceili(2.0 * cooldown * Engine.physics_ticks_per_second))
	run.combat.auto_cast = false
	_check(not is_instance_valid(target) and run.defeated_count == 1 and run.progression.experience == 0
		and current_scene.ability_hint.text.contains("按空格收灯"), "A misplaced lamp gets a recovery prompt")
	run.request_lamp_toggle()
	await _wait_ticks(3)
	_check(current_scene.ability_hint.text.contains("经验晶体") and current_scene.guide_arrow.visible,
		"Recalling the lamp reveals the nearby crystal pickup")
	await _hold_keys([KEY_D], 34)
	_check(run.progression.experience == 2 and not current_scene.guide_arrow.visible
		and current_scene.ability_hint.text.contains("还差 1 点升级"), "First pickup shows the remaining XP")

	var waves: Array = []
	run.lantern_pulse.connect(func(event: Array) -> void: waves.append(event))
	run._on_halfway_reached(run._player.position)
	_check(waves.is_empty(), "Easy does not add the Lamplighter halfway shockwave")

	run.progression.grant_experience(9 - run.progression.experience)
	await _wait_ticks(3)
	var first_offer := run.progression.offer_id
	var tick := run.elapsed_ticks
	_check(paused and _only_stat_cards(run), "Easy's first offer has three distinct stat cards")
	_click_button(current_scene.upgrade_cards[0])
	await process_frame
	await process_frame
	_check(paused and run.elapsed_ticks == tick and run.progression.offer_id > first_offer
		and _only_stat_cards(run), "Easy shows the second overflow offer before resuming battle")
	_click_button(current_scene.upgrade_cards[0])
	await _wait_ticks(3)
	_check(not paused and run.progression.level == 3 and run.progression.experience == 1
		and run.progression.equipped_spells() == [BattleConfig.FIRE],
		"Selecting both Easy upgrades preserves one overflow XP and the fire-only loadout")


func _verify_easy_charge(app: Node, run: Run) -> void:
	await _clear_enemies(run._director)
	var station := run.objective.station
	run._player.position = station.position
	await _wait_ticks(3)
	_check(app.ability_hint.text.contains("按空格放灯") and not app.objective_hint.visible,
		"Easy explains when to place the lamp at a beacon")
	run.request_lamp_toggle()
	await _wait_ticks(8)
	var guards := run._director.get_children()
	_check(run.objective.charging and station.charged_ticks > 0 and guards.size() in [1, 2]
		and guards.all(func(enemy: Chaser) -> bool: return enemy.config_id == BattleConfig.CHASER)
		and app.ability_hint.text.contains("绕行充能"), "Easy teaches circling inside the charging field against basic guards")
	var charged := station.charged_ticks
	run._player.position = station.position + Vector3.RIGHT * 4.0
	await _wait_ticks(5)
	_check(not run.objective.charging and station.charged_ticks == charged
		and app.ability_hint.text.contains("保留充能进度"), "Leaving the field pauses the charge and explains that progress is kept")
	run._player.position = station.position
	await _wait_ticks(5)
	_check(run.objective.charging and station.charged_ticks > charged and run._director.get_children() == guards,
		"Reentering continues charging without respawning the opening guards")


func _verify_easy_replay(app: Node, run: Run) -> void:
	var seed_value := run.run_seed
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_click_button(app.retry_button)
	await process_frame
	_check(not app.retry_loadout.visible, "Easy rechallenge keeps its fixed beginner loadout")
	_click_button(app.confirm_retry_button)
	await process_frame
	var retry := app.active_run as Run
	_check(retry != run and retry.setup.is_rechallenge and retry.setup.difficulty_id == BattleConfig.EASY
		and retry.run_seed == seed_value and retry.progression.equipped_spells() == [BattleConfig.FIRE]
		and app.ability_hint.text.contains("WASD") and not app.guide_arrow.visible,
		"Easy rechallenge keeps the trial, exact seed and difficulty")
	_click_button(app.pause_button)
	await process_frame
	_click_button(app.restart_button)
	await process_frame
	var restart := app.active_run as Run
	_check(restart.setup.difficulty_id == BattleConfig.EASY and restart.run_seed != seed_value
		and restart.setup.level_id == RunSetup.TRIAL and not restart.setup.is_rechallenge
		and app.ability_hint.text.contains("WASD") and not app.objective_bar.visible,
		"Regular restart keeps the level and Easy rules with a new seed")
	_click_button(app.return_button)
	await process_frame


func _verify_roster(run: Run) -> Vector3:
	var director := run._director
	run.set_physics_process(false)
	var chaser := director.add_chaser(Vector3(8.0, 0.0, 6.0))
	var elite := director.add_enemy(BattleConfig.ELITE, Vector3(8.0, 0.0, -6.0))
	var fire_damage := int(BattleConfig.spell(BattleConfig.FIRE).baseDamage)
	run.combat._resolve_hit(chaser, fire_damage)
	_check(chaser.health > fire_damage and elite.max_health > chaser.max_health * 2,
		"A regular enemy survives multiple hits and an elite has a separate tank health pool")
	var result := Vector3(chaser.max_health, chaser.move_speed, 0.0)
	await _clear_enemies(director)
	director.set_run_seed(TEST_SEED)
	for index in 24:
		director.advance(3.0, run._camera, run.objective)
	result.z = director.get_child_count()
	return result


func _clear_enemies(director: SpawnDirector) -> void:
	for enemy in director.get_children():
		enemy.queue_free()
	await process_frame


func _only_stat_cards(run: Run) -> bool:
	var options := run.progression.offer_options
	return options.size() == 3 and Progression.GENERIC_OPTIONS.all(func(id: StringName) -> bool: return id in options)


func _pick_difficulty(id: StringName) -> void:
	var picker: OptionButton = current_scene.difficulty_menu
	for index in picker.item_count:
		if picker.get_item_metadata(index) == id:
			picker.select(index)
			picker.item_selected.emit(index)
			return


func _clean_profile() -> void:
	var directory := PlaytestLog.directory_for(_profile_path)
	for file in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	for path in [_profile_path, _profile_path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
