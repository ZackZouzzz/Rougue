extends SceneTree
## Controlled clocks for threshold, cap, duplicate death and terminal-frame cases.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const C = S.Config
const FULL = preload("res://game/run/full_run.tscn")
const SEED := 3202
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL | " + msg)
	else:
		print("PASS | " + msg)


func start(setup: S) -> Run:
	var run := FULL.instantiate() as Run
	run.setup = setup
	run.reduced_camera_motion = true
	root.add_child(run)
	run.set_physics_process(false)
	run.combat.auto_cast = false
	run.progression.level = 1000000
	return run


func step(run: Run, toggle := false) -> void:
	if toggle:
		run.request_lamp_toggle()
	run._physics_process(1.0 / 60.0)


func enter(run: Run, index: int) -> Vector3:
	var obj := run.objective
	run._player.position = obj.stations[index].position
	step(run, true)
	var event := run.beacon_ember
	check(event.station == obj.stations[index] and event.station.guards_summoned, "First charge binds station %d" % (index + 1))
	obj.charged_ticks = 166
	step(run)
	check(event.carrier_id == 0, "No guide before threshold")
	var rng_state := run._director._rng.state
	step(run)
	var carrier := run._director.enemy_at(event.carrier_id)
	check(is_instance_valid(carrier) and obj.charged_ticks == 168, "Guide at 35 percent")
	check(run._director._rng.state == rng_state, "No ambient RNG draws")
	if carrier == null:
		return Vector3.INF
	var projected := run._camera.unproject_position(carrier.position)
	var bounds := root.get_visible_rect()
	check(bounds.has_point(projected) and not bounds.grow(-bounds.size.y * 0.16).has_point(projected),
		"Guide visible on screen rim")
	return carrier.position


func pickup(run: Run, point: Vector3) -> void:
	var event := run.beacon_ember
	var id := event.carrier_id
	var obj := run.objective
	var carrier := run._director.enemy_at(id)
	run.combat._resolve_hit(carrier, 5000)
	run.combat._resolve_hit(carrier, 5000)
	var drop := event.ember
	run.enemy_defeated.emit(id, Vector3.ZERO)
	check(drop != null and drop == event.ember and drop.position.is_equal_approx(point), "One drop for duplicate lethal hits")
	run._player.position = point
	var before := obj.charged_ticks
	step(run)
	check(not obj.charging and event.collected and event.ember == null and obj.charged_ticks == before + 96,
		"Pickup outside grants exactly 20 percent")
	run.enemy_defeated.emit(id, point)
	step(run)
	check(event.ember == null and obj.charged_ticks == before + 96 and event.station.halfway_reached,
		"Paused charge, single award and single halfway crossing")
	run._player.position = event.station.position
	step(run)
	check(run.combat.feedback_events.any(func(fx: Array) -> bool: return fx[7] == "阵灯推波"),
		"Bonus crossing halfway saves the push for re-entry")
	var budget := run._director._spawn_left
	step(run)
	check(is_equal_approx(budget - run._director._spawn_left, event.reinforcement_rate / 60.0),
		"Returning slows local reinforcement clock")
	var saved := event._respite_left
	run.progression.offer_id = 1
	step(run)
	check(event._respite_left == saved, "Pending upgrade freezes relief")
	run.progression.offer_id = 0
	event._respite_left = 1
	step(run)
	check(event.station_rate() == 1.0, "Relief expires")


func finish_station(run: Run) -> void:
	var event := run.beacon_ember
	var obj := run.objective
	var id := event.carrier_id
	obj.charged_ticks = 358
	step(run)
	check(event.impact_id == 0, "No early impact")
	step(run)
	var charger := run._director.enemy_at(event.impact_id) as Run.BeaconEmber.Charger
	check(charger != null and charger.visible_warning_length() > 0.0, "75 percent directional warning")
	var impact_id := event.impact_id
	run._player.position = event.station.position.move_toward(Vector3.ZERO, 3.3)
	step(run)
	check(not obj.charging and obj.charged_ticks == 360, "Dodge preserves progress")
	run._player.position = event.station.position
	obj.charged_ticks = 479
	step(run)
	check(event.station.lit and obj.lit_count == 1 and event.impact_id == impact_id and
			event.hint(run._player.position).is_empty() and event.ember == null, "Lit once, no encounter UI")
	run.enemy_defeated.emit(id, run._player.position)
	step(run, true)
	run._player.position = obj.stations[obj.first_charge_station % 3].position
	step(run, true)
	obj.charged_ticks = 370
	step(run)
	check(event.station != obj.station and event.carrier_id == id and event.impact_id == impact_id
			and event.ember == null, "No second encounter or late reward")


