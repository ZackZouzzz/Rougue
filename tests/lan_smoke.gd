extends "res://tests/m4_3_smoke.gd"

const Heroes = preload("res://game/content/hero_catalog.gd")
const RunSetup = preload("res://game/run/run_setup.gd")
const Ferry = preload("res://game/world/ferry_arena.gd")
const Mine = preload("res://game/world/mine_arena.gd")
const Salt = preload("res://game/world/salt_arena.gd")

var _lan_role := OS.get_environment("ROUGUE_LAN_ROLE")
var _long_pause := OS.get_environment("ROUGUE_PAUSE_PROBE") == "1"
var _expected_peers := maxi(1, int(OS.get_environment("ROUGUE_LAN_PEERS")))
var _full := OS.get_environment("ROUGUE_LAN_FULL") == "1"
var _disconnect := OS.get_environment("ROUGUE_LAN_DROP") == "1"
var _ferry := OS.get_environment("ROUGUE_LAN_FERRY") == "1"
var _mine := OS.get_environment("ROUGUE_LAN_MINE") == "1"
var _salt := OS.get_environment("ROUGUE_LAN_SALT") == "1"
var _city := OS.get_environment("ROUGUE_LAN_CITY") == "1"
var _rechallenge := OS.get_environment("ROUGUE_LAN_RETRY") == "1"
var _thunder := OS.get_environment("ROUGUE_LAN_THUNDER") == "1"
var _difficulty_check := OS.get_environment("ROUGUE_LAN_DIFFICULTY") == "1"
var _cards_check := OS.get_environment("ROUGUE_LAN_CARDS") == "1"
var _station_count := 1


func _verify() -> void:
	_station_count = 3 if _full else 1
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	app.lan._open()
	var success := false
	if OS.get_environment("ROUGUE_LAN_CHARMS") == "1":
		success = await _charms(app, _lan_role == "host")
	elif OS.get_environment("ROUGUE_LAN_TOWER") == "1":
		success = await _tower(app, _lan_role == "host")
	elif _cards_check:
		success = await _host_cards(app) if _lan_role == "host" else await _guest_cards(app)
	elif _difficulty_check:
		success = await _host_difficulty(app) if _lan_role == "host" else await _guest_difficulty(app)
	elif _city:
		success = await _host_city(app) if _lan_role == "host" else await _guest_city(app)
	elif _salt:
		success = await _host_salt(app) if _lan_role == "host" else await _guest_salt(app)
	elif _mine:
		success = await _host_mine(app) if _lan_role == "host" else await _guest_mine(app)
	elif _lan_role == "host":
		success = await _host_ferry(app) if _ferry else await _host_session(app)
	else:
		success = await _guest_ferry(app) if _ferry else await _guest_session(app)
	print("LAN %s finished with %d failure(s)." % [_lan_role, _failures])
	app.lan.leave()
	quit(0 if success and _failures == 0 else 1)


func _charms(app: Node, host: bool) -> bool:
	app.lan._charm_menu.item_selected.emit(1 if host else 2)
	if host:
		app.lan._host("127.0.0.1")
		if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
			return _check(false, "Join Wasteland gear test")
		app.lan.start_match(RunSetup.WASTELAND)
	else:
		_join_as_nightwatch(app)
		if not await _until(func() -> bool: return app.active_run != null):
			return _check(false, "Receive Wasteland")
	var run := app.active_run as Run
	var original := run.run_seed
	_check(run.health.charm.id == (&"copper" if host else &"return_knot"), "Each player owns one charm")
	if host:
		run._director.enabled = false
		run.request_lamp_toggle()
		if not await _until(func() -> bool: return run.health.charm.ready):
			return _check(false, "Copper arms in host field")
		for member in run.party.members.values():
			member.health.take_damage(12)
			_check(member.health.current_health == member.health.max_health - (4 if member.health == run.health else 12),
				"Copper does not protect teammates")
		app._set_view(app.View.PAUSED)
		await create_timer(5.6 if _long_pause else 0.45, true).timeout
		_check(run.health.charm.cooldown == 480, "Host charm cooldown frozen")
		app._resume()
		run._finish(Run.Outcome.DEFEATED)
	else:
		if not await _until(func() -> bool: return paused and run.health.hits_taken == 1):
			return _check(false, "Guest health snapshot")
		await create_timer(5.1 if _long_pause else 0.15, true).timeout
		_check(paused and run.health.charm.uses == 0 and run.health.current_health == run.health.max_health - 12,
			"Guest has its own charm state")
		if not await _until(func() -> bool: return run.outcome == Run.Outcome.DEFEATED):
			return _check(false, "Receive Wasteland result")
	app._open_retry()
	app.retry_charm.item_selected.emit(2 if host else 1)
	app._confirm_retry()
	if not await _until(func() -> bool: return app.active_run != null and app.active_run != run):
		return _check(false, "Everyone chose another charm")
	var retry := app.active_run as Run
	_check(retry.run_seed == original and retry.health.charm.id == (&"return_knot" if host else &"copper")
		and retry.health.charm.cooldown == 0, "New personal charm on the same seed")
	await create_timer(0.6 if host else 0.3).timeout
	return true


