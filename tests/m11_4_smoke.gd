extends SceneTree
## Starts real single-player maps with a disposable profile. Finish signals are injected.
const Run = preload("res://game/run/run.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Config = preload("res://game/content/combat_config.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Lang = preload("res://game/ui/language.gd")
const Chapters = Config.Chapters
const Progress = preload("res://game/progression/run_progression.gd")
var failures := 0
var path := "user://chapter-check-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = path
			node._use_touch = OS.get_environment("ROUGUE_SOLO_DESKTOP") != "1")
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("FAIL | " + label)
		failures += 1


func _screen(tag: String) -> void:
	for i in 4:
		await process_frame
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _check_pool() -> void:
	for id in Chapters.CARDS:
		var rule: Array = Chapters.CARDS[id]
		_check(Lang.EN.has(rule[1]) and Lang.EN.has(rule[2]), "Bilingual " + String(id))
		var p := Progress.new()
		p.trees_enabled = true
		p.set_run_seed(11014)
		p.grant_relics(8)
		p.chapter_pool = Chapters.pool({rule[0]: 17000})
		_check(not p.can_learn(id), "Prerequisite required")
		match rule[3]:
			&"fusion": p.upgrade_stacks[Config.Skills.Fusion.OVERLOAD] = 1
			&"evolution": p.upgrade_stacks[&"volt_avatar"] = 1
			_:
				p.set_starting_spell(Config.Skills.spell(rule[3]))
				p.upgrade_stacks[rule[3]] = 1
		p.chapter_pool.clear()
		p.grant_upgrade(id)
		_check(not p.upgrade_stacks.has(id), "Locked card rejected")
		p.chapter_pool = Chapters.pool({rule[0]: 17000})
		p.open_next_offer()
		_check(p.offer_options[2] == id, "Earned and eligible")
		var old := p.offer_id
		_check(p.reroll(old) and id not in p.offer_options and not p.accept_choice(old, id), "Reroll and stale choice")
		p.accept_choice(p.offer_id, p.offer_options[0])
		p.open_next_offer()
		_check(id not in p.offer_options, "Round free of chapter cards")
		p.accept_choice(p.offer_id, p.offer_options[0])
		p.open_next_offer()
		_check(p.accept_choice(p.offer_id, id) and not p.can_learn(id), "Learn once " + String(id))
		p.free()


func _effects(run: Run) -> void:
	var m := run.combat.elemental
	var fx := m.skills
	var t := run.fire_trail
	var target := run._director.add_chaser(Vector3(0.25, 0, 0))
	target.health = 500
	m._enemies = run._director.get_children()
	for id in Chapters.CARDS:
		fx.owned[id] = 1
	t._leave_field(Vector3.ZERO, 1, run.combat)
	t._scorch(Vector3.ZERO, 1.0, 1, m._enemies, run.combat)
	_check(target.health == 500 - int(t._embers.damage) - 3 and t.fields[0].lifetime == t._duration + 60, "Coals")
	target.health = 500
	fx._footprints(m, 6, Vector3.ZERO, 0)
	fx._footprints(m, 12, Vector3.RIGHT, 1)
	fx._footprints(m, 18, Vector3.RIGHT, 0)
	_check(target.health == 496, "Rime respects per-target interval")
	fx._lightning(m, 1, Vector3.ZERO, 0)
	run.objective.drop_carried_lamp(Vector3.ZERO)
	fx._lightning(m, 100, Vector3.ZERO, 0)
	fx._lightning(m, 219, Vector3.ZERO, 0)
	_check(target.health == 496, "Rod waits two seconds after placement")
	fx._lightning(m, 220, Vector3.ZERO, 0)
	_check(target.health == 480, "Rod zaps")
	fx._wind(m, 230, Vector3.ZERO, 5.9)
	_check(target.health == 480, "No stationary chime")
	fx._wind(m, 231, Vector3.ZERO, 0.2)
	_check(target.health == 468 and not target.status.impulse.is_zero_approx(), "Chime")
	fx.fusion._hit(m, target, 24)
	_check(target.health == 438, "Fuse")
	fx.advance(m, 300, Vector3.ZERO)
	fx.advance(m, 600, Vector3.ZERO)
	_check(target.health == 402, "Dawnbreak")


func _old_profile() -> void:
	var legacy := path.get_basename() + "-legacy.json"
	var folder := legacy.get_basename() + "-runs"
	DirAccess.make_dir_recursive_absolute(folder)
	var file := FileAccess.open(legacy, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema_version": 1, "frost_unlocked": true}))
	file.close()
	for key in ["wasteland", "mine", "salt", "cavern", "city"]:
		file = FileAccess.open(folder.path_join(key + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"outcome": "WON", "difficulty_id": "normal" if key != "city" else "easy",
			"level_id": key, "elapsed_seconds": 152.5}))
		file.close()
	var old := Profile.new(legacy)
	_check(Chapters.completed(old.stamps) == 4 and old.stamps.get("cavern") == 152500
		and old.frost_unlocked and old.expedition_unlocked and not old.stamps.has("city"), "Import four legacy chapters excluding Easy")
	_check(Profile.new(legacy).stamps == old.stamps, "Idempotent legacy stamp migration")


