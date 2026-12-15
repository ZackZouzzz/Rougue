extends "res://tests/m2_1_smoke.gd"

const Progression = preload("res://game/progression/run_progression.gd")
const BattleConfig = preload("res://game/content/combat_config.gd")


func _verify() -> void:
	node_added.connect(_set_test_seed)
	if not _check(change_scene_to_file("res://game/app/app.tscn") == OK, "Load main scene"):
		quit(1)
		return
	await scene_changed
	await process_frame
	_click_button(current_scene.get_node(START_BUTTON) as Button)
	var run := current_scene.get_node(RUN_PATH) as Run
	var director := run.get_node(^"Enemies") as SpawnDirector
	director.enabled = false
	run.combat.auto_cast = false
	await _verify_drafts(run, director)
	_verify_rarity_and_exhaustion()
	print("M2.2 smoke finished with %d failure(s)." % _failures)
	quit(1 if _failures else 0)


func _verify_drafts(run: Run, director: SpawnDirector) -> void:
	var replay := Progression.new()
	replay.set_run_seed(TEST_SEED)
	var progress := run.progression
	replay.trees_enabled = progress.trees_enabled
	replay.set_starting_spell(progress.equipped_spells()[0])
	for spell in progress.equipped_spells().slice(1):
		replay.add_starting_spell(spell)
	var cards := current_scene.get_node(CARDS)
	replay.experience = 49
	progress.drop_experience(Vector3.ZERO, 49)
	await _wait_ticks(4)
	await process_frame
	var tick_at_offer := run.elapsed_ticks
	for index in 6:
		for extra_spawn_draw in range(index + 1):
			director._rng.randf()
		replay.open_next_offer()
		var offered := progress.offer_options.duplicate()
		_check(paused and progress.offer_id == index + 1 and offered == replay.offer_options
			and offered.size() == 3 and _unique(offered),
			"Offer %d has three distinct cards and replays despite extra spawn RNG draws" % (index + 1))
		_check(offered.all(func(id: StringName) -> bool:
			var row := BattleConfig.upgrade(id)
			return not row.is_empty() and int(progress.upgrade_stacks.get(id, 0)) < int(row.maxStacks)),
			"Offer %d includes only eligible configured cards" % (index + 1))
		_check(not run.choose_upgrade(progress.offer_id, Progression.VITALITY),
			"A known but unoffered upgrade is rejected")
		replay.accept_choice(replay.offer_id, offered[0])
		_click_button(cards.get_node(^"Option1") as Button)
		await process_frame
		if index < 5:
			await process_frame
			_check(tick_at_offer == run.elapsed_ticks, "Pending choices keep battle time frozen")
	await _wait_ticks(2)
	_check(not paused and progress.level == 7 and progress.experience == 1
		and progress.upgrade_stacks == replay.upgrade_stacks,
		"Six sequential choices preserve overflow and reproduce the same build")
	replay.free()


func _verify_rarity_and_exhaustion() -> void:
	var counts := {"COMMON": 0, "RARE": 0, "EPIC": 0}
	for seed_value in 1500:
		var example := Progression.new()
		example.set_run_seed(seed_value)
		example.experience = 3
		example.open_next_offer()
		var rarity: String = BattleConfig.upgrade(example.offer_options[0]).rarity
		counts[rarity] += 1
		example.free()
	for rarity: String in counts:
		var actual := float(counts[rarity]) / 1500.0
		var expected := float(BattleConfig.rarity_weights()[rarity]) / 100.0
		_check(absf(actual - expected) < 0.045, "%s first-card frequency matches its configured weight" % rarity)
	var capped := Progression.new()
	for id in BattleConfig.upgrade_ids():
		capped.upgrade_stacks[id] = int(BattleConfig.upgrade(id).maxStacks)
	capped.experience = 3
	capped.open_next_offer()
	_check(capped.offer_options.size() == 3 and _unique(capped.offer_options)
		and capped.offer_options.all(func(id: StringName) -> bool: return id in Progression.GENERIC_OPTIONS),
		"An exhausted pool still offers three distinct fallback options")
	capped.free()


func _unique(options: Array[StringName]) -> bool:
	return options[0] != options[1] and options[0] != options[2] and options[1] != options[2]