func _tower(app: Node, host: bool) -> bool:
	if host:
		app.lan._host("127.0.0.1")
		if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
			return _check(false, "Join tower test")
		app.lan.start_match(RunSetup.FERRY)
	else:
		_join_as_nightwatch(app)
		if not await _until(func() -> bool: return app.active_run != null):
			return _check(false, "Join bridge fight")
	var run := app.active_run as Run
	var beam := run.ferry.beam
	if host:
		run._director.enabled = false
		for member in run.party.members.values():
			member.actor.position = run.objective.stations[Ferry.TERMINAL].position
		run.objective.stations[Ferry.BRIDGE].lit = true
		run.objective.stations[Ferry.TERMINAL].lit = true
		run.ferry.sync_objective()
		await create_timer(0.35).timeout
		if not await _until(func() -> bool: return beam.remaining > 0):
			return _check(false, "Warning starts")
		app._set_view(app.View.PAUSED)
	elif not await _until(func() -> bool: return paused and beam.remaining > 0):
		return _check(false, "Guest receives warning")
	var frozen := beam.remaining
	var target := beam.end
	await create_timer((5.6 if host else 5.1) if _long_pause else (0.5 if host else 0.15), true).timeout
	_check(paused and beam.visible and frozen == beam.remaining and beam.end == target and run.ferry.bridge_open
		and not run.ferry.tower_cleared, "Same paused route, lane and deadline")
	if host:
		app._resume()
	if not await _until(func() -> bool: return beam.shots == 1):
		return _check(false, "Receive tower strike")
	await create_timer(0.4 if host else 0.15).timeout
	return _check(beam.shots == 1, "One authoritative strike")


func _host_cards(app: Node) -> bool:
	app._profile.unlock_hero(Heroes.THUNDERCALLER)
	app.menu_loadout.show_choices(app._profile, Heroes.THUNDERCALLER, &"")
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "Ice guests joined the lightning host")
	app.lan.start_match(RunSetup.MINE)
	var run := app.active_run as Run
	run._director.enabled = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	run.objective.charge_seconds = 0.3
	run._player.position = run.objective.stations[Mine.GALLERY].position
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return run.objective.lit_count == 1):
		return _check(false, "Gallery lit")
	_check(run.progression.upgrade_stacks.has(Mine.LIGHT) and not run.progression.upgrade_stacks.has(Mine.REFRACTION),
		"Lightning host gets the lantern reward in a mixed party")
	for member in run.party.members.values():
		member.progress.set_run_seed(8042)
		if member.progress != run.progression:
			member.health.current_health = 0
	run.progression.grant_experience(8)
	if not await _until(func() -> bool: return app._shown_offer > 0):
		return _check(false, "Mixed party offer opened")
	var original: int = app._shown_offer
	var starting_xp := run.progression.experience
	print("Mixed party first offer XP %d, options %s" % [starting_xp, run.progression.offer_options])
	_check(run.progression.offer_options.has(&"upg_resonance"), "Downed but revivable ice teammate enables reactions")
	if not await _until(func() -> bool: return run.party.members.size() == 1 and app._shown_offer > original):
		return _check(false, "Host sees the refreshed offer after losing the last ice teammate")
	_check(paused and starting_xp >= 8 and run.progression.experience == starting_xp and not run.choose_upgrade(original, &"upg_resonance")
		and run.progression.offer_options.all(func(id): return id in [Mine.LIGHT, Mine.NOVA, &"upg_multicast"]),
		"Disconnect keeps XP, rejects the old ID and replaces reaction-only choices")
	app._choose_upgrade(0)
	_check(paused and app._shown_offer > original + 1, "Overflow opens a separate round")
	app._choose_upgrade(0)
	return _check(not paused and run.progression.level == 3 and run.progression.experience == starting_xp - 8,
		"Host resumes after two valid picks")


func _guest_cards(app: Node) -> bool:
	app.menu_loadout.show_choices(app._profile, Heroes.NIGHTWATCH, &"")
	app.lan._address.text = "127.0.0.1"
	app.lan._join()
	if not await _until(func() -> bool: return app._shown_offer > 0):
		return _check(false, "Guest sees its ice offer")
	var run := app.active_run as Run
	_check(run.progression.upgrade_stacks.has(Mine.REFRACTION) and not run.progression.upgrade_stacks.has(Mine.LIGHT)
		and run.progression.offer_options.has(&"upg_resonance"), "Ice guest gets personal refraction and team reactions")
	await create_timer(0.35, true).timeout
	return true


