extends "res://tests/lan_smoke.gd"

const WEST_BRIDGE := Vector3(-2.30, 0, Ferry.BRIDGE_Z)
const EAST_BRIDGE := Vector3(2.25, 0, Ferry.BRIDGE_Z)
const TEST_CHARGE_SECONDS := 1.35

var _guest_slot := int(OS.get_environment("ROUGUE_LAN_SLOT"))


func _host_ferry(app: Node) -> bool:
	app.lan._host("127.0.0.1")
	if not await _until(func() -> bool: return app.lan.peer_selections.size() == _expected_peers):
		return _check(false, "Ferry guests submitted their independent equipment")
	seed(4204)
	app.lan.start_match(RunSetup.FERRY)
	var run := app.active_run as Run
	run._director.enabled = false
	run.objective.guards_requested.disconnect(run._director.add_station_guards)
	run.objective.charge_seconds = TEST_CHARGE_SECONDS
	var pulses: Array = []
	run.lantern_pulse.connect(func(event: Array) -> void: pulses.append(event))
	for member in run.party.members.values():
		member.health.protection_ticks = 999999
	var runner_id := _route_runner(run)
	if not _check(runner_id != 0 and run.party.members.size() == _expected_peers + 1,
			"Ferry host has the full selected roster and designated Nightwatch runner"):
		return false
	var runner = run.party.members[runner_id].actor
	var coach_point := Vector3(-5.10, 0.0, 0.10)
	if not await _walk(run, coach_point):
		return false
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return runner.boost_ready_tick > 0):
		return _check(false, "The runner walks out of the deployed lamp through ENet input")
	for id in run.party.members:
		var actor = run.party.members[id].actor
		_check((actor.boost_ready_tick > 0) == (id == runner_id),
			"Only the actual crosser receives boost [%s]" % actor.hero_id)
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return run.objective.carrying):
		return _check(false, "The host recalls the training lamp")
	var bridge := run.objective.stations[Ferry.BRIDGE]
	if not await _walk(run, bridge.position):
		return false
	if not await _until(func() -> bool:
		return run.party.members.values().all(func(member) -> bool:
			return member.actor.position.distance_to(bridge.position) < 1.4)):
		return _check(false, "The whole party walks into the bridge beacon's field")
	if _expected_peers == 3:
		var keepers := run.party.living_players().filter(func(actor) -> bool: return actor.hero_id == Heroes.LAMPLIGHTER)
		_check(keepers.size() == 2, "Both living Lamplighters are inside the same charging field")
		await physics_frame
		var tick := run.elapsed_ticks
		run.health.current_health = 0
		await physics_frame
		_check(run.elapsed_ticks == tick + 1 and bridge.charged_ticks == 1 and not run.objective.carrying,
			"A downed carrier drops the lamp and the same server tick contributes only one charge tick")
		run.health.current_health = run.health.max_health
	else:
		run.request_lamp_toggle()
	if not await _until(func() -> bool: return bridge.lit):
		return _check(false, "The party completes the bridge beacon")
	_check(run.ferry.bridge_open and not run.objective.stations[Ferry.TERMINAL].locked
		and pulses.size() == 1, "Bridge opens, terminal unlocks and the halfway push emits exactly once")

	if _disconnect:
		if not await _check_carrier_departure(app, run, runner_id):
			return false
	else:
		run.request_lamp_toggle()
		if not await _until(func() -> bool: return run.objective.carrying):
			return _check(false, "The host recalls the bridge lamp")
	return await _finish_ferry(run, runner_id, pulses)


func _check_carrier_departure(app: Node, run: Run, runner_id: int) -> bool:
	if not await _until(func() -> bool: return run.objective.carrying and run.party.carrier == runner_id):
		return _check(false, "The guest takes the lantern directly from the completed bridge beacon")
	app._set_view(app.View.PAUSED)
	var charge_clock := run.objective._time_ticks
	var carrier_point: Vector3 = run.party.members[runner_id].actor.position
	if not await _until(func() -> bool: return not run.party.members.has(runner_id)):
		return _check(false, "The host observes the carrier leaving while paused")
	_check(not run.objective.carrying and run.party.carrier == RunSetup.HOST_ID
		and run.objective.lamp.position.distance_to(carrier_point) < 0.25
		and run.objective._time_ticks == charge_clock,
		"The departed guest drops the lamp in place without advancing the paused charge clock")
	app._resume()
	run.request_lamp_toggle()
	return _check(await _until(func() -> bool: return run.objective.carrying),
		"The host recovers the lantern and can keep playing")


func _finish_ferry(run: Run, runner_id: int, pulses: Array) -> bool:
	var tower := run.objective.stations[Ferry.TOWER]
	if not await _walk(run, tower.position):
		return false
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return tower.lit):
		return _check(false, "Host lights the tower beacon after the bridge")
	_check(run.ferry.tower_cleared and pulses.size() == 2,
		"Tower defense clears and the second station emits its own single wave")
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return run.objective.carrying):
		return _check(false, "The host recalls the tower lamp")
	if not await _walk(run, WEST_BRIDGE) or not await _walk(run, EAST_BRIDGE):
		return false
	if not _disconnect and not await _until(func() -> bool:
		return run.party.members[runner_id].actor.position.x > Ferry.RIVER_HALF_WIDTH):
		return _check(false, "The guest and host both cross the open bridge using actual movement")
	var terminal := run.objective.stations[Ferry.TERMINAL]
	if not await _walk(run, terminal.position):
		return false
	run.request_lamp_toggle()
	if not await _until(func() -> bool: return run.boss_spawned):
		return _check(false, "The terminal summons the Ferry boss")
	await create_timer(0.45).timeout
	if is_instance_valid(run.boss):
		run.combat._resolve_hit(run.boss, run.boss.health)
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "The Ferry host reaches victory")
	_check(pulses.size() == 3 and run.objective.lit_count == 3, "Three completed beacons emit three authoritative pushes")
	await create_timer(0.9).timeout
	return true


