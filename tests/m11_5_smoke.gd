extends SceneTree
## All money, upgrades and forced finishes below are confined to a disposable profile.
const Chaser = preload("res://game/world/chaser.gd")
const Run = preload("res://game/run/run.gd")
const Profile = preload("res://game/progression/player_profile.gd")
const Progress = preload("res://game/progression/run_progression.gd")
const Config = preload("res://game/content/combat_config.gd")
const Lang = preload("res://game/ui/language.gd")
const Book = Profile.Codex
var failures := 0
var path := "user://codex-check-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = path
			node._use_touch = OS.get_environment("ROUGUE_SOLO_DESKTOP") != "1")
	_verify.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + label)


func _screen(tag: String) -> void:
	for i in 4:
		await process_frame
	var panel = current_scene.codex_panel
	if panel.visible:
		for control in panel.tiles + [panel.title, panel.hint, panel.detail, panel.effect, panel.confirm]:
			if control.visible:
				_check(root.get_visible_rect().encloses(control.get_global_rect()), "Layout " + tag)
				if Lang.english:
					_check(not RegEx.create_from_string("[一-龥]").search(control.text), "English " + control.text)
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func _write(file_path: String, data: Dictionary) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _ledger() -> void:
	var legacy := path + "-legacy"
	var data := Profile.new(legacy)._data()
	data.erase("codex")
	data.schema_version = 2
	data.stamps = {"wasteland": 150000, "trip_mine": 1230000, "lone_lamp": 900000}
	_write(legacy, data)
	var p := Profile.new(legacy)
	p = Profile.new(legacy)
	_check(p.codex.wallets.wasteland == 3 and p.codex.wallets.mine == 0 and p.codex.cleared(1) == 1, "Migrate v2 once, exclude contracts")
	_check(not p.choose_card(&"book_flare", true) and not p.choose_card(&"book_arc", false), "Reject overdraft or locked equip")
	var s := p.settle("wasteland", Config.NORMAL, true, 13000, {"ignite": 99})
	_check(s.gain == 3 and not s.first and s.stamp.is_empty(), "Repeat slower win pays")
	_check(p.choose_card(&"book_flare", true) and not p.choose_card(&"book_flare", true), "No repeat purchase")
	_check(p.settle("mine", Config.EASY, true, 10000, {}).is_empty() and p.settle("lone_lamp", Config.NORMAL, true, 10000, {}).is_empty(), "Ineligible maps")
	_check(p.settle("mine", Config.NORMAL, false, 3599, {}).gain == 0 and p.settle("mine", Config.NORMAL, false, 3600, {}).gain == 1, "Defeat threshold")
	_check(p.settle("mine", Config.HARD, true, 6000, {"chain": 7}).gain == 4 and p.settle("ferry", Config.NIGHTMARE, true, 6000, {"chain": 6}).gain == 5, "Difficulty rates")
	_check(not p.codex.unlocked(&"book_storm") and not p.codex.unlocked(&"book_spread"), "Single-chain high score")
	_check(p.settle("wasteland", Config.NORMAL, true, 3600, {"ignite": 1, "freeze": 100, "coals": 200, "chain": 8}).new == 4, "Four earned cards")
	var bad := p._data()
	bad.codex.wallets.wasteland = -1
	_write(legacy, bad)
	p = Profile.new(legacy)
	_check(p.codex.wallets.wasteland == 3 and p.codex.equipped == "book_flare" and p.codex.unlocked(&"book_storm"), "Restore valid backup without refund")
	p._path = legacy + "-missing/profile.json"
	var previous := p._data()
	_check(not p.choose_card(&"book_storm", false) and p._data() == previous, "Roll back failed save")
	for id in Book.CARDS:
		var entry: Array = Book.CARDS[id]
		_check(Lang.EN.has(entry[1]) and Lang.EN.has(entry[2]), "Translation " + String(id))
		var draft := Progress.new()
		draft.trees_enabled = true
		draft.chapter_pool.append(id)
		_check(not draft.can_learn(id), "Prerequisite " + String(id))
		match entry[3]:
			&"fusion": draft.upgrade_stacks[Config.Skills.Fusion.OVERLOAD] = 1
			&"evolution": draft.upgrade_stacks[&"volt_avatar"] = 1
			_: draft.upgrade_stacks[entry[3]] = 1
		draft.grant_relics(1)
		draft.open_next_offer()
		_check(draft.offer_options[2] == id and draft.accept_choice(draft.offer_id, id) and draft.upgrade_stacks.has(id), "Learn " + String(id))
		draft.free()