func _host_city(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "City peers reached lobby")
	app.lan._start_city.pressed.emit()
	var run := app.active_run as Run
	var obj := run.objective
	run._director.enabled = false
	obj.guards_requested.disconnect(run._director.add_station_guards)
	obj.charge_seconds = 0.95
	for index in [0, 3, 1]:
		run._player.position = obj.stations[index].position
		run.request_lamp_toggle()
		if index == 3:
			await create_timer(0.44).timeout
			_check(run.city.preview() == [1, 2], "First tentative route")
		elif not await _until(func() -> bool: return obj.stations[index].lit):
			return _check(false, "City beacon lit")
		if index != 1:
			run.request_lamp_toggle()
			if not await _until(func() -> bool: return obj.carrying):
				return _check(false, "Recall shared lamp")
			await create_timer(0.25).timeout
	_check(run.city.remaining == [2, 3] and run.boss_spawned, "Host locked changed route")
	run.boss.health = 20000
	run.boss.max_health = 20000
	if not await _until(func() -> bool: return run.boss.armored):
		return _check(false, "Armor starts")
	app._set_view(app.View.PAUSED)
	var frozen := run.city.battle.elapsed
	var tick := run.elapsed_ticks
	await create_timer(5.6 if _long_pause else 0.45, true).timeout
	_check(paused and run.boss.armored and run.elapsed_ticks == tick and run.city.battle.elapsed == frozen,
		"Host holds the armored boss and battle clock")
	app._resume()
	run.combat._resolve_hit(run.boss, 50000)
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "City victory")
	await create_timer(0.55, true).timeout
	app._restart_run()
	await create_timer(0.6, true).timeout
	return _check(app.active_run.city.remaining.size() == 4, "Host reopens all districts")


func _guest_city(app: Node) -> bool:
	_join_as_nightwatch(app)
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Join city")
	var run := app.active_run as Run
	if not _check(run.is_replica and run.city != null, "Correct city replica"):
		return false
	for pair in [[1, 2], [2, 3]]:
		if not await _until(func() -> bool: return run.city.preview() == pair):
			return _check(false, "Host preview arrives")
		_check(not run.boss_spawned and run.objective.lit_count == 1, "Preview %s is reversible" % [pair])
	if not await _until(func() -> bool: return run.boss_spawned and paused and run.boss.armored):
		return _check(false, "Receive paused workshop shield")
	var frozen := run.city.battle.elapsed
	await create_timer(5.1 if _long_pause else 0.16, true).timeout
	_check(run.city.remaining == [2, 3] and run.objective.stations[3].locked and run.city.battle.elapsed == frozen,
		"Guests share both active districts, the frozen warning and the closed inn")
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Receive city victory")
	return _check(await _until(func() -> bool:
		return (app.active_run != null and app.active_run != run and app.active_run.city.remaining.size() == 4
			and not app.active_run.boss_spawned)), "No leftover support on guest restart")


func _host_salt(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "Salt guests joined")
	app.lan._start_salt.pressed.emit()
	var run := app.active_run as Run
	run._director.enabled = false
	var obj := run.objective
	obj.guards_requested.disconnect(run._director.add_station_guards)
	var north := obj.stations[Salt.NORTH]
	for member in run.party.members.values():
		member.actor.position = north.position
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return north.charged_ticks >= 24):
		return _check(false, "Start north lamp")
	# Skip only the remaining calm time. Let the network carry real warning and flood ticks.
	run.elapsed_ticks = run.salt.start_tick + 8 * Engine.physics_ticks_per_second
	run._player.position = Vector3.ZERO
	await create_timer(0.4).timeout
	app._set_view(app.View.PAUSED)
	await create_timer(0.45, true).timeout
	app._resume()
	run.progression.grant_experience(run.progression.experience_needed())
	if not await _until(func() -> bool: return app._shown_offer > 0):
		return _check(false, "Host opens the team upgrade during warning")
	var frozen := run.salt.ticks_left
	await create_timer(5.6 if _long_pause else 0.35, true).timeout
	_check(run.salt.ticks_left == frozen, "Team selection freezes the warning on the host")
	app._choose_upgrade(0)
	if not await _until(func() -> bool: return north.submerged):
		return _check(false, "Host sees flood")
	var held := north.charged_ticks
	if not await _until(func() -> bool: return not north.submerged):
		return _check(false, "Host sees ebb")
	for member in run.party.members.values():
		var damage := 0 if member.actor == run._player else 24
		_check(member.health.current_health == member.health.max_health - damage, "Only lowland guests take four pulses")
	_check(north.charged_ticks > held and obj.charging, "Guests resume the shared lamp")
	north.charged_ticks = obj.required_ticks() - 15
	if not await _until(func() -> bool: return north.lit):
		return _check(false, "Shared lamp lights")
	await create_timer(0.6).timeout
	return true