func _guest_ferry(app: Node) -> bool:
	_select_guest_loadout(app)
	var address := OS.get_environment("ROUGUE_LAN_ADDRESS")
	app.lan._address.text = address if not address.is_empty() else "127.0.0.1"
	app.lan._join()
	if not await _until(func() -> bool: return app.active_run != null):
		return _check(false, "Guest receives the Ferry and seed from the host")
	var run := app.active_run as Run
	var pulses: Array = []
	run.lantern_pulse.connect(func(event: Array) -> void: pulses.append(event))
	_check(run.setup.level_id == RunSetup.FERRY and run.run_seed == run.setup.seed
		and run._player.hero_id == (Heroes.LAMPLIGHTER if _guest_slot == 2 else Heroes.NIGHTWATCH)
		and run.objective.stations[Ferry.TERMINAL].locked, "Guest has its opening hero and initially locked terminal")
	if not await _until(func() -> bool: return not run.objective.carrying):
		return _check(false, "Guest sees the first deployed lamp")
	if _guest_slot == 1:
		run.touch_movement = Vector2.RIGHT
		var boosted := await _until(func() -> bool: return run._player.boost_until_tick > run.elapsed_ticks)
		run.touch_movement = Vector2.ZERO
		_check(boosted and run._player.get_node("BoostGlow").visible, "The moving Nightwatch sees its replicated boost")
	else:
		var runner_id := _route_runner(run)
		var saw_other := await _until(func() -> bool:
			var other = app.lan._snapshot._players.get(runner_id)
			return other != null and other.boost_until_tick > run.elapsed_ticks)
		_check(saw_other and run._player.boost_ready_tick == 0 and not run._player.get_node("BoostGlow").visible,
			"The stationary guest sees the other runner boost and remains unboosted")
	if not await _until(func() -> bool: return run.objective.carrying):
		return _check(false, "Guest sees the training lamp recalled")
	if not await _walk(run, WEST_BRIDGE + Vector3(-0.35, 0, 0.25)):
		return false
	if not await _until(func() -> bool: return run.ferry.bridge_open and pulses.size() > 0):
		return _check(false, "Guest receives the bridge unlock and its reliable push event")
	_check(pulses.size() == 1 and not run.objective.stations[Ferry.TERMINAL].locked
		and run.objective.required_ticks() == ceili(TEST_CHARGE_SECONDS * Engine.physics_ticks_per_second)
		and run.ferry._deck.visible and run.ferry._bridge_gate.collision_layer == 0,
		"Guest shows one push, accurate charge, open bridge collision and unlocked terminal")
	if _disconnect:
		app.lan.request_lamp()
		return _check(await _until(func() -> bool:
			return run.replica_lamp_carrier == run.local_peer_id and run.objective.carrying and paused),
			"Guest holds the lantern and leaves while the host is paused")
	if not await _until(func() -> bool: return run.ferry.tower_cleared, 14.0):
		return _check(false, "Guest receives the tower withdrawal")
	if not await _walk(run, WEST_BRIDGE) or not await _walk(run, EAST_BRIDGE):
		return false
	if not await _until(func() -> bool: return run.outcome == Run.Outcome.WON):
		return _check(false, "Guest sees the same Ferry victory as the host")
	_check(pulses.size() == 3 and run.objective.lit_count == 3 and run.boss_spawned and paused,
		"Guest sees all three unique pulses, the boss and the matching final outcome")
	return _check(await _until(func() -> bool: return app.active_run == null), "Guest returns to the menu when the host closes")


func _select_guest_loadout(app: Node) -> void:
	var picker = app.menu_loadout
	var hero := Heroes.LAMPLIGHTER if _guest_slot == 2 else Heroes.NIGHTWATCH
	var secondary := BattleConfig.VOLT if _guest_slot == 1 else &"" if _guest_slot == 2 else BattleConfig.FIRE
	var index: int = app._profile.unlocked_heroes.find(hero)
	picker.hero_menu.select(index)
	picker.hero_menu.item_selected.emit(index)
	picker.secondary_spell_menu.select(picker.secondary_ids.find(secondary))


func _route_runner(run: Run) -> int:
	for id in run.setup.selections:
		var pick := run.setup.selections[id]
		if id != RunSetup.HOST_ID and pick.hero_id == Heroes.NIGHTWATCH and pick.secondary_spell == BattleConfig.VOLT:
			return id
	return 0


func _walk(run: Run, point: Vector3) -> bool:
	var end := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < end:
		var offset := point - run._player.position
		if offset.length_squared() < 0.031:
			run.touch_movement = Vector2.ZERO
			return true
		run.touch_movement = Vector2(offset.x, offset.z).normalized()
		await process_frame
	run.touch_movement = Vector2.ZERO
	return _check(false, "Could not walk to %s from %s" % [point, run._player.position])
