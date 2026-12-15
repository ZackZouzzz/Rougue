extends SceneTree
## Same-seed route comparison with standard movement, waves, auto-casts and damage.
const Run = preload("res://game/run/run.gd")
const S = Run.RunSetup
const FULL = preload("res://game/run/full_run.tscn")
var failures := 0
var secondary := S.Config.ICE if OS.get_environment("ROUGUE_EMBER_ICE") == "1" else &""


func _initialize() -> void:
	_verify.call_deferred()


func _route(seed_id: int, index: int, chase: bool) -> Dictionary:
	var run := FULL.instantiate() as Run
	var pick := S.player_pick(S.Heroes.LAMPLIGHTER, secondary)
	run.setup = S.new(S.WASTELAND, seed_id, {S.HOST_ID: pick})
	root.add_child(run)
	var event := run.beacon_ember
	var obj := run.objective
	var station := obj.stations[index]
	var report := {"seed": seed_id, "secondary": secondary, "station": index + 1, "chase": chase, "place": -1, "guide": -1,
		"leave": -1, "drop": -1, "pickup": -1, "return": -1, "impact": -1, "lit": -1}
	var return_at := -1
	var dodge := Vector3.ZERO
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 1200 and not station.lit:
		var tick := run.elapsed_ticks
		if run.progression.offer_id != 0:
			run.choose_upgrade(run.progression.offer_id, run.progression.offer_options[0])
		var pos := run._player.position
		var goal := station.position
		if obj.carrying:
			if pos.distance_to(goal) < 0.1:
				report.place = tick
				run.request_lamp_toggle()
		else:
			var angle := (tick - int(report.place)) / 60.0 * 1.65
			goal += Vector3(cos(angle), 0.0, sin(angle)) * 1.52
			var guide := run._director.enemy_at(event.carrier_id)
			if event.carrier_id != 0 and report.guide < 0:
				report.guide = tick
				if is_instance_valid(guide):
					report.origin = str(guide.position.snapped(Vector3.ONE * 0.01))
			if event.ember != null and report.drop < 0:
				report.drop = tick
			if chase and event.carrier_id != 0 and not event.collected and tick - int(report.guide) < 380:
				if event.ember != null:
					goal = event.ember.position
				elif guide != null:
					goal = guide.position
			if not obj.charging and report.leave < 0:
				report.leave = tick
			if event.collected and report.pickup < 0:
				report.pickup = tick
			if obj.charging and report.leave >= 0 and report.return < 0:
				report.return = tick
			if (event.impact_id > 0 or event.pincer_started) and report.impact < 0:
				report.impact = tick
				report.wave = "pincer" if event.pincer_started else "charge"
				var foe := run._director.enemy_at(event.impact_id)
				if foe is Run.BeaconEmber.Charger:
					dodge = pos + foe._heading.cross(Vector3.UP) * 2.5
					return_at = tick + 48
			if tick < return_at:
				goal = dodge
		var heading := (goal - pos).limit_length(1.0)
		run.touch_movement = Vector2(heading.x, heading.z)
		await physics_frame
	if station.lit:
		report.lit = run.elapsed_ticks
	if event.collected and report.pickup < 0:
		report.pickup = run.elapsed_ticks
	report.hp = run.health.current_health
	report.kills = run.defeated_count
	print("ROUTE ", JSON.stringify(report))
	run.queue_free()
	await process_frame
	return report


func _verify() -> void:
	var trades := 0
	var holds := 0
	for seed_id in [3202, 9413, 8042, 1729]:
		for index in 3:
			var hold := await _route(seed_id, index, false)
			var hunt := await _route(seed_id, index, true)
			if hold.guide < 0 or hold.guide != hunt.guide or hold.get("origin") != hunt.get("origin"):
				failures += 1
				push_error("Guide placement diverged before choice")
			if hold.impact < 0 or hunt.impact < 0:
				failures += 1
				push_error("Missing final warning")
			if hold.lit > 0 and hold.pickup < 0:
				holds += 1
			if hunt.lit > 0 and hunt.leave >= 0 and hunt.pickup >= hunt.leave and hunt.return >= hunt.pickup:
				trades += 1
	if holds == 0 or trades == 0:
		failures += 1
	print("Cleared without ember: %d. Left, collected, returned and lit: %d." % [holds, trades])
	OS.delay_msec(180)
	print("Beacon routes finished with %d failure(s)." % failures)
	quit(int(failures > 0))