func _guest_salt(app: Node) -> bool:
	_join_as_nightwatch(app)
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Guest starts salt")
	var run := app.active_run as Run
	if not _check(run.is_replica and run.salt != null, "Guest loads salt replica"):
		return false
	var north := run.objective.stations[Salt.NORTH]
	if not await _until(func() -> bool: return paused and run.salt.phase == Salt.Phase.WARNING):
		return _check(false, "Guest receives paused warning")
	var frozen := run.salt.ticks_left
	await create_timer(0.15, true).timeout
	_check(run.salt.ticks_left == frozen and run.salt.side == Salt.NORTH, "Replica freezes the north warning")
	if not await _until(func() -> bool: return app._shown_offer > 0):
		return _check(false, "Guest sees a team upgrade")
	frozen = run.salt.ticks_left
	await create_timer(5.1 if _long_pause else 0.15, true).timeout
	_check(run.salt.ticks_left == frozen and paused, "Guest card selection holds the same clock")
	app._choose_upgrade(0)
	var hz := Engine.physics_ticks_per_second
	if not await _until(func() -> bool: return north.submerged):
		return _check(false, "Guest sees flood")
	var held := north.charged_ticks
	for pulse in range(1, 5):
		if not await _until(func() -> bool: return run.salt.ticks_left <= (5 - pulse) * hz):
			return _check(false, "Guest sees pulse")
		_check(run.health.current_health == run.health.max_health - 6 * pulse
			and north.charged_ticks == held and not run.objective.charging
			and run.salt.ticks_left == run.salt.start_tick + 15 * hz - run.elapsed_ticks,
			"Guest HP, paused charge and host clock agree at pulse %d" % pulse)
	return _check(await _until(func() -> bool: return north.lit and not north.submerged and run.salt.side == Salt.SOUTH),
		"The guest sees the lamp light after ebb")


func _host_mine(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "Mine guests joined the lobby")
	seed(8042)
	app.lan._start_mine.pressed.emit()
	var run := app.active_run as Run
	if not _check(run.mine != null and run.level_id == RunSetup.MINE and run.enemy_count() == 3
			and not run.setup.lone_lamp and run.combat.elemental.frost_rule.is_empty(),
		"The LAN map button starts the mine with one authored gallery pack"):
		return false
	run._director.enabled = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	run.objective.charge_seconds = 0.5
	for member in run.party.members.values():
		member.health.protection_ticks = 999999
	await create_timer(0.25).timeout
	for enemy in run._director.get_children():
		enemy.queue_free()
	# Hold both windups against the gallery wall for several snapshots.
	var charger := run._director.add_enemy(BattleConfig.CHARGER, Vector3(-5, 0, 0))
	var shooter := run._director.add_enemy(BattleConfig.SHOOTER, Vector3(-4, 0, 0))
	for target in [charger, shooter]:
		target.max_health = 10000
		target.health = target.max_health
		target.knockback_resist = 1.0
	charger._begin_warning(Vector3.FORWARD)
	shooter._cooldown = 0.0
	shooter.chase(Vector3(-4, 0, 3), 0.0)
	await create_timer(0.40).timeout
	charger.queue_free()
	shooter.queue_free()
	for station in run.objective.stations:
		run._player.position = station.position
		run.request_lamp_toggle()
		if not await _until(func() -> bool: return station.lit):
			return _check(false, "The shared lamp charges %s" % station.display_name)
		if station == run.objective.stations[Mine.GALLERY]:
			_check(run.party.members.values().all(func(member) -> bool:
				return member.progress.upgrade_stacks.get(Mine.REFRACTION) == 1 and member.progress.level == 1),
				"Each player gains the same free refraction tier without gaining a level")
		if station != run.objective.stations[Mine.TERMINAL]:
			run.request_lamp_toggle()
			if not await _until(func() -> bool: return run.objective.carrying):
				return _check(false, "The shared lamp can be moved after charging")
	if not await _until(func() -> bool: return run.boss_spawned):
		return _check(false, "Mine host spawns the boss after all lamps")
	await create_timer(0.3).timeout
	run.combat._resolve_hit(run.boss, run.boss.health)
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Mine host wins after defeating the boss")
	await create_timer(0.7, true).timeout
	return true


func _guest_mine(app: Node) -> bool:
	_join_as_nightwatch(app)
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Guest joins the mine")
	var run := app.active_run as Run
	_check(run.is_replica and run.level_id == RunSetup.MINE and run.mine != null
		and not run.setup.lone_lamp and run.combat.elemental.frost_rule.is_empty()
		and run.objective.stations[Mine.JUNCTION].display_name == "岔路灯" and run._player.hero_id == Heroes.NIGHTWATCH,
		"The guest creates the correct graybox, lamps and roster")
	_check(await _until(func() -> bool:
		var lanes := 0
		for enemy in run._director.get_children():
			if enemy is Charger and is_equal_approx(enemy.visible_warning_length(), 1.4):
				lanes += 1
			if enemy is RangedEnemy and is_equal_approx(enemy.aim_length(), 1.4):
				lanes += 1
		return lanes == 2), "Both host warning lengths end at the gallery wall on the guest")
	if not await _until(func() -> bool: return run.progression.upgrade_stacks.get(Mine.REFRACTION, 0) == 1):
		return _check(false, "Guest receives the host-awarded refraction tier")
	if not await _until(func() -> bool: return run.boss_spawned):
		return _check(false, "Guest sees the boss summoned after the third lamp")
	return _check(await _until(func() -> bool: return run.outcome == Run.Outcome.WON),
		"Guest receives the mine victory")


