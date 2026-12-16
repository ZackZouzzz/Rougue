extends SceneTree
## Exercise campaign setup and settlement separately from the practice variants.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const C = S.Config
const MAPS := [S.WASTELAND, S.MINE, S.FERRY, S.SALT, S.CAVERN, S.CITY]
var profile := "user://encounters-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
var shots := OS.get_environment("ROUGUE_SOLO_SHOTS")
var failures := 0


func _initialize() -> void:
	node_added.connect(func(node: Node):
		if node.name == &"App":
			node.profile_path = profile
			node._use_touch = true)
	_play.call_deferred()


func expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + label)


func capture(tag: String) -> void:
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(tag + ".png"))


func start(level: StringName, difficulty := C.NORMAL) -> Run:
	# Controlled station tests operate on the battle clock after the opening shot.
	current_scene._arrivals_seen[level] = true
	current_scene._start_run(S.new(level, 9413, {}, difficulty))
	var run := current_scene.active_run as Run
	run._director.enabled = false
	run.combat.auto_cast = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	return run


func leave() -> void:
	current_scene._return_to_menu()
	await process_frame


func light(run: Run, index: int) -> void:
	run.objective.add_charge(run.objective.stations[index], run.objective.required_ticks())


func check_rewards() -> void:
	for level in MAPS:
		for difficulty in [C.NORMAL, C.HARD, C.NIGHTMARE, C.EASY]:
			var run := start(level, difficulty)
			var obj := run.objective
			var label := "%s / %s" % [level, difficulty]
			if difficulty == C.EASY:
				expect(run.encounter_rules.is_empty() and run.simple_mode and run.progression.equipped_spells() == [C.FIRE]
					and not run.progression.trees_enabled and run.beacon_ember == null and run.mine_lab == null
					and run.ferry_lab == null and run.surf_lab == null and run.city_lab == null, label + " isolated fireball")
				light(run, 0)
				expect(run.progression.experience == 0, "Easy reward unchanged")
				await leave()
				continue
			var heal: int = {C.NORMAL:24, C.HARD:18, C.NIGHTMARE:12}[difficulty]
			run.health.current_health = 9
			light(run, 0)
			light(run, 0)
			run._record_light(obj.stations[0])
			expect(run.health.current_health == 9 + heal and run.progression.experience == 1, label + " unique light")
			light(run, 1)
			if level != S.CITY:
				light(run, 2)
			expect(run.stats.beacon_rewards.xp == 2 and run.progression.experience == 2, label + " capped experience")
			expect(run.stats.beacon_rewards.healing == obj.lit_count * heal, label + " consistent healing")
			if level == S.CITY:
				expect(run.city_lab.recharge == {C.NORMAL:10, C.HARD:11, C.NIGHTMARE:12}[difficulty], "City cooldown")
			if level == S.SALT:
				expect(run.surf_lab.return_seconds == {C.NORMAL:4.0, C.HARD:3.5, C.NIGHTMARE:3.0}[difficulty], "Tide return time")
			if difficulty == C.NORMAL:
				await physics_frame
				await physics_frame
				expect(run.boss_spawned and run.outcome == Run.Outcome.ACTIVE, label + " requires a boss")
				if is_instance_valid(run.boss):
					run.combat._resolve_hit(run.boss, 50000)
				await physics_frame
				await process_frame
				expect(run.outcome == Run.Outcome.WON and run.map_settled and current_scene._profile.stamps.has(String(level)), label + " campaign stamp")
			await leave()


func check_mine() -> void:
	var run := start(S.MINE)
	var obj := run.objective
	expect(not run.progression.upgrade_stacks.has(run.MineArena.REFRACTION), "No free drill loadout")
	light(run, 0)
	run._player.position = Vector3.ZERO
	run.request_lamp_toggle()
	await physics_frame
	await physics_frame
	run._player.position = Vector3.LEFT * 3.55
	await physics_frame
	var saved := obj.charged_ticks
	expect(run.combat.elemental.cast(C.spell(C.FIRE)), "Firebolt aims at socket")
	for frame in 45:
		await physics_frame
	expect(run.mine_lab.record.hits == 2 and obj.stations[1].charged_ticks == saved + 72 and obj.stations[2].charged_ticks == 0, "Refraction awards junction only")
	expect(current_scene.Mastery.complete("mine", run.stats), "Single volley earns twin crystals")
	await capture("mine")
	run.request_lamp_toggle()
	await physics_frame
	run._player.position = obj.stations[2].position
	await physics_frame
	expect(obj.stations[2].charged_ticks == 0, "No bonus redirected by recall")
	await leave()


