extends "res://tests/lan_smoke.gd"
## Launch one ROUGUE_LAN_ROLE=host and 1 or 3 guests. Default is real movement and normal combat.
const Team = preload("res://game/app/party_expedition.gd")
const Ledger = preload("res://game/progression/player_profile.gd")
var _host_side := _lan_role == "host"
var _route := int(OS.get_environment("ROUGUE_TRIP_ROUTE"))
var _fixture := OS.get_environment("ROUGUE_TRIP_FIXTURE") == "1"
var _slot := 0


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	var ok := await _test(app)
	print("LAN expedition %s finished with %d failure(s)." % [_lan_role, _failures])
	app.lan.leave()
	quit(0 if ok and _failures == 0 else 1)


func _test(app: Node) -> bool:
	var net = app.lan
	var party := net.expedition as Team
	var p = app.itinerary
	var solo_path: String = app.expedition.path
	var file := FileAccess.open(solo_path, FileAccess.WRITE)
	file.store_string("independent")
	file.close()
	net._open()
	if _host_side:
		app._profile.unlock_expedition()
		net._host("127.0.0.1")
		if not await _until(func(): return net.peer_selections.size() == _expected_peers):
			return _check(false, "Room complete")
		net._start_expedition.pressed.emit()
	else:
		_join_as_nightwatch(app)
	if not await _until(func(): return party.phase == Team.Phase.ROUTE):
		return _check(false, "Show route choices")
	_slot = party.roster.find(app.multiplayer.get_unique_id())
	await process_frame
	await process_frame
	await _shot("route")
	var root_seed: int = p.seed_value
	print("Expedition root seed ", root_seed)
	for attempt in 2:
		var hero_index := (_slot + attempt) % 2
		p.hero.select(hero_index)
		p.hero.item_selected.emit(hero_index)
		p.cards[_route if _host_side else 1 - _route].pressed.emit()
		if _host_side:
			if not await _until(func(): return not p.confirm.disabled):
				return _check(false, "Get ready packets")
			_check(p.team.text.contains("P2 " + ["渡口", "矿道"][_route]), "Guest marker visible before host decision")
			await _shot("marks")
		p.confirm.pressed.emit()
		if not await _until(func(): return party.phase == Team.Phase.PLAY):
			return _check(false, "Begin expedition")
		var first := app.active_run as Run
		_check(first.setup.expedition.route == ["mine", "ferry"][_route] and first.setup.expedition.seed == root_seed
			and first._player.hero_id == Heroes.initial_heroes()[hero_index], "Host route, personal loadout and shared seed")
		if attempt == 1:
			_check(first.setup.is_rechallenge and first.setup.expedition.stage == 0 and first.setup.expedition.branch == "stock"
				and first.health.charm.id == &"" and first.progression.level == 1, "Same seed retry has fresh personal equipment")
			if _host_side:
				for id in party.roster:
					var role: int = (party.roster.find(id) + 1) % 2
					_check(first.party.members[id].actor.hero_id == Heroes.initial_heroes()[role], "Server rebuilt correct hero")
				await create_timer(0.5).timeout
			break
		for stage in 3:
			var run := app.active_run as Run
			if stage > 0:
				var branch := "ember" if hero_index == 0 else "ice_shuttle"
				var charm: String = ["return_knot", "copper"][_route]
				if stage == 2 and not _host_side:
					charm = ["copper", "return_knot"][_route]
				_check(run.setup.expedition.branch == branch and run.health.charm.id == StringName(charm)
					and run.progression.level == int(run.setup.expedition.build.level), "Personal fork, progress and charm restored")
			if not await _play(app, run, party):
				return false
			if stage == 2:
				break
			if _disconnect and _slot == _expected_peers and stage == 0:
				net.leave()
				return _check(FileAccess.get_file_as_string(solo_path) == "independent", "Departure during supply")
			await process_frame
			await process_frame
			await _shot("camp%d" % stage)
			var pick := (1 if hero_index == 0 else 0) if stage == 0 else (0 if _host_side else 1)
			p.cards[pick].pressed.emit()
			p.confirm.pressed.emit()
			if not await _until(func(): return p.mode == "ready"):
				return _check(false, "Accept personal reward")
			if not _host_side:
				party._request_supply.rpc_id(1, net._epoch, "stock" if stage == 0 else "heal")
			else:
				if not await _until(func(): return not p.confirm.disabled):
					return _check(false, "No blocking after disconnect")
				for entry in party.records.values():
					_check(entry.data.claims.size() == stage + 1, "One choice per leg")
				await _shot("ready%d" % stage)
				await create_timer(0.22).timeout
				p.confirm.pressed.emit()
			if not await _until(func(): return party.phase == Team.Phase.PLAY and app.active_run != run):
				return _check(false, "Depart for next leg")
		if not _check(app.active_run.outcome == Run.Outcome.WON, "Win the City"):
			return false
		_check(Ledger.new(app.profile_path).stamps.has(["trip_mine", "trip_ferry"][_route]), "Local route stamp persisted")
		_check(FileAccess.get_file_as_string(solo_path) == "independent", "Solo file untouched")
		await _shot("victory")
		if _host_side:
			await create_timer(0.6, true).timeout
			app.retry_button.pressed.emit()
		if not await _until(func(): return party.phase == Team.Phase.ROUTE):
			return _check(false, "Return to route draft")
	return true