func _host_difficulty(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "The difficulty test guests reached the lobby")
	var picker: OptionButton = app.lan._difficulty_menu
	_check(picker.visible and picker.get_selected_metadata() == BattleConfig.NORMAL
		and picker.get_item_metadata(0) == BattleConfig.EASY, "The host uses its own lobby difficulty picker")
	picker.select(0)
	picker.item_selected.emit(0)
	app.lan.start_match(RunSetup.TRIAL)
	var run := app.active_run as Run
	var seed_value := run.run_seed
	_check(run.setup.difficulty_id == BattleConfig.EASY and run.party.members.size() == _expected_peers + 1
		and run.party.members.values().all(func(member) -> bool:
			return member.actor.hero_id == Heroes.LAMPLIGHTER and member.progress.equipped_spells() == [BattleConfig.FIRE]),
		"The host's Easy setting applies to everyone, including guests who requested a different hero")
	await create_timer(0.45).timeout
	run._finish(Run.Outcome.DEFEATED)
	app._open_retry()
	app._confirm_retry()
	if not await _until(func() -> bool: return app.active_run != null and app.active_run != run):
		return _check(false, "The host starts an Easy retry after all peers confirm")
	var retry := app.active_run as Run
	_check(retry.setup.difficulty_id == BattleConfig.EASY and retry.setup.is_rechallenge
		and retry.run_seed == seed_value, "The host's Easy retry preserves the seed and difficulty")
	await create_timer(0.8).timeout
	return true


func _guest_difficulty(app: Node) -> bool:
	app.select_difficulty(BattleConfig.NIGHTMARE)
	_join_as_nightwatch(app)
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "The guest entered the host's Easy match")
	var run := app.active_run as Run
	var seed_value := run.run_seed
	_check(run.setup.difficulty_id == BattleConfig.EASY and app.selected_difficulty() == BattleConfig.NIGHTMARE
		and run._player.hero_id == Heroes.LAMPLIGHTER and run.progression.equipped_spells() == [BattleConfig.FIRE],
		"The lobby uses the host's Easy rules and retains the guest's local preference")
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.DEFEATED):
		return _check(false, "The guest got the result for the Easy round")
	app._open_retry()
	_check(not app.retry_loadout.visible, "The guest's Easy retry keeps Fire Bolt fixed")
	app._confirm_retry()
	if not await _until(func() -> bool: return app.active_run != null and app.active_run != run):
		return _check(false, "The guest received the Easy retry")
	var retry := app.active_run as Run
	_check(retry.setup.difficulty_id == BattleConfig.EASY and retry.setup.is_rechallenge
		and retry.run_seed == seed_value and retry.progression.equipped_spells() == [BattleConfig.FIRE],
		"The guest sees the same seed, simple loadout and difficulty after retry")
	return _check(await _until(func() -> bool: return app.active_run == null), "The host can close the Easy match")


