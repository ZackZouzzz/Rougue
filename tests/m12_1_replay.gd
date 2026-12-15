extends SceneTree
## Play the opening of each launch week twice on the same host. No grants or forced kills.
const App = preload("res://game/app/app.gd")
const Weekly = App.Weekly
const Run = App.Run
var failures := 0


func _initialize() -> void:
	_compare.call_deferred()


func _compare() -> void:
	for week in 6:
		var first := await _play(week)
		var retry := await _play(week)
		print("REPLAY ", Weekly.monday(week), " ", first, " identical=", retry == first)
		if retry != first or first.ticks < 300 or first.enemies_seen == 0:
			failures += 1
			push_error("Replay mismatch or no combat in week %d" % week)
	OS.delay_msec(150)
	print("M12.1 replay finished with %d failure(s)." % failures)
	quit(failures)


func _play(week: int) -> Dictionary:
	var setup := Weekly.make_setup(week)
	var run := App.LEVEL_SCENES[setup.level_id].instantiate() as Run
	run.setup = setup
	root.add_child(run)
	var trace := PackedStringArray()
	var seen := 0
	var cards := PackedStringArray()
	while run.elapsed_ticks < 1800 and run.outcome == Run.Outcome.ACTIVE:
		var p := run.progression
		while p.offer_id:
			var id := p.offer_options[0]
			cards.append(String(id))
			if not run.choose_upgrade(p.offer_id, id):
				failures += 1
				break
			p.open_next_offer()
		if run.events.kind != "":
			run.events.choose(run, run.events.ticket, "skip")
		var angle := run.elapsed_ticks * 0.014
		var offset := Vector3(cos(angle) * 4.4, 0, sin(angle) * 3.8) - run._player.position
		run.touch_movement = Vector2(offset.x, offset.z).limit_length()
		await physics_frame
		seen = maxi(seen, run.enemy_count())
		if run.elapsed_ticks % 60 == 0:
			var states := PackedStringArray()
			for enemy in run._director.get_children():
				states.append("%s@%.3f,%.3f/%d" % [enemy.config_id, enemy.position.x, enemy.position.z, enemy.health])
			trace.append(",".join(states))
	var summary := {"ticks": run.elapsed_ticks, "hp": run.health.current_health, "kills": run.defeated_count,
		"enemies_seen": seen, "cards": cards, "trace": "|".join(trace).sha256_text()}
	run.queue_free()
	await process_frame
	return summary
