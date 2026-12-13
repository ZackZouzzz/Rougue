extends "res://tests/lan_smoke.gd"


func _verify() -> void:
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	app.lan._open()
	var ok := await _echo(app)
	print("LAN echo %s finished with %d failure(s)." % [_lan_role, _failures])
	app.lan.leave()
	quit(0 if ok and _failures == 0 else 1)


func _echo(app: Node) -> bool:
	var host := _lan_role == "host"
	if host:
		app.lan._host("127.0.0.1")
		if not await _until(func(): return app.lan.peer_selections.size() == _expected_peers):
			return _check(false, "Players join")
		var popup: PopupMenu = app.lan._start_echo.get_popup()
		popup.id_pressed.emit(popup.get_item_id(1))
	else:
		_join_as_nightwatch(app)
	if not await _until(func(): return app.active_run != null):
		return _check(false, "Start echo trial")
	var run := app.active_run as Run
	var original := run.run_seed
	var fuse := run.combat.elemental.fuse
	_check(run.setup.echo_trial and run._player.hero_id == Heroes.ECHO, "Both players receive trial loadout")
	if host:
		run._director.enabled = false
		run._player.position = Vector3.ZERO
		var id: int = run.party.members.keys()[1]
		run.party.members[id].actor.position = Vector3.RIGHT * 0.3
		run.request_lamp_toggle()
		var enemy := run._director.add_chaser(Vector3.RIGHT * 2)
		enemy.health = 5000
		enemy.move_speed = 0
		await _wait_ticks(14)
		run.party.request_lamp(id)
		await _wait_ticks(4)
		_check(fuse.echoes == 0 and run.party.members[id].combat.elemental.fuse.echoes == 1,
			"Only the guest who took the lamp echoes")
		app._set_view(app.View.PAUSED)
	else:
		if not await _until(func(): return paused and fuse.echoes == 1):
			return _check(false, "Guest receives own echo")
		_check(fuse.hint().contains("8"), "Guest cooldown synchronized")
		if DisplayServer.get_name() != "headless":
			_check(fuse._meshes.size() == 3, "Two regular lines and one replay")
	await create_timer(1.5 if host else 1.0, true).timeout
	if host:
		run._finish(Run.Outcome.WON)
	elif not await _until(func(): return run.outcome == Run.Outcome.WON):
		return _check(false, "Trial results received")
	app._open_retry()
	app._confirm_retry()
	if not await _until(func(): return app.active_run != null and app.active_run != run):
		return _check(false, "All retry together")
	var retry := app.active_run as Run
	_check(retry.run_seed == original and retry.setup.echo_trial and retry.combat.elemental.fuse.echoes == 0,
		"Same seed retry clears echoes")
	if host:
		await create_timer(0.6, true).timeout
	return true