func _host_session(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "All guests connected")
	seed(4204)
	app.lan.start_match(RunSetup.WASTELAND if _full else RunSetup.TRIAL)
	var run := app.active_run as Run
	run.request_lamp_toggle()
	var transport: ENetConnection = app.lan._network.get_host()
	transport.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	var started := Time.get_ticks_usec()
	var frame_gaps: Array[int] = []
	var previous := [started]
	var sample := func() -> void:
		var now := Time.get_ticks_usec()
		frame_gaps.append(now - previous[0])
		previous[0] = now
	process_frame.connect(sample)
	_check(run.party.members.size() == _expected_peers + 1, "Host has every player's authoritative actor")
	var guest_ids := run.party.members.keys()
	guest_ids.erase(1)
	_check(guest_ids.all(func(id: int) -> bool:
		var member := run.party.members[id]
		return (member.actor.hero_id == Heroes.NIGHTWATCH
			and member.progress.equipped_spells() == [BattleConfig.ICE, BattleConfig.VOLT])),
		"Host spawns each guest as Nightwatch with Frost Needle and Chain Lightning")
	if not await _until(func() -> bool:
			return guest_ids.all(func(id: int) -> bool: return run.party.members[id].actor.position.x > 3.3)):
		return _check(false, "Guests crossed the ring using ENet movement")
	_check(run._player.boost_ready_tick == 0 and guest_ids.all(func(id: int) -> bool:
		return run.party.members[id].actor.boost_ready_tick > 0),
		"Only the guests who crossed get an authoritative speed boost")
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return run.objective.carrying):
		return _check(false, "Host retrieves the lamp after the crossing test")
	await create_timer(0.32).timeout
	var guest := run.party.members[guest_ids[0]]
	run.health.current_health = 0
	run._player.position = guest.actor.position
	var anchor: Vector3 = guest.actor.position
	for id in guest_ids:
		run.party.members[id].actor.position = anchor
	if not await _until(func() -> bool: return run.health.current_health > 0):
		return _check(false, "Nearby guest revived downed host")
	_check(run.health.current_health == 50, "Nearby guest revived downed host at half health")
	_check(not run.objective.carrying, "Downed lamp carrier dropped the lamp")
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return run.objective.carrying):
		return _check(false, "Revived host recovered the lamp")

	run.progression.drop_experience(run._player.position, 3)
	if not await _until(func() -> bool: return run.progression.offer_id > 0):
		return _check(false, "Shared experience opened an offer")
	_check(run.party.members.values().all(func(member) -> bool: return member.progress.experience == 3),
		"One shared pickup credits three experience to each member once")
	var distinct_offers := {}
	for member in run.party.members.values():
		distinct_offers[str(member.progress.offer_options)] = true
	_check(distinct_offers.size() >= 2, "Party receives individual upgrade options")
	app._choose_upgrade(0)
	if not await _until(func() -> bool: return not paused and not run.party.waiting_for_choices()):
		return _check(false, "All peers chose and resumed")
	_check(run.party.members.values().all(func(member) -> bool: return member.progress.level == 2),
		"Shared level advances after the party chooses")
	if _disconnect:
		await create_timer(0.45).timeout
		run.progression.drop_experience(run._player.position, 5)
		if not await _until(func() -> bool: return run.progression.offer_id > 0):
			return _check(false, "Second offer opened")
		app._choose_upgrade(0)
		if not await _until(func() -> bool: return run.party.members.size() == 1 and not paused):
			return _check(false, "Host resumed after guest left while choosing")
		_check(run.progression.level == 3, "Host kept progression after disconnect")
		guest_ids.clear()

	run.objective.charge_seconds = 0.25
	for station in run.objective.stations:
		if not run.objective.carrying:
			run.request_lamp_toggle()
			if not await _until(func() -> bool: return run.objective.carrying):
				return _check(false, "Host recovered the lamp between stations")
		run._player.position = station.position
		for id in guest_ids:
			run.party.members[id].actor.position = station.position + Vector3(0.28, 0.0, 0.0)
		run.request_lamp_toggle()
		if not await _until(func() -> bool: return station.lit):
			return _check(false, "Host lights the shared station")
		_check(run.combat.feedback_events.filter(func(event: Array) -> bool: return event[7] == "阵灯推波").size() == 1,
			"Host shows one Lamplighter wave for the station")
	if _full:
		_check(run.boss_spawned and is_instance_valid(run.boss), "Third station summons the shared boss")
		var director := run.get_node(^"Enemies") as SpawnDirector
		var moth := director.add_enemy(BattleConfig.BOMBER, Vector3(11.7, 0, 6.6))
		moth._arm()
		var elite := director.add_enemy(BattleConfig.ELITE, Vector3(-11.6, 0, 6.5))
		run.combat._resolve_hit(elite, elite.health)
		run.boss.health = 424
		await create_timer(0.36).timeout
		_check(run.boss.get("enraged"), "The host applies the boss phase transition")
		run.combat._resolve_hit(run.boss, run.boss.health)
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Host reached victory")
	_check(run.objective.lit_count == _station_count and paused, "Host reaches victory after the expected objective")
	await create_timer(0.65).timeout
	process_frame.disconnect(sample)
	frame_gaps.sort()
	var seconds := (Time.get_ticks_usec() - started) / 1000000.0
	var sent := transport.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	print("Host transport | %.2f KiB/s | %.2f ms headless frame p95 | %.2f seconds" % [
		sent / seconds / 1024.0, frame_gaps[ceili(frame_gaps.size() * 0.95) - 1] / 1000.0, seconds])
	return true


func _join_as_nightwatch(app: Node) -> void:
	app.menu_loadout.hero_menu.select(app._profile.unlocked_heroes.find(Heroes.NIGHTWATCH))
	app.menu_loadout.hero_menu.item_selected.emit(app.menu_loadout.hero_menu.selected)
	app.menu_loadout.secondary_spell_menu.select(app.menu_loadout.secondary_ids.find(BattleConfig.VOLT))
	var address := OS.get_environment("ROUGUE_LAN_ADDRESS")
	app.lan._address.text = address if not address.is_empty() else "127.0.0.1"
	app.lan._join()