func check_ferry() -> void:
	var run := start(S.FERRY)
	light(run, 0)
	expect(not run.objective.stations[1].locked and run.ferry_lab._pad.visible, "Both side beacons remain available")
	run._player.position = run.ferry_lab.PAD
	for frame in 4:
		await physics_frame
	await capture("ferry")
	run._player.position.z += 0.75
	for frame in 105:
		await physics_frame
	expect(run.ferry_lab.record.break_tick > 0 and run.objective.stations[2].charged_ticks == 96, "Real shield hit earns 20%")
	expect(current_scene.Mastery.complete("ferry", run.stats), "Shield break counts towards ferry mastery")
	light(run, 1)
	light(run, 2)
	await physics_frame
	await physics_frame
	expect(run.boss_spawned and run.ferry.tower_cleared and run.outcome == Run.Outcome.ACTIVE, "Ferry still requires boss")
	await leave()


func check_salt() -> void:
	var run := start(S.SALT)
	var obj := run.objective
	var lab := run.surf_lab
	var north := obj.stations[1]
	run._player.position = north.position
	run.request_lamp_toggle()
	for frame in 20:
		await physics_frame
	run.elapsed_ticks = run.salt.start_tick + 11 * 60 - 1
	run._player.position = lab.CENTER
	for frame in 100:
		await physics_frame
	expect(lab.record.holds == 1 and north.submerged, "North uses actual lowland, not west index")
	await capture("salt")
	for frame in 145:
		await physics_frame
	var before := north.charged_ticks
	run._player.position = north.position
	await physics_frame
	expect(lab.record.returns == 1 and north.charged_ticks == before + 97, "Only original beacon gains 20% plus tick")
	run.elapsed_ticks = run.salt.start_tick + 41 * 60 - 1
	run._player.position = lab.CENTER
	for frame in 100:
		await physics_frame
	expect(lab.record.holds == 1 and not lab.rally_active(), "No repeated bonus for same basin")
	await leave()


func check_city() -> void:
	var run := start(S.CITY)
	await physics_frame
	await process_frame
	await capture("city")
	light(run, 1)
	light(run, 2)
	await physics_frame
	await physics_frame
	var hp := run.boss.health
	run._player.position = run.city_lab.centers[1]
	await physics_frame
	expect(run.boss.health == hp - 60 and run.city.remaining == [0,3], "Friendly tower and opposite supports")
	run._player.position = run.city_lab.centers[2]
	await physics_frame
	expect(run.health.protection_ticks == 180, "Workshop ward")
	expect(current_scene.Mastery.complete("city", run.stats), "Two distinct sigils count towards city mastery")
	await capture("battle")
	run.combat._resolve_hit(run.boss, 50000)
	await physics_frame
	await process_frame
	current_scene._open_retry()
	current_scene._confirm_retry()
	var retry := current_scene.active_run as Run
	expect(retry.run_seed == 9413 and retry.city_lab.record.allies.is_empty() and retry.stats.beacon_rewards.xp == 0, "Retry clears sigils and rewards")
	await leave()


func _play() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	await process_frame
	for level in [S.TRIAL,S.SALT_LAB,S.CITY_LAB,S.MINE_LAB,S.FERRY_LAB,S.ECHO_FIELD,S.PRACTICE]:
		expect(not S.new(level).campaign_encounters, "Exclude %s" % level)
	var setup := S.new(S.MINE)
	setup.expedition = {"stage":0}
	expect(not setup.campaign_encounters, "Expedition isolation")
	setup.expedition = {}
	setup.weekly_index = 0
	expect(not setup.campaign_encounters, "Weekly isolation")
	setup.weekly_index = -1
	setup.watch_mode = "elite"
	expect(not setup.campaign_encounters, "Watch isolation")
	expect(not S.new(S.SALT, 9413, {}, C.NORMAL, &"", S.REVERSE).campaign_encounters, "Contract isolation")
	await check_rewards()
	await check_mine()
	await check_ferry()
	await check_salt()
	await check_city()
	await process_frame
	# Let the audio thread release both City tracks after the rapid retry and exit.
	OS.delay_msec(200)
	print("Campaign encounters finished with ", failures, " failure(s).")
	quit(int(failures > 0))
