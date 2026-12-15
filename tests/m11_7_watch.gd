extends SceneTree
## godot --headless --fixed-fps 60 --script res://tests/m11_7_watch.gd
## No bonus healing, direct damage, skill grants or skipped waves.
const Run = preload("res://game/run/run.gd")
const Setup = Run.RunSetup
const Watch = Run.Watch
const Config = Run.Config
const Heroes = Run.Heroes
var failures := 0


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	for mode in Watch.MODES:
		for hero in (Heroes.DEFINITIONS.keys() if mode == Watch.MASTERY else [Heroes.LAMPLIGHTER]):
			await _play(mode, hero)
	OS.delay_msec(150)
	print("Watch routes finished with %d failure(s)." % failures)
	quit(failures)


func _play(mode: String, hero: StringName) -> void:
	var run := load("res://game/run/full_run.tscn").instantiate() as Run
	var pick := Setup.player_pick(hero, &"" if mode == Watch.MASTERY else Config.VOLT)
	run.setup = Setup.new(Setup.WASTELAND, 11017, {1: pick}, Watch.DIFFICULTY[mode])
	run.setup.watch_mode = mode
	run.setup.specialized = mode == Watch.MASTERY
	root.add_child(run)
	if hero != Heroes.LAMPLIGHTER or mode == Watch.ENDLESS:
		run.request_lamp_toggle()
	var p := run.progression
	var w := run.watch
	var peak := 0
	var peak_projectiles := 0
	var samples := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var camps := 0
	while run.outcome == Run.Outcome.ACTIVE and run.elapsed_ticks < 200000:
		if w.waiting:
			camps += 1
			if w.cleared != camps * 3:
				failures += 1
				break
			print("CAMP wave=%d elapsed=%.1f kills=%d level=%d static_mib=%.2f nodes=%d" % [
				w.cleared, run.elapsed_ticks / 60.0, run.defeated_count, p.level,
				OS.get_static_memory_usage() / 1048576.0, get_node_count()])
			w.decide(run, w.cleared == 30)
			continue
		while p.offer_id:
			var card := p.offer_options[0]
			for skill in [&"legend_overload", &"fusion_overload", &"fire_ignite", &"fire_embers", &"volt_shock", &"fire_spread", &"volt_field", &"volt_pulse"]:
				if skill in p.offer_options:
					card = skill
					break
			if not run.choose_upgrade(p.offer_id, card):
				failures += 1
				return
			p.open_next_offer()
		var angle := run.elapsed_ticks * 0.014
		var target := Vector3(cos(angle) * 4.4, 0, sin(angle) * 3.8)
		var offset := target - run._player.position
		run.touch_movement = Vector2(offset.x, offset.z).limit_length()
		if mode == Watch.ENDLESS:
			# Follow the same ellipse, steering away from contacts within 2.2 m.
			var avoid := Vector2.ZERO
			for foe in run._director.get_children():
				var away := run._player.position - (foe as Node3D).position
				if away.length() < 2.2:
					avoid += Vector2(away.x, away.z).normalized() * clampf(2.2 - away.length(), 0, 1.5)
			run.touch_movement = (run.touch_movement.normalized() + avoid.limit_length(1.2)).normalized()
		peak = maxi(peak, run.enemy_count())
		peak_projectiles = maxi(peak_projectiles, run.combat.bolts.get_child_count() + run.combat.hostile_bolts.get_child_count())
		await physics_frame
		var now := Time.get_ticks_usec()
		samples.append((now - start) / 1000.0)
		start = now
	samples.sort()
	print("WATCH %s %s result=%s waves=%d duration=%.2f health=%d kills=%d peak=%d projectiles=%d p95_ms=%.3f" % [
		mode, hero, Run.Outcome.keys()[run.outcome], w.cleared, run.elapsed_ticks / 60.0, run.health.current_health,
		run.defeated_count, peak, peak_projectiles, samples[floori(samples.size() * 0.95)]])
	if run.outcome != Run.Outcome.WON or peak > w._cap or (mode == Watch.ENDLESS and camps != 10):
		failures += 1
	var ref: WeakRef = weakref(run)
	run.queue_free()
	await process_frame
	await process_frame
	if ref.get_ref() != null:
		failures += 1
	print("CLEANUP nodes=%d static_mib=%.2f" % [get_node_count(), OS.get_static_memory_usage() / 1048576.0])
