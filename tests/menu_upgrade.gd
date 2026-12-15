extends SceneTree
## Run externally with --main-pack (old build first, new build second).
## Both processes use a unique disposable profile, never player_profile.json.
const Profile = preload("res://game/progression/player_profile.gd")
const Lang = Profile.Lang
const Shot = preload("res://game/run/run.gd")
var failure := false
var save_path: String


func _initialize() -> void:
	var tag := OS.get_environment("ROUGUE_MIGRATION_ID")
	if not tag.is_valid_identifier() or tag.length() > 64:
		push_error("Provide a unique ROUGUE_MIGRATION_ID for this pair of runs")
		quit(1)
		return
	save_path = "user://upgrade-probe-" + tag + ".json"
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = save_path
			node._use_touch = true)
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS | " if ok else "FAIL | ", label)
	failure = failure or not ok


func _hashes() -> Array:
	var files := [save_path, save_path + ".bak", save_path.get_basename() + "-expedition.json",
		save_path.get_basename() + "-expedition.json.bak", Profile.Weekly.new(save_path).path_for(5)]
	var hashes := []
	for file in files:
		hashes.append(FileAccess.get_sha256(file))
	return hashes


func _verify() -> void:
	var create := "--create" in OS.get_cmdline_user_args()
	if create == FileAccess.file_exists(save_path):
		push_error("Refusing to overwrite a fixture or test a missing save")
		quit(1)
		return
	var before := [] if create else _hashes()
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var profile := app._profile as Profile
	if create:
		profile.unlock_frost()
		profile.unlock_expedition()
		profile.unlock_hero(Profile.Heroes.THUNDERCALLER)
		app.select_difficulty(Profile.Config.HARD)
		profile.settle("wasteland", Profile.Config.HARD, true, 5400, {"fire_build": true})
		profile.weekly.record(5, 9001, true)
		app.select_scene_quality(0)
		app._open_expedition()
		app.itinerary.seed_value = 96127
		app.itinerary.cards[0].pressed.emit()
		app.itinerary.confirm.pressed.emit()
		await process_frame
		app.active_run.elapsed_ticks = 3600
		app.active_run._finish(Shot.Outcome.WON)
		await process_frame
		_check(app.itinerary.mode == "claim", "Old version reached camp")
		app._close_itinerary()
		profile.select_loadout(Profile.Heroes.NIGHTWATCH, Profile.Config.FIRE)
		_check(Lang.switch_language(save_path) == OK and "" not in _hashes(), "Old files complete")
	else:
		_check(Lang.english and app.scene_quality() == 0, "Language and quality")
		_check(profile.frost_unlocked and Profile.Heroes.THUNDERCALLER in profile.unlocked_heroes, "Prior unlocks")
		_check(app.selected_difficulty() == Profile.Config.HARD and profile.selected_hero == Profile.Heroes.NIGHTWATCH
			and profile.secondary_spell == Profile.Config.FIRE, "Loadout and difficulty")
		_check(profile.stamps.get("wasteland") == 90000 and profile.codex.fire_charm, "Stamp, best and codex")
		_check(profile.weekly.read_score(5).get("best_ticks") == 9001, "Weekly best")
		_check(app.entrance.primary_action == "trip" and app.entrance.checkpoint.stage == 2, "Resume takes priority")
		app.entrance.actions.options.pressed.emit()
		app.language_button.pressed.emit()
		await scene_changed
		app = current_scene
		_check(not Lang.english and app.entrance.main.text == "继续远征", "Chinese after English")
		_check(before == _hashes(), "Menu and language reload left both saves, backups and weekly record byte-identical")
		app.entrance.main.pressed.emit()
		_check(app.itinerary.mode == "claim" and app.expedition.data.seed == 96127, "Original route seed and unclaimed reward")
		app.itinerary.cards[0].pressed.emit()
		app.itinerary.confirm.pressed.emit()
		app.itinerary.confirm.pressed.emit()
		await process_frame
		_check(app.active_run != null and app.active_run.salt != null and app.active_run.setup.journey, "Depart on leg two")
		app._return_to_menu()
	await process_frame
	OS.delay_msec(150)
	quit(1 if failure else 0)
