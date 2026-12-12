extends "res://tests/m4_3_smoke.gd"

var _lan_role := OS.get_environment("ROUGUE_LAN_ROLE")
var _expected_peers := maxi(1, int(OS.get_environment("ROUGUE_LAN_PEERS")))
var _full := OS.get_environment("ROUGUE_LAN_FULL") == "1"
var _disconnect := OS.get_environment("ROUGUE_LAN_DROP") == "1"
var _station_count := 1


func _verify() -> void:
	_station_count = 3 if _full else 1
	change_scene_to_file("res://game/app/app.tscn")
	await scene_changed
	var app := current_scene
	app.lan._open()
	var success := false
	if _lan_role == "host":
		success = await _host_session(app)
	else:
		success = await _guest_session(app)
	print("LAN %s finished with %d failure(s)." % [_lan_role, _failures])
	app.lan.leave()
	quit(0 if success and _failures == 0 else 1)


func _host_session(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.multiplayer.get_peers().size() == _expected_peers):
		return _check(false, "All guests connected")
	seed(4204)
	app.lan.start_match(_full)
	var run := app.active_run as Run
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
	if not await _until(func() -> bool:
			return guest_ids.all(func(id: int) -> bool: return run.party.members[id].actor.position.x > 2.4)):
		return _check(false, "Guests moved their actors using ENet")
	_check(true, "Guests moved their actors using ENet")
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
	if _full:
		_check(run.boss_spawned and is_instance_valid(run.boss), "Third station summons the shared boss")
		await create_timer(0.25).timeout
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


func _guest_session(app: Node) -> bool:
	var address := OS.get_environment("ROUGUE_LAN_ADDRESS")
	app.lan._address.text = address if not address.is_empty() else "127.0.0.1"
	app.lan._join()
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Guest entered host match")
	var run := app.active_run as Run
	_send_key(KEY_D, true)
	Input.flush_buffered_events()
	if not await _until(func() -> bool: return run._player.position.x > 2.3):
		return _check(false, "Guest sees authoritative movement")
	_send_key(KEY_D, false)
	Input.flush_buffered_events()
	_check(true, "Guest sees authoritative movement")
	if not await _until(func() -> bool: return app._shown_offer > 0):
		return _check(false, "Guest received its upgrade offer")
	var first_offer: int = app._shown_offer
	app._choose_upgrade(1)
	if _disconnect:
		if not await _until(func() -> bool: return app._shown_offer > first_offer):
			return _check(false, "Guest can leave during its second offer")
		return true
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Guest received the final result")
	_check(run.objective.lit_count == _station_count and run.progression.level == 2 and paused,
		"Guest agrees on objective state, level and victory")
	if _full:
		_check(run.boss_spawned, "Guest saw the shared boss enter the map")
	return _check(await _until(func() -> bool: return app.active_run == null and app.main_menu.visible),
		"Room closure returns guest to the main menu")


func _until(predicate: Callable, seconds: float = 9.0) -> bool:
	var until := Time.get_ticks_msec() + int(1000 * seconds)
	while not predicate.call() and Time.get_ticks_msec() < until:
		await process_frame
	return predicate.call()
