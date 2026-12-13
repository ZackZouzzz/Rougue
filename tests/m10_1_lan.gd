extends "res://tests/lan_smoke.gd"
## Run as tests/lan_smoke.gd with one host and one or three guests.
const Shell = preload("res://game/world/tide_shell.gd")


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	app.lan._open()
	var ok := await _trial(app)
	print("LAN tide %s finished with %d failure(s)." % [_lan_role, _failures])
	app.lan.leave()
	quit(0 if ok and _failures == 0 else 1)


func _trial(app: Node) -> bool:
	var host := _lan_role == "host"
	if host:
		app.lan._host("127.0.0.1")
		if not await _until(func(): return app.lan.peer_selections.size() == _expected_peers):
			return _check(false, "Players join the trial")
		app.lan._start_tide.pressed.emit()
	else:
		_join_as_nightwatch(app)
	if not await _until(func(): return app.active_run != null):
		return _check(false, "Start Salt sample")
	var run := app.active_run as Run
	var seed_value := run.run_seed
	_check(run.tide_trial and run._player.hero_id == Heroes.TIDEKEEPER and run.progression.equipped_spells() == [BattleConfig.WAKE, BattleConfig.ICE],
		"Everybody tries the same fixed equipment")
	if host:
		run._director.enabled = false
		run._player.position = Vector3.ZERO
		run.request_lamp_toggle()
		await _wait_ticks(2)
		var enemy := run._director.add_enemy(BattleConfig.SHELL, Vector3(0.1, 0, 0.3))
		enemy.health = 5000
		enemy.move_speed = 0
		for id in run.party.members:
			if id != 1:
				run.party.members[id].actor.position = Vector3(0.3, 0, 0.2)
		await _wait_ticks(100)
		run._player.position = Vector3.RIGHT * 3.2
		run.health.outside_since = 1
		run.party.request_lamp(run.party.members.keys()[1])
		await _wait_ticks(2)
		_check(run.objective.carrying and run.health.shield == 0 and run.health.outside_since < 0, "Teammate recall cancels guard")
		run.party.request_lamp(run.party.carrier)
		await _wait_ticks(2)
		for member in run.party.members.values():
			member.health.protection_ticks = 0
			member.actor.sprint_ready_tick = 0
			member.health.take_damage(1 if member.actor == run._player else 999)
			member.health.shield = 9
			member.health.shield_until = run.elapsed_ticks + 180
		app._set_view(app.View.PAUSED)
	else:
		if not await _until(func(): return paused and run.health.shield == 9):
			return _check(false, "Receive shield and pause")
		var shell_seen := false
		for monster in run._director.get_children():
			shell_seen = shell_seen or monster is Shell
		_check(shell_seen and run.combat.elemental.wake.hits > 0, "Shell and local frost hit counters replicated")
		if DisplayServer.get_name() != "headless":
			_check(not app.lan._snapshot._ice_meshes.is_empty(), "Ice geometry replicated")
	_check(run._player.sprint_until_tick > run.elapsed_ticks and run.health.protection_ticks > 0,
		"Personal sprint and protection reach each peer")
	_check(run.health.last_light_ready == host and run.health.last_light_spent != host,
		"Each guest spent a personal light while the host kept theirs")
	var tick := run.elapsed_ticks
	await create_timer(5.8 if host else 5.1, true).timeout
	_check(tick == run.elapsed_ticks and run.health.shield == 9, "Pause holds shield over five seconds")
	if host:
		run._finish(Run.Outcome.WON)
	elif not await _until(func(): return run.outcome == Run.Outcome.WON):
		return _check(false, "Trial results received")
	app._open_retry()
	app._confirm_retry()
	if not await _until(func(): return app.active_run != null and app.active_run != run):
		return _check(false, "All retry together")
	var retry := app.active_run as Run
	_check(retry.run_seed == seed_value and retry.tide_trial and retry.health.last_light_ready and retry.health.shield == 0 and retry._player.sprint_until_tick == 0 and retry.combat.elemental.wake.tracks.is_empty(), "Retry clears trail and guard")
	if host:
		await create_timer(0.55, true).timeout
	return true
