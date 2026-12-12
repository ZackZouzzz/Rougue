extends "res://tests/m4_1_smoke.gd"

const Profile = preload("res://game/progression/player_profile.gd")
const SPELL_PICKER := ^"UI/MainMenu/Center/Actions/StartingSpell"


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	var app := current_scene
	var profile_path: String = app.profile_path
	_check(not app._profile.frost_unlocked, "New profile starts with Fire Bolt")
	_click_button(app.get_node(FULL_BUTTON) as Button)
	var run := app.get_node(RUN_PATH) as Run
	run.objective.stations[0].charged_ticks = run.objective.required_ticks()
	run.objective.stations[0].lit = true
	run.objective.lit_count = 1
	run.defeat_source = &"charger"
	run._finish(Run.Outcome.DEFEATED)
	_check(paused and app.get_node(SUMMARY).text.contains("已解锁初始法术")
		and app.get_node(SUMMARY).text.contains("致命伤害  冲锋怪"), "Finishing with one lit station unlocks Frost Nova after defeat")
	var persisted := Profile.new(profile_path)
	_check(persisted.frost_unlocked and not persisted.unlock_frost(), "Reload preserves an idempotent unlock")
	var damaged := FileAccess.open(profile_path, FileAccess.WRITE)
	damaged.store_string("broken")
	damaged.close()
	_check(Profile.new(profile_path).frost_unlocked, "The backup recovers a damaged primary save")
	await process_frame
	await process_frame
	_click_button(app.get_node(OVERLAY_RETURN) as Button)
	await process_frame
	var picker := app.get_node(SPELL_PICKER) as OptionButton
	picker.select(1)
	_click_button(app.get_node(FULL_BUTTON) as Button)
	run = app.get_node(RUN_PATH) as Run
	_check(run.progression.level == 1 and run.progression.spell_level(Progression.FIRE) == 0
		and run.progression.spell_level(Progression.FROST) == 1, "Unlocked Frost Nova becomes the starting spell")
	for path in [profile_path, profile_path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("M4.3 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)