func cap_and_switch() -> void:
	var run := start(S.new(S.WASTELAND, SEED))
	var d := run._director
	var event := run.beacon_ember
	var obj := run.objective
	for i in d.population_cap():
		d.add_chaser(Vector3(0, 0, 6))
	run._player.position = obj.stations[1].position
	step(run, true)
	obj.charged_ticks = 167
	step(run)
	check(event.carrier_id == 0 and d.get_child_count() == d.population_cap(), "Full cap blocks guard overflow and guide")
	d.get_child(0).free()
	for i in 6:
		step(run)
	check(event.carrier_id > 0 and d.get_child_count() == d.population_cap(), "Free slot filled by a single guide")
	obj.charged_ticks = 359
	step(run)
	check(event.impact_id == 0 and d.get_child_count() == d.population_cap(), "Impact respects cap")
	var carrier := d.enemy_at(event.carrier_id)
	carrier.position = Vector3(15, 2, 10)
	run.combat._resolve_hit(carrier, 999)
	var point := event.ember.position
	check(point.y == 0 and point.x < d.arena_half_size.x and point.z < d.arena_half_size.y, "Wall drop inside arena")
	step(run, true)
	run._player.position = obj.stations[0].position
	step(run, true)
	var banked := event.station.charged_ticks
	run._player.position = point
	step(run)
	check(event.station.charged_ticks == banked + 96 and obj.charged_ticks == 1 and event.station_rate() == 1.0,
		"Swapping lamps cannot redirect reward or relief")
	check(event.progress_hint().is_empty() and event.hint(point) == "原灯台充能 +20%",
		"Swapping lamps cannot label the new station with old bonus")
	run.free()


func intercept() -> void:
	var run := start(S.new(S.WASTELAND, SEED))
	enter(run, 0)
	var event := run.beacon_ember
	var guide := run._director.enemy_at(event.carrier_id)
	var lamp := run.objective.lamp.position
	guide.move_speed = 0
	guide.position = lamp + Vector3.RIGHT * 4.1
	var bystander := run._director.add_chaser(guide.position + Vector3.BACK)
	run._player.position = lamp + Vector3.RIGHT * 2.8
	step(run)
	check(guide.effective_damage(18) == 18, "Nearby guide stays protected inside circle")
	run._player.position = lamp + Vector3.RIGHT * 3.2
	step(run)
	check(guide.effective_damage(18) == 72 and bystander.effective_damage(18) == 18 and
			guide.health == guide.max_health, "Close pursuit only amplifies hits against the guide")
	var at := run.elapsed_ticks
	check(run.stats.beacon_ember.intercept == at, "Local log records first close pursuit")
	run._player.position = lamp + Vector3.RIGHT * 7.0
	step(run)
	check(guide.effective_damage(18) == 18, "Breaking range ends exposure")
	run._player.position = lamp + Vector3.RIGHT * 3.2
	step(run)
	check(guide.effective_damage(18) == 72 and event.record.intercept == at, "No stacking on repeated exits")
	step(run, true)
	check(guide.effective_damage(18) == 18, "Recall cancels close pursuit")
	run._player.position = lamp
	step(run, true)
	run._player.position = lamp + Vector3.RIGHT * 3.2
	step(run)
	run.objective.add_charge(event.station, run.objective.required_ticks())
	check(guide.effective_damage(18) == 18, "Lighting the station clears the guide's modifier")
	run.free()


func pursuit_return() -> void:
	var run := start(S.new(S.WASTELAND, SEED))
	enter(run, 0)
	var event := run.beacon_ember
	var lamp := run.objective.lamp.position
	var guide := run._director.enemy_at(event.carrier_id)
	guide.move_speed = 0
	guide.position = lamp + Vector3.RIGHT * 4.2
	run._player.position = lamp + Vector3.RIGHT * 3.1
	step(run)
	run.combat._resolve_hit(guide, 999)
	run._player.position = lamp + Vector3.RIGHT * 2.95
	step(run)
	check(not event.collected, "No extended pickup from inside")
	run._player.position = lamp + Vector3.RIGHT * 3.1
	step(run)
	check(event.collected and event.return_to_lamp(), "Close pursuit collects at 1.1m and points home")
	var saved := event._respite_left
	for tick in 30:
		step(run)
	check(saved > 0 and saved == event._respite_left, "Walking back preserves the respite")
	run._player.position = lamp
	step(run)
	check(not event.return_to_lamp() and event._respite_left == saved - 1, "Charging spends the respite")
	run.free()