func _guest_session(app: Node) -> bool:
	_join_as_nightwatch(app)
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Guest entered host match")
	var run := app.active_run as Run
	if not await _until(func() -> bool: return app.lan._snapshot._players.has(RunSetup.HOST_ID)):
		return _check(false, "Guest received the authoritative roster")
	_check(run.setup.level_id == (RunSetup.WASTELAND if _full else RunSetup.TRIAL) and run.setup.seed == run.run_seed
		and run._player.hero_id == Heroes.NIGHTWATCH
		and run.progression.equipped_spells() == [BattleConfig.ICE, BattleConfig.VOLT]
		and app.lan._snapshot._players[RunSetup.HOST_ID].hero_id == Heroes.LAMPLIGHTER,
		"Guest sees the shared level, seed, hero roster and opening spells")
	_send_key(KEY_D, true)
	Input.flush_buffered_events()
	if not await _until(func() -> bool: return run._player.position.x > 3.35):
		return _check(false, "Guest sees authoritative movement through the lamp boundary")
	_send_key(KEY_D, false)
	Input.flush_buffered_events()
	_check(run._player.boost_until_tick > run.elapsed_ticks and run._player.get_node("BoostGlow").visible,
		"Guest receives the active boost and its world feedback")
	if not await _until(func() -> bool: return app._shown_offer > 0):
		return _check(false, "Guest received its upgrade offer")
	var first_offer: int = app._shown_offer
	app._choose_upgrade(1)
	if _disconnect:
		if not await _until(func() -> bool: return app._shown_offer > first_offer):
			return _check(false, "Guest can leave during its second offer")
		return true
	if _full and not await _until(func() -> bool: return _ecology_synced(run)):
		return _check(false, "Guest received the enraged boss, moth warning, and elite relic")
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Guest received the final result")
	_check(run.objective.lit_count == _station_count and run.progression.level == 2 and paused,
		"Guest agrees on objective state, level and victory")
	if _full:
		_check(run.boss_spawned, "Guest saw the shared boss enter the map")
	return _check(await _until(func() -> bool: return app.active_run == null and app.main_menu.visible),
		"Room closure returns guest to the main menu")


func _host_ferry(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "All guests entered the Ferry lobby")
	seed(4204)
	app.lan.start_match(RunSetup.FERRY)
	var run := app.active_run as Run
	run._director.enabled = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	run.objective.charge_seconds = 0.4
	await create_timer(0.55).timeout
	for station in run.objective.stations:
		run._player.position = station.position
		run.request_lamp_toggle()
		if not await _until(func() -> bool: return station.lit):
			return _check(false, "Host lights " + station.display_name)
		if station == run.objective.stations[Ferry.BRIDGE]:
			run._player.position = Vector3(-1.1, 0, Ferry.BRIDGE_Z)
			if not await _until(func() -> bool: return run.ferry._bridge_encounter_released and not run.ferry.bridge_shield.active):
				return _check(false, "Host's bridge encounter broke the shield through a charge")
		if station != run.objective.stations[Ferry.TERMINAL]:
			await create_timer(0.25).timeout
			run.request_lamp_toggle()
			if not await _until(func() -> bool: return run.objective.carrying):
				return _check(false, "Host retrieves lantern between branches")
	_check(run.boss_spawned and run.ferry.bridge_open and run.ferry.tower_cleared,
		"Ferry host opens both branches and summons the boss")
	await create_timer(0.35).timeout
	run.combat._resolve_hit(run.boss, run.boss.health)
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Ferry host wins after the Gatekeeper dies")
	if _rechallenge:
		var seed_value := run.run_seed
		_confirm_retry(app, Heroes.NIGHTWATCH, BattleConfig.FIRE)
		await create_timer(0.25).timeout
		_check(app.active_run == run and app._retry_waiting and paused,
			"Host waits for the guest instead of immediately replacing the finished world")
		if not await _until(func() -> bool: return app.active_run != null and app.active_run != run):
			return _check(false, "Host opens a new round after everyone confirms")
		var replay := app.active_run as Run
		_check(replay.run_seed == seed_value and replay.setup.level_id == RunSetup.FERRY and replay.setup.is_rechallenge
			and replay._player.hero_id == Heroes.NIGHTWATCH
			and replay.progression.equipped_spells() == [BattleConfig.ICE, BattleConfig.FIRE]
			and not replay.ferry.bridge_open and not replay.ferry.tower_cleared and replay.ferry.bridge_shield.active,
			"Host reapplies the same scene and seed with its new loadout and fresh terrain")
		if _disconnect:
			_check(replay.party.members.size() == 1, "A guest leaving during readiness no longer blocks the host")
		else:
			var guest_hero := Heroes.THUNDERCALLER if _thunder else Heroes.LAMPLIGHTER
			var guest_spell := BattleConfig.VOLT if _thunder else BattleConfig.FIRE
			for id in replay.party.members:
				if id != RunSetup.HOST_ID:
					_check(replay.party.members[id].actor.hero_id == guest_hero
						and replay.party.members[id].progress.equipped_spells() == [guest_spell, BattleConfig.WIND],
						"Host applies the guest's independently changed opening equipment")
			if _thunder and not await _host_relay_fixture(replay):
				return false
	await create_timer(0.5).timeout
	return true