func _verify() -> void:
	_old_profile()
	_check_pool()
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	app._open_chapters()
	await _screen("zh-journey")
	_check(app.chapters.selected == "wasteland" and not app.chapters.start.disabled, "First chapter")
	app.chapters.cards.salt.pressed.emit()
	app._depart_chapter("salt")
	_check(app.active_run == null and app.chapters.start.disabled, "Gate checks on launch")
	app.chapters.cards.wasteland.pressed.emit()
	app.chapters.start.pressed.emit()
	var run := app.active_run as Run
	_check(run.setup.difficulty_id == Config.NORMAL and app.selected_difficulty() == Config.EASY, "Normal journey leaves Easy preference intact")
	run.objective.lit_count = 3
	run.elapsed_ticks = 12000
	run._finish(Run.Outcome.WON)
	await _screen("zh-first")
	_check(app.overlay_summary.text.contains("长明余火") and app.chapter_return.visible, "First reward in results")
	_check(root.get_visible_rect().encloses(app.overlay_return.get_global_rect()), "Results fit")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run as Run
	_check(run.progression.chapter_pool.is_empty(), "Retry preserves initial pool")
	run.elapsed_ticks = 9000
	run._finish(Run.Outcome.WON)
	_check(not app.overlay_summary.text.contains("长明余火") and app._profile.stamps.wasteland == 150000, "Record only on repeat")
	app.chapter_return.pressed.emit()
	await _screen("zh-fork")
	_check(app.chapters.selected == "mine" and Chapters.available("ferry", app._profile.stamps), "Both paths open")
	for key in ["ferry", "salt", "cavern", "city"]:
		app.chapters.cards[key].pressed.emit()
		app.chapters.start.pressed.emit()
		run = app.active_run as Run
		_check(String(run.level_id) == key and &"chapter_coals" in run.progression.chapter_pool, "Reached " + key)
		run.elapsed_ticks = 15000
		run._finish(Run.Outcome.WON)
		app.chapter_return.pressed.emit()
		await process_frame
	_check(Chapters.completed(app._profile.stamps) == 5 and app.chapters.selected == "mine", "Suggest missing branch")
	app.chapters.back.emit()
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	app._open_chapters()
	await _screen("en-finish")
	_check(app.chapters.start.text.contains("Normal") and app._profile.stamps.size() == 5, "English and saved progress")
	app.chapters.back.emit()
	app.entrance.actions.wasteland.pressed.emit()
	_check(app.active_run.simple_mode and app.active_run.progression.chapter_pool.is_empty(), "Easy untouched")
	app._return_to_menu()
	app.select_difficulty(Config.HARD)
	app.entrance.actions.mine.pressed.emit()
	run = app.active_run as Run
	run._finish(Run.Outcome.DEFEATED)
	_check(not app._profile.stamps.has("mine"), "No rewards on loss")
	app._restart_run()
	run = app.active_run as Run
	run.elapsed_ticks = 22113
	run._finish(Run.Outcome.WON)
	await _screen("en-first")
	_check(app.overlay_summary.text.contains("Rime Sigil") and Chapters.pool(app._profile.stamps).size() == 6, "Fill missing branch")
	app._return_to_menu()
	app.select_difficulty(Config.NORMAL)
	app.entrance.actions.wasteland.pressed.emit()
	run = app.active_run as Run
	run.progression.grant_upgrade(&"fire_ignite")
	run.progression.grant_upgrade(&"fire_embers")
	run.progression.grant_relics(1)
	run.progression.open_next_offer()
	app._show_upgrade()
	await _screen("en-reward")
	_check(app.upgrade_cards[2].text.contains("Banked Embers"), "Reward on card")
	_effects(run)
	app._return_to_menu()
	var old := Profile.new(path)
	var saved := old.stamps.duplicate()
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("broken")
	file.close()
	var restored := Profile.new(path)
	_check(restored.stamps == saved and Chapters.pool(restored.stamps).size() == 6, "Recover from old stamp backup")
	_check(Chapters.completed({"lone_lamp": 1, "trip_mine": 1, "city": 1}) == 0, "No skipping via contracts or out-of-order stamps")
	_check(Chapters.completed({"wasteland": 1, "mine": 1, "salt": 1}) == 3, "Mine branch")
	await process_frame
	OS.delay_msec(150)
	print("M11.4 smoke finished with %d failure(s)." % failures)
	quit(failures)