func ring_history() -> void:
	var run := start(S.new(S.WASTELAND, SEED))
	enter(run, 0)
	var obj := run.objective
	var history: Dictionary = run.stats.beacon_ember
	var inside := obj.lamp.position
	var outside := inside + Vector3.RIGHT * 3.4
	run._player.position = outside
	step(run)
	var first := run.elapsed_ticks
	step(run)
	step(run, true)
	run._player.position = inside
	step(run, true)
	check(history.exits == 1 and history.recalls == 1 and history.returns == 0 and history.return < 0,
		"Recall outside and redeploy do not count as a return")
	for i in 2:
		run._player.position = outside
		step(run)
		step(run)
		if i == 1:
			obj.charged_ticks = obj.required_ticks() - 1
		run._player.position = inside
		step(run)
	check(history.leave == first and history.exits == 3 and history.returns == 2 and history.return == first + 6,
		"Separate exits retain the first exit and first physical return")
	check(history.last_leave == run.elapsed_ticks - 2 and history.last_return == run.elapsed_ticks
		and history.lit == run.elapsed_ticks, "Last-tick return and lighting are both recorded")
	step(run, true)
	check(history.recalls == 1, "Closed encounter stops recording")
	run.free()


func terminal_bonus() -> void:
	var run := start(S.new(S.WASTELAND, SEED))
	var point := enter(run, 0)
	var event := run.beacon_ember
	var obj := run.objective
	run.combat._resolve_hit(run._director.enemy_at(event.carrier_id), 5000)
	run._player.position = point
	obj.charged_ticks = 434
	step(run)
	step(run)
	check(obj.lit_count == 1 and obj.charged_ticks == 480 and run.stats.stations[0].lit_tick == run.elapsed_ticks - 1
		and event.ember == null and event.station_rate() == 1.0, "Capped bonus settles, records and cleans up exactly once")
	check(event.record.returns == 0 and event.record.lit == event.record.pickup, "Remote bonus does not invent a return")
	run.free()


func pincer() -> void:
	var run := start(S.new(S.WASTELAND, SEED))
	enter(run, 2)
	var event := run.beacon_ember
	var d := run._director
	while d.can_add_encounter_enemy(C.CHARGER):
		d.add_enemy(C.CHARGER, Vector3(11, 0, -6))
	run.objective.charged_ticks = 359
	step(run)
	var count := d.get_child_count()
	var rings := event._pincer.size()
	check(event.pincer_started and event.impact_id == 0 and rings > 0, "Capped specials switch to telegraphed flankers")
	for i in 47:
		step(run)
	check(d.get_child_count() == count, "Full warning before pincer")
	step(run)
	step(run)
	check(d.get_child_count() == count + rings and event._pincer.is_empty(), "Only one pincer after warning")
	run.free()


func _verify() -> void:
	await physics_frame
	for mode in ["easy", "trial", "practice", "echo", "contract", "watch", "weekly", "mine"]:
		var setup := S.new(S.WASTELAND, SEED)
		match mode:
			"easy": setup.difficulty_id = C.EASY
			"trial": setup.level_id = S.TRIAL
			"practice": setup.level_id = S.PRACTICE
			"echo": setup.level_id = S.ECHO_FIELD
			"contract": setup.contract = S.VIGIL
			"watch": setup.watch_mode = Run.Watch.MASTERY
			"weekly": setup.weekly_index = 0
			"mine": setup.level_id = S.MINE
		var excluded := start(setup)
		check(excluded.beacon_ember == null, "Excluded " + mode)
		excluded.free()
	var first := Vector3.ZERO
	for i in 4:
		var difficulty: StringName = [C.NORMAL, C.HARD, C.NIGHTMARE, C.NORMAL][i]
		var run := start(S.new(S.WASTELAND, SEED, {}, difficulty))
		var point := enter(run, [2, 0, 1, 2][i])
		if i == 0:
			first = point
			pickup(run, point)
		elif i == 3:
			check(first.is_equal_approx(point) and not run.beacon_ember.collected, "Same seed restart resets event and repeats position")
			run.combat._resolve_hit(run._director.enemy_at(run.beacon_ember.carrier_id), 5000)
		finish_station(run)
		run.free()
	cap_and_switch()
	intercept()
	pursuit_return()
	ring_history()
	terminal_bonus()
	pincer()
	OS.delay_msec(180)
	print("Beacon ember smoke finished with %d failure(s)." % failures)
	quit(int(failures > 0))