func _play(app: Node, run: Run, party: Team) -> bool:
	var deadline := Time.get_ticks_msec() + 145000
	if _fixture and _host_side:
		if run.short_leg:
			run.health.current_health = 0
		await create_timer(0.35).timeout
		_check(run.outcome == Run.Outcome.ACTIVE, "Host down is not a team wipe")
		run._finish(Run.Outcome.WON)
	var last := -1
	while party.phase == Team.Phase.PLAY and Time.get_ticks_msec() < deadline:
		if app._shown_offer != 0:
			app._choose_upgrade(0)
		if not paused and run.elapsed_ticks != last:
			last = run.elapsed_ticks
			_move(app, run)
		await process_frame
	print("JOURNEY ", _slot, " ", run.level_id, " ticks=", run.elapsed_ticks, " hp=", run.health.current_health, " phase=", party.phase)
	return _check(party.phase == (Team.Phase.CAMP if run.short_leg else Team.Phase.RESULTS), "Reached planned destination")


func _move(app: Node, run: Run) -> void:
	var obj := run.objective
	var pos := run._player.position
	var target := pos
	if not _host_side:
		var host = app.lan._snapshot._players.get(1)
		if not is_instance_valid(host):
			return
		target = host.position
	elif run.boss_spawned:
		var angle := Vector2(pos.x, pos.z).angle() + 0.38
		target = Vector3(cos(angle), 0, sin(angle)) * 3.8
	elif run.elite_wave_started:
		target = Vector3(0, 0, sin(run.elapsed_ticks / 40.0) * 2.6) if run.mine else Vector3(4.6 if run.ferry else 1.4, 0, 0)
	elif not obj.carrying and obj.station.lit:
		run.request_lamp_toggle()
	else:
		var path := [1, 2] if run.city else ([0, 2] if run.ferry else [0, 1])
		var index: int = path[obj.lit_count]
		target = obj.stations[index].position
		if run.salt and index == run.salt.side and not run.salt.demonstration and run.salt.phase >= 2:
			target.z = -1.0
		elif obj.carrying and pos.distance_to(target) < 0.15:
			run.request_lamp_toggle()
		elif not obj.carrying:
			var offset := pos - target
			target += (Vector3.RIGHT if offset.is_zero_approx() else offset.normalized()).rotated(Vector3.UP, 0.54) * 1.56
	if run.ferry and target.x > 1.9 and pos.x < 1.9:
		target = Vector3(-2.15 if pos.x < -1.6 and absf(pos.z - Ferry.BRIDGE_Z) > 0.18 else 2.55, 0, Ferry.BRIDGE_Z)
	var step := target - pos
	run.touch_movement = (Vector2(step.x, step.z) * 8.0).limit_length()


func _shot(tag: String) -> void:
	var path := OS.get_environment("ROUGUE_TRIP_SHOTS")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path + "/p%d-%s.png" % [_slot, tag])
