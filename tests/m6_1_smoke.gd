extends "res://tests/m0_smoke.gd"

const Heroes = preload("res://game/content/hero_catalog.gd")
const Config = preload("res://game/content/combat_config.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Run = preload("res://game/run/run.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const APP := "res://game/app/app.tscn"

var _profile_path := "user://smoke-m61-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]


func _isolate_profile(node: Node) -> void:
	if node.name == &"App" and "profile_path" in node:
		node.profile_path = _profile_path
		_use_normal_difficulty(node)


func _verify() -> void:
	var persistent_test := OS.get_environment("ROUGUE_M61_RELAUNCH")
	if persistent_test in ["write", "read"]:
		var id := OS.get_environment("ROUGUE_M61_TEST_ID")
		if id.is_empty() or not id.is_valid_identifier():
			quit(1)
			return
		_profile_path = "user://smoke-m61-relaunch-%s.json" % id
		_reload_app()
		await scene_changed
		await process_frame
		if persistent_test == "write":
			_select_hero(Heroes.NIGHTWATCH)
			_select_secondary(Config.WIND)
		_check(current_scene.selected_player() == RunSetup.player_pick(Heroes.NIGHTWATCH, Config.WIND),
			"Application opens with the saved hero and secondary")
		if persistent_test == "read":
			_clear_profile()
		quit(1 if _failures else 0)
		return

	_reload_app()
	await scene_changed
	await process_frame
	var app := current_scene
	var loadout = app.menu_loadout
	_check(app._profile.unlocked_heroes == [Heroes.LAMPLIGHTER, Heroes.NIGHTWATCH]
		and loadout.hero_menu.item_count == 3 and loadout.hero_menu.is_item_disabled(2),
		"A fresh profile offers both initial heroes and shows the locked Thundercaller")
	_check(loadout.primary_spell_label.text.contains("火矢")
		and Config.ICE not in loadout.secondary_ids and Config.FIRE not in loadout.secondary_ids,
		"Lamplighter has fixed Fire Bolt and a filtered secondary list")
	_click_button(app.entrance.actions.main)
	await process_frame
	_check_opening(Heroes.LAMPLIGHTER, [Config.FIRE, Config.VOLT], RunSetup.TRIAL)
	var original := app.active_run as Run
	_click_button(app.pause_button)
	await process_frame
	_check(paused and app.restart_button.is_visible_in_tree(), "Pause exposes the restart action")
	_click_button(app.restart_button)
	await process_frame
	_check_opening(Heroes.LAMPLIGHTER, [Config.FIRE, Config.VOLT], RunSetup.TRIAL)
	_check(app.active_run != original and not paused, "Pause restart replaces the run and resumes")
	_click_button(app.return_button)
	await process_frame

	_select_secondary(Config.WIND)
	_select_hero(Heroes.NIGHTWATCH)
	_check(loadout.primary_spell_label.text.contains("霜针") and Config.ICE not in loadout.secondary_ids
		and Config.FIRE in loadout.secondary_ids and app._profile.secondary_spell == Config.WIND,
		"Nightwatch inherits a legal secondary and reserves Frost Needle for the first slot")
	_select_secondary(Config.FIRE)
	_select_hero(Heroes.LAMPLIGHTER)
	_check(loadout.secondary_ids[loadout.secondary_spell_menu.selected] == &"",
		"An old secondary matching the new primary becomes empty")
	_select_hero(Heroes.NIGHTWATCH)
	_click_button(app.entrance.actions.wasteland)
	_check_opening(Heroes.NIGHTWATCH, [Config.ICE], RunSetup.WASTELAND)
	var run := app.active_run as Run
	_check(run._player.get_node("Mage/Cloak").material_override != null and not app._profile.frost_unlocked,
		"Nightwatch has a distinct cloak and owns the first-slot Frost Needle on a fresh save")
	run._finish(Run.Outcome.DEFEATED)
	await process_frame
	_click_button(app.restart_button)
	await process_frame
	_check_opening(Heroes.NIGHTWATCH, [Config.ICE], RunSetup.WASTELAND)
	_check(app.active_run != run and not paused, "Defeat restart replaces the run and resumes")
	_click_button(app.return_button)
	await process_frame

	_select_secondary(Config.WIND)
	_click_button(app.entrance.actions.practice)
	await process_frame
	_check_opening(Heroes.LAMPLIGHTER, [Config.FIRE, Config.ICE], RunSetup.PRACTICE)
	run = app.active_run
	_check(run.run_seed == Run.PRACTICE_SEED, "Practice uses its fixed seed")
	_click_button(app.return_button)
	await process_frame

	_reload_app()
	await scene_changed
	await process_frame
	_check(current_scene.selected_player() == RunSetup.player_pick(Heroes.NIGHTWATCH, Config.WIND),
		"Scene reload restores the saved selection after a fixed practice run")
	_write_profile(_profile_path, "broken")
	var recovered := Profile.new(_profile_path)
	_check(recovered.selected_hero == Heroes.NIGHTWATCH and recovered.secondary_spell == Config.WIND
		and _read_schema() == Profile.SCHEMA_VERSION, "A damaged primary is recovered and rewritten from its backup")
	_clear_profile()
	for unlocked in [false, true]:
		_write_profile(_profile_path, JSON.stringify({"schema_version": 1, "frost_unlocked": unlocked}))
		var migrated := Profile.new(_profile_path)
		_check(migrated.frost_unlocked == unlocked and migrated.selected_hero == Heroes.LAMPLIGHTER
			and migrated.secondary_spell == Config.VOLT and migrated.selected_difficulty == Config.EASY
			and _read_schema() == Profile.SCHEMA_VERSION,
			"V1 Frost Needle unlock %s survives migration with the default opening and difficulty" % unlocked)
		_clear_profile()
	_write_profile(_profile_path, "broken")
	_write_profile(_profile_path + ".bak", "broken")
	_check(Profile.new(_profile_path).selected_hero == Heroes.LAMPLIGHTER,
		"Two damaged copies fall back to the initial hero")
	_clear_profile()
	print("M6.1 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _reload_app() -> void:
	if change_scene_to_file(APP) != OK:
		push_error("M6.1 could not load the main scene.")
		quit(1)


func _select_hero(hero: StringName) -> void:
	var index: int = current_scene._profile.unlocked_heroes.find(hero)
	current_scene.menu_loadout.hero_menu.select(index)
	current_scene.menu_loadout.hero_menu.item_selected.emit(index)


func _select_secondary(spell: StringName) -> void:
	var index: int = current_scene.menu_loadout.secondary_ids.find(spell)
	current_scene.menu_loadout.secondary_spell_menu.select(index)
	current_scene.menu_loadout.secondary_spell_menu.item_selected.emit(index)


func _check_opening(hero: StringName, spells: Array, level: StringName) -> void:
	var run := current_scene.active_run as Run
	_check(run != null and run.setup.level_id == level and run._player.hero_id == hero
		and run.progression.equipped_spells() == spells
		and current_scene.spells_label.text.contains(Heroes.definition(hero).name),
		"%s opens %s with %s and shows the hero in the HUD" % [hero, level, spells])


func _write_profile(path: String, data: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(data)
	file.close()


func _read_schema() -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_profile_path))
	return int(data.get("schema_version", 0)) if data is Dictionary else 0


func _clear_profile() -> void:
	for path in [_profile_path, _profile_path + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
