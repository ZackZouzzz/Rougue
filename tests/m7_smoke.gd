extends "res://tests/battle_spells_smoke.gd"

const Heroes = preload("res://game/content/hero_catalog.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const PlaytestLog = preload("res://game/run/playtest_log.gd")
const CAST_POINT := Vector3(-6.2, 0, 0)
const FIRST_ENEMY := Vector3(-3.75, 0, 0)
const FAR_ENEMY := Vector3(3.2, 0, 0)
const NEAR_SIDE := Vector3(-0.35, 0, 2.6)


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var run := await _earn_hero(app)
	if run != null:
		await _check_relay(run)
		_check_party_ownership()
		_click_button(app.return_button)
		await process_frame
	_clean_fixture(app.profile_path)
	print("M7 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _earn_hero(app: Node) -> Run:
	_check(Heroes.THUNDERCALLER not in app._profile.unlocked_heroes
		and app.menu_loadout.hero_menu.is_item_disabled(2), "Thundercaller is visible and locked on a fresh profile")
	_click_button(app.entrance.actions.main)
	await process_frame
	app.active_run._finish(Run.Outcome.WON)
	await process_frame
	_check(Heroes.THUNDERCALLER not in app._profile.unlocked_heroes, "Winning the three-minute trial doesn't award Thundercaller")
	_click_button(app.overlay_return)
	await process_frame
	_click_button(app.entrance.actions.wasteland)
	await process_frame
	var run := app.active_run as Run
	run.objective.lit_count = 1
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_check(Heroes.THUNDERCALLER not in app._profile.unlocked_heroes and app._profile.frost_unlocked,
		"Formal defeat preserves the Frost Needle reward without awarding a hero")
	_click_button(app.overlay_return)
	await process_frame

	_click_button(app.entrance.actions.wasteland)
	await process_frame
	run = app.active_run
	for station in run.objective.stations:
		station.lit = true
		station.charged_ticks = run.objective.required_ticks()
	run.objective.lit_count = run.objective.stations.size()
	await _wait_ticks(3)
	if not _check(run.boss_spawned and is_instance_valid(run.boss), "The formal level summons a boss"):
		return null
	run.combat._resolve_hit(run.boss, run.boss.health)
	await _wait_ticks(3)
	await process_frame
	var saved := Profile.new(app.profile_path)
	var hero_index: int = saved.unlocked_heroes.find(Heroes.THUNDERCALLER)
	if not _check(run.outcome == Run.Outcome.WON and hero_index >= 0 and app.overlay_summary.text.contains("引雷师")
		and not saved.unlock_hero(Heroes.THUNDERCALLER), "The first boss victory unlocks and persists Thundercaller once"):
		return null
	app._on_finished(run.outcome)
	_check(not app.overlay_summary.text.contains("已解锁英雄") and app._profile.unlocked_heroes.count(Heroes.THUNDERCALLER) == 1,
		"Repeated victory settlement doesn't duplicate the unlock or reward message")

	var seed_value := run.run_seed
	_click_button(app.retry_button)
	await process_frame
	var picker = app.retry_loadout
	picker.hero_menu.select(hero_index)
	picker.hero_menu.item_selected.emit(hero_index)
	picker.secondary_spell_menu.select(0)
	_check(picker.primary_spell_label.text.contains("闪电链") and BattleConfig.VOLT not in picker.secondary_ids,
		"Thundercaller has fixed Chain Lightning in the first slot and cannot equip it again")
	_click_button(app.confirm_retry_button)
	await process_frame
	var replay := app.active_run as Run
	if not _check(replay.run_seed == seed_value and replay._player.hero_id == Heroes.THUNDERCALLER
		and replay.progression.equipped_spells() == [BattleConfig.VOLT]
		and app.ability_hint.text.contains("灯芯中继"), "The newly unlocked hero can be used immediately in a retry"):
		return null
	return replay


func _check_relay(run: Run) -> void:
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false
	_place_lamp(run, Vector3.ZERO)
	var first := _dummy(director, FIRST_ENEMY)
	var far := _dummy(director, FAR_ENEMY)
	var wrong_side := _dummy(director, NEAR_SIDE)
	run.progression.modifiers["enableLanternRefract"] = true
	_cast_lightning(run.combat, director)
	_check(first.health == 80 and far.health in [70, 80] and wrong_side.health == 100
		and _relay_count(run.combat) == 1 and run.objective.try_refract(),
		"One relay bridges the gap, picks the far side, and leaves Sacred Refraction available")
	_cast_lightning(run.combat, director)
	_check(_relay_count(run.combat) == 2 and wrong_side.health == 100,
		"A second cast may relay once again without bouncing back through the lamp")
	await _clear_field(run, director)

	_place_lamp(run, Vector3.ZERO)
	first = _dummy(director, FIRST_ENEMY)
	var direct := _dummy(director, Vector3(-1.1, 0, 0))
	far = _dummy(director, Vector3(3.3, 0, 0))
	_cast_lightning(run.combat, director)
	_check(run.combat.feedback_events[1][3] == direct.position and _relay_count(run.combat) == 1
		and far.health < 100, "Lightning uses a legal direct jump before seeking the lamp")
	await _clear_field(run, director)

	_place_lamp(run, Vector3.ZERO)
	first = _dummy(director, FIRST_ENEMY)
	var group: Array[Chaser] = []
	for index in 7:
		group.append(_dummy(director, FAR_ENEMY + Vector3.RIGHT * 0.62 * index))
	_cast_lightning(run.combat, director)
	_check(first.health == 80 and group.slice(0, 5).all(func(enemy: Chaser) -> bool: return enemy.health in [70, 80])
		and group.slice(5).all(func(enemy: Chaser) -> bool: return enemy.health == 100) and _relay_count(run.combat) == 1,
		"The usual field buff adds two hits once and the lamp itself consumes no enemy hit")
	if DisplayServer.get_name() != "headless":
		_check(run.combat._ring_meshes.has(Color("#79eee8")) and run.combat._effects.get_child_count() > 0,
			"The relay has its own rendered lamp pulse")
	await _clear_field(run, director)

	first = _dummy(director, FIRST_ENEMY)
	far = _dummy(director, FAR_ENEMY)
	_cast_lightning(run.combat, director)
	_check(first.health == 80 and far.health == 100 and _relay_count(run.combat) == 0,
		"Carrying the lamp leaves normal lightning intact without relay")
	await _clear_field(run, director)

	_place_lamp(run, Vector3.ZERO)
	first = _dummy(director, Vector3(-4.15, 0, 0))
	far = _dummy(director, FAR_ENEMY)
	_cast_lightning(run.combat, director)
	_check(first.health == 80 and far.health == 100 and _relay_count(run.combat) == 0,
		"A lamp outside jump range can't relay")
	await _clear_field(run, director)


func _check_party_ownership() -> void:
	const GUEST := 23
	var packed := load("res://game/run/full_run.tscn") as PackedScene
	var shared := packed.instantiate() as Run
	shared.setup = RunSetup.new(RunSetup.WASTELAND, 5221, {
		RunSetup.HOST_ID: RunSetup.player_pick(Heroes.LAMPLIGHTER, BattleConfig.VOLT),
		GUEST: RunSetup.player_pick(Heroes.THUNDERCALLER, &""),
	})
	shared.is_hosted = true
	root.add_child(shared)
	shared.set_physics_process(false)
	var director := shared.get_node(^"Enemies") as SpawnDirector
	_place_lamp(shared, Vector3.ZERO)
	var first := _dummy(director, FIRST_ENEMY)
	var far := _dummy(director, FAR_ENEMY)
	var guest := shared.party.members[GUEST]
	_cast_lightning(shared.combat, director)
	_check(first.health == 80 and far.health == 100 and _relay_count(shared.combat) == 0,
		"A Lamplighter with Chain Lightning can't borrow a teammate's ability")
	_cast_lightning(guest.combat, director)
	_check(far.health < 100 and _relay_count(guest.combat) == 1 and _relay_count(shared.combat) == 0,
		"The host's remote Thundercaller owns its own relay on the shared lamp")
	shared.queue_free()


func _cast_lightning(combat: Node, director: SpawnDirector) -> void:
	combat.elemental.advance(0.0, CAST_POINT, director.get_children(), false, combat._query)
	_check(combat.elemental.cast(BattleConfig.spell(BattleConfig.VOLT)), "Chain Lightning acquired its first enemy")


func _relay_count(combat: Node) -> int:
	return combat.feedback_events.filter(func(event: Array) -> bool: return event[7] == "灯芯中继").size()


func _clear_field(run: Run, director: SpawnDirector) -> void:
	await super._clear_field(run, director)
	run.combat.feedback_events.clear()


func _clean_fixture(profile_path: String) -> void:
	var directory := PlaytestLog.directory_for(profile_path)
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory.path_join(filename)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	for path in [profile_path, profile_path + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