func _effects(run: Run) -> void:
	var m := run.combat.elemental
	var fx := m.skills
	var target := run._director.add_chaser(Vector3(0.25, 0, 0))
	target.health = 500
	m._enemies = run._director.get_children()
	for id in Book.CARDS:
		fx.owned[id] = 1
	for i in 2:
		m._apply_spell(Config.spell(Config.FIRE), target, 1, false, false, {}, Vector3.ZERO)
		fx._freeze(target, 60)
	_check(fx.ignited == 1 and target.status.burn_ticks == 300 and fx.frozen == 1 and target.status.freeze_ticks == 90, "Unique status targets and durations")
	target.status.freeze_ticks = 0
	fx.fusion._hit(m, target, 10)
	_check(target.status.chill_ticks == 60, "Fusion slow")
	fx.advance(m, 1, Vector3.ZERO)
	fx.advance(m, 481, Vector3.ZERO)
	_check(fx.block() and not fx.block(), "Single shield")
	fx.owned[&"fire_lava"] = 1
	target.health = 1
	run.fire_trail._scorch(Vector3.ZERO, 2.0, 60, m._enemies, run.combat)
	_check(run.fire_trail.ember_kills == 1 and target.status.lava_ticks > 120, "Lava kill")
	var first := run._director.add_chaser(Vector3.ZERO)
	for i in 7:
		run._director.add_chaser(Vector3(5.0 + i * 0.25, 0, 0))
	m._enemies = run._director.get_children()
	m._chain(Config.spell(Config.VOLT), 1.0, first, 7)
	_check(fx.longest_chain >= 8, "Eight distinct hits across 5m gap")
	fx._frozen_deaths.append(Vector3.ZERO)
	var before := run.combat.bolts.get_child_count()
	fx.finish_tick(m)
	_check(run.combat.bolts.get_child_count() == before + 10, "Crown creates ten shards")
	var targets: Array[Chaser] = []
	var points := PackedVector3Array()
	for i in 4:
		var victim := run._director.add_chaser(Vector3(1.0 + i * 0.5, 0, 0))
		victim.health = 150
		targets.append(victim)
		points.append(victim.position)
	first.status.ignite(180, 30, 1.5)
	run.fire_trail._pass_fire(first, targets, points, 600, run.combat)
	_check(run.fire_trail.transfers == 3 and targets[3].status.burn_ticks == 0, "Spread reaches one extra target")
	m._enemies = run._director.get_children()
	fx.owned[&"wind_pull"] = 1
	fx.pull(m, Vector3.ZERO)
	_check(not targets[3].status.impulse.is_zero_approx(), "Extended pull reaches 2.5m")
	fx.owned[&"volt_storm"] = 1
	fx._lightning(m, 600, Vector3.ZERO, 0)
	fx._lightning(m, 779, Vector3.ZERO, 0)
	_check(fx._due[&"volt_storm"] == 780, "Storm interval shortened to 180 ticks")
	fx._lightning(m, 780, Vector3.ZERO, 0)
	_check(fx._due[&"volt_storm"] == 960, "Storm repeats every three seconds")