func _guest_ferry(app: Node) -> bool:
	_join_as_nightwatch(app)
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Guest received the Ferry level")
	var run := app.active_run as Run
	_check(run.ferry != null and run.setup.level_id == RunSetup.FERRY and run._player.hero_id == Heroes.NIGHTWATCH
		and run.objective.stations[Ferry.TERMINAL].locked, "Guest starts on Ferry with a locked terminal and its own hero")
	if not await _until(func() -> bool: return run.ferry.bridge_open):
		return _check(false, "Guest received bridge state")
	_check(run.ferry._deck.visible and run.ferry._bridge_gate.collision_layer == 0 and not run.ferry.tower_cleared
		and not run.objective.stations[Ferry.TERMINAL].locked and run.ferry.bridge_shield.active,
		"Guest bridge mesh, terminal unlock and intact shield agree")
	if not await _until(func() -> bool: return not run.ferry.bridge_shield.active):
		return _check(false, "Guest receives the shield break")
	_check(not run.ferry.bridge_shield.visible and run.ferry.bridge_shield.collision_layer == 0,
		"Guest removes the broken shield mesh and collider")
	if not await _until(func() -> bool: return run.ferry.tower_cleared and run.boss_spawned):
		return _check(false, "Guest received both branch states and the boss")
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Guest received the Ferry victory screen")
	if _rechallenge:
		var seed_value := run.run_seed
		await create_timer(0.8).timeout
		if _disconnect:
			return true
		var next_hero := Heroes.THUNDERCALLER if _thunder else Heroes.LAMPLIGHTER
		var next_spell := BattleConfig.VOLT if _thunder else BattleConfig.FIRE
		if not _check(next_hero in app._profile.unlocked_heroes, "The guest can select its next hero after settlement"):
			return false
		_confirm_retry(app, next_hero, BattleConfig.WIND)
		if not await _until(func() -> bool: return app.active_run != null and app.active_run != run):
			return _check(false, "Guest received the same-seed next round")
		var replay := app.active_run as Run
		_check(replay.run_seed == seed_value and replay.setup.is_rechallenge and replay.setup.level_id == RunSetup.FERRY
			and replay._player.hero_id == next_hero
			and replay.progression.equipped_spells() == [next_spell, BattleConfig.WIND],
			"Guest receives its new hero and spell while keeping the shared level and seed")
		if _thunder and not await _until(func() -> bool:
			return replay.get_node("Enemies").get_children().any(func(enemy: Chaser) -> bool:
				return enemy.position.x > 2.95 and enemy.health < enemy.max_health and enemy.config_id == BattleConfig.CHASER)):
			return _check(false, "The guest sees damage on the far side of the relay")
	return _check(await _until(func() -> bool: return app.active_run == null), "Guest leaves after the Ferry host closes")


func _host_relay_fixture(run: Run) -> bool:
	var director := run.get_node("Enemies") as SpawnDirector
	director.enabled = false
	for enemy in director.get_children():
		enemy.queue_free()
	await process_frame
	run._player.position = Vector3(-7.8, 0, -3.8)
	run.objective.carrying = false
	run.objective.lamp.position = Vector3(0, 0, Ferry.FORD_Z)
	var remote_id := 0
	for id in run.party.members:
		if id != RunSetup.HOST_ID:
			remote_id = id
			break
	var guest := run.party.members[remote_id]
	guest.actor.position = Vector3(-6.2, 0, Ferry.FORD_Z)
	for x in [-3.75, 3.2]:
		var dummy := director.add_chaser(Vector3(x, 0, Ferry.FORD_Z))
		dummy.move_speed = 0.0
		dummy.max_health = 100
		dummy.health = 100
	return _check(await _until(func() -> bool:
		return (guest.combat.feedback_events.any(func(event: Array) -> bool: return event[7] == "灯芯中继")
			and run.combat.feedback_events.all(func(event: Array) -> bool: return event[7] != "灯芯中继"))),
		"The remote Thundercaller auto-casts a relay through the shared lamp on the host")


func _confirm_retry(app: Node, hero: StringName, secondary: StringName) -> void:
	app._open_retry()
	var picker = app.retry_loadout
	var index: int = app._profile.unlocked_heroes.find(hero)
	picker.hero_menu.select(index)
	picker.hero_menu.item_selected.emit(index)
	picker.secondary_spell_menu.select(picker.secondary_ids.find(secondary))
	app._confirm_retry()


func _ecology_synced(run: Run) -> bool:
	if not is_instance_valid(run.boss) or not bool(run.boss.get("enraged")):
		return false
	var actors := run.get_node("Enemies").get_children()
	var warning: bool = actors.any(func(actor: Chaser) -> bool:
		return actor.config_id == BattleConfig.BOMBER and actor.get_node(^"ExplosionWarning").visible)
	var relic := run.progression.get_children().any(func(drop: Node) -> bool: return drop.relic)
	return warning and relic


func _until(predicate: Callable, seconds: float = 9.0) -> bool:
	var until := Time.get_ticks_msec() + int(1000 * seconds)
	while not predicate.call() and Time.get_ticks_msec() < until:
		await process_frame
	return predicate.call()
