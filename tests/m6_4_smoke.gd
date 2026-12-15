extends "res://tests/m6_3_smoke.gd"

const PlaytestLog = preload("res://game/run/playtest_log.gd")
const Picker = preload("res://game/app/loadout_picker.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var first := await _open_ferry(Heroes.LAMPLIGHTER)
	var seed_value := first.run_seed
	var rng_state := first._director._rng.state
	var bridge := first.objective.stations[Ferry.BRIDGE]
	await _drive(first, bridge.position)
	first.request_lamp_toggle()
	await _wait_ticks(15)
	first.request_lamp_toggle()
	await _wait_ticks(3)
	await _light(first, bridge)
	first.request_lamp_toggle()
	await _wait_ticks(2)
	await _cross(first, Ferry.BRIDGE_Z)
	first.combat._launch_bolt(first._player.position, Vector3.LEFT)
	first.health.current_health = 0
	await _wait_ticks(3)
	await process_frame
	_check(paused and first.outcome == Run.Outcome.DEFEATED and app.retry_button.visible,
		"Defeat offers same-seed rechallenge")
	_click_button(app.retry_button)
	await process_frame
	_check(first == app.active_run and paused and app.retry_details.text.contains(str(seed_value))
		and app.retry_loadout.selection().hero_id == Heroes.LAMPLIGHTER,
		"Retry editor shows the original seed, ferry and opening selection")
	_select(app.retry_loadout, Heroes.NIGHTWATCH, Config.WIND)
	_click_button(app.cancel_retry_button)
	await process_frame
	_check(app.overlay_title.text == "战败" and app.menu_loadout.selection().hero_id == Heroes.LAMPLIGHTER,
		"Cancel returns to the original result without committing edits")
	_click_button(app.retry_button)
	await process_frame
	_select(app.retry_loadout, Heroes.NIGHTWATCH, Config.WIND)
	_click_button(app.confirm_retry_button)
	await process_frame
	var second := app.active_run as Run
	_check(second != first and second.setup.is_rechallenge and second.setup.level_id == RunSetup.FERRY
		and second.run_seed == seed_value and second._director._rng.state == rng_state,
		"Rechallenge builds a new Ferry run from the exact same seed and initial spawn RNG")
	_check(second._player.hero_id == Heroes.NIGHTWATCH and second.progression.equipped_spells() == [Config.ICE, Config.WIND]
		and second.health.current_health == second.health.max_health and second.progression.level == 1
		and second._player.boost_ready_tick == 0 and second.combat.bolts.get_child_count() == 0,
		"The changed hero and spells start with fresh health, upgrades, cooldown and projectiles")
	_check(not second.ferry.bridge_open and not second.ferry.tower_cleared and not second.boss_spawned
		and second.objective.stations[Ferry.TERMINAL].locked and second.objective.carrying
		and second.objective.stations.all(func(station) -> bool: return station.charged_ticks == 0),
		"Ferry branches, terminal, lamp and all charge are reset")

	second.health.protection_ticks = 99999
	second.combat.auto_cast = false
	second._director.enabled = false
	second.objective.guards_requested.disconnect(second._director.add_station_guards)
	await _light(second, second.objective.stations[Ferry.TOWER])
	second.request_lamp_toggle()
	await _wait_ticks(3)
	await _cross(second, Ferry.FORD_Z)
	await _light(second, second.objective.stations[Ferry.TERMINAL])
	second.combat._resolve_hit(second.boss, second.boss.health)
	await _wait_ticks(3)
	await process_frame
	_check(second.outcome == Run.Outcome.WON and app.retry_button.visible, "Victory also offers same-seed rechallenge")
	_check_records(app.profile_path, seed_value)
	_click_button(app.retry_button)
	await process_frame
	_select(app.retry_loadout, Heroes.LAMPLIGHTER, Config.ICE)
	_click_button(app.confirm_retry_button)
	await process_frame
	var third := app.active_run as Run
	_check(third.run_seed == seed_value and third.setup.level_id == RunSetup.FERRY
		and third.progression.equipped_spells() == [Config.FIRE, Config.ICE],
		"Victory retries the same seed with Frost Needle available as an earned secondary")
	third.elapsed_ticks = third.time_limit_seconds * Engine.physics_ticks_per_second - 1
	await _wait_ticks(3)
	await process_frame
	_check(third.outcome == Run.Outcome.TIMED_OUT and app.retry_button.visible, "Time expiry also offers a retry")
	_click_button(app.restart_button)
	await process_frame
	var regular := app.active_run as Run
	_check(regular.run_seed != seed_value and not regular.setup.is_rechallenge
		and regular.setup.level_id == RunSetup.FERRY, "Regular restart still uses a new seed")
	_click_button(app.return_button)
	await process_frame
	await _check_other_levels(app)
	_clean_fixture(app.profile_path)
	print("M6.4 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _check_other_levels(app: Node) -> void:
	_click_button(app.entrance.actions.wasteland)
	await process_frame
	var original := app.active_run as Run
	var seed_value := original.run_seed
	original._finish(Run.Outcome.DEFEATED)
	await process_frame
	_click_button(app.retry_button)
	await process_frame
	_select(app.retry_loadout, Heroes.NIGHTWATCH, &"")
	_click_button(app.confirm_retry_button)
	await process_frame
	var chosen := app.active_run as Run
	_check(chosen.setup.level_id == RunSetup.WASTELAND and chosen.run_seed == seed_value
		and chosen.progression.equipped_spells() == [Config.ICE],
		"Wasteland also keeps the exact seed and accepts an empty secondary")
	_click_button(app.return_button)
	await process_frame
	_click_button(app.entrance.actions.practice)
	await process_frame
	var practice := app.active_run as Run
	practice._finish(Run.Outcome.WON)
	await process_frame
	_check(practice.run_seed == Run.PRACTICE_SEED and not app.retry_button.visible
		and app.restart_button.visible, "Practice keeps the fixed equipment and its regular repeat action")


func _select(picker: Picker, hero: StringName, secondary: StringName) -> void:
	var index := current_scene._profile.unlocked_heroes.find(hero) as int
	picker.hero_menu.select(index)
	picker.hero_menu.item_selected.emit(index)
	picker.secondary_spell_menu.select(picker.secondary_ids.find(secondary))
	picker.secondary_spell_menu.item_selected.emit(picker.secondary_spell_menu.selected)


func _check_records(profile_path: String, seed_value: int) -> void:
	var path := PlaytestLog.directory_for(profile_path)
	var files := DirAccess.get_files_at(path)
	if not _check(files.size() == 2, "Two completed attempts produce exactly two local playtest records"):
		return
	var first: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join(files[0])))
	var second: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join(files[1])))
	_check(first.seed == seed_value and second.seed == seed_value and first.level_id == second.level_id
		and first.players[0].hero_id == String(Heroes.LAMPLIGHTER)
		and second.players[0].starting_spells == [String(Config.ICE), String(Config.WIND)]
		and first.first_crossing == "bridge" and second.first_crossing == "ford"
		and first.first_station == 1 and second.first_station == 2
		and first.charge_interruptions == 1 and second.charge_interruptions == 0
		and first.elapsed_seconds > 0 and second.elapsed_seconds > 0
		and first.outcome == "DEFEATED" and second.outcome == "WON",
		"Same-seed records capture the changed hero, opening spells, physical route, charge interruption and times")


func _clean_fixture(profile_path: String) -> void:
	var directory := PlaytestLog.directory_for(profile_path)
	for filename in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory.path_join(filename)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	for path in [profile_path, profile_path + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