func _verify() -> void:
	_ledger()
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var panel = app.codex_panel
	var p := app._profile as Profile
	app.entrance.actions.codex.pressed.emit()
	await _screen("zh-empty")
	_check(panel.confirm.disabled and paused, "New codex")
	panel.close()
	app.select_difficulty(Config.NORMAL)
	app.entrance.actions.wasteland.pressed.emit()
	var run := app.active_run as Run
	run.progression.grant_upgrade(&"fire_ignite")
	run.objective.lit_count = 3
	run.elapsed_ticks = 12000
	run._finish(Run.Outcome.WON)
	await _screen("zh-win")
	_check(p.codex.wallets.wasteland == 3 and app.overlay_summary.text.contains("火焰精华 +3") and app.charm_menu.item_count == 4, "One payment and charm")
	_check(root.get_visible_rect().encloses(app.overlay_return.get_global_rect()), "First clear fits")
	app._on_finished(Run.Outcome.WON)
	_check(p.codex.wallets.wasteland == 3 and not app.overlay_summary.text.contains("精华 +"), "No duplicate grant or receipt")
	app._open_retry()
	app._confirm_retry()
	run = app.active_run
	run.elapsed_ticks = 18000
	run._finish(Run.Outcome.WON)
	app._return_to_menu()
	app.entrance.actions.codex.pressed.emit()
	panel.confirm.pressed.emit()
	_check(panel.pending and p.codex.wallets.wasteland == 6, "Confirm before debit")
	panel.cancel.pressed.emit()
	_check(not panel.pending and p.codex.wallets.wasteland == 6, "Cancel safe")
	panel.confirm.pressed.emit()
	panel.confirm.pressed.emit()
	_check(Profile.new(path).codex.equipped == "book_flare" and p.codex.wallets.wasteland == 0, "Purchase saved")
	await _screen("zh-codex")
	panel.close()
	app._choose_charm(3, app.charm_menu)
	app.entrance.actions.wasteland.pressed.emit()
	run = app.active_run
	_check(run.health.charm.id == &"censer" and run.progression.chapter_pool[0] == &"book_flare", "Charm and pool in game")
	run.objective.drop_carried_lamp(run._player.position)
	for i in 180:
		run._advance_charm(run.health, run._player)
	_check(run.health.charm.uses == 1 and run.fire_trail.fields.size() == 1, "Charm produces field")
	run.progression.grant_upgrade(&"fire_ignite")
	run.progression.grant_relics(1)
	run.progression.open_next_offer()
	app._show_upgrade()
	await _screen("zh-draft")
	_check(app.upgrade_cards[2].text.contains("引燃风暴"), "Draft in third slot")
	_effects(run)
	app._return_to_menu()
	app.select_difficulty(Config.EASY)
	app.entrance.actions.wasteland.pressed.emit()
	app.active_run._finish(Run.Outcome.WON)
	_check(p.codex.wallets.wasteland == 0 and app.active_run.progression.chapter_pool.is_empty(), "Easy unchanged")
	app._return_to_menu()
	for key in Book.ESSENCE:
		p.settle(key, Config.HARD, true, 18000, {"ignite": 25, "coals": 10, "chain": 8, "freeze": 3})
	app.language_button.pressed.emit()
	await scene_changed
	app = current_scene
	panel = app.codex_panel
	app.entrance.actions.codex.pressed.emit()
	await _screen("en-codex")
	panel.tabs[1].pressed.emit()
	await _screen("en-feats")
	panel.tabs[2].pressed.emit()
	panel.confirm.pressed.emit()
	await _screen("en-records")
	_check(Profile.new(path).codex.gold, "Cloak saved after six Hard wins")
	panel.close()
	app.select_difficulty(Config.HARD)
	app.entrance.actions.wasteland.pressed.emit()
	_check(app.active_run._player.get_node("Mage/Cloak").material_override != null, "Cloak rendered")
	app._return_to_menu()
	await process_frame
	OS.delay_msec(120)
	print("M11.5 smoke finished with %d failure(s)." % failures)
	quit(failures)
