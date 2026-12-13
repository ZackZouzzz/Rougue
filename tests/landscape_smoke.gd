extends SceneTree
## Exercise the same PackedScenes as the menu, without touching profiles or party input.

const Landscape = preload("res://game/world/landscapes/landscape.gd")
const LEVELS := ["full", "ferry", "mine", "salt", "city"]
const LANDMARKS := ["Thorn", "LightHouse", "Fan", "Sails", "OwlGate"]
var failures := 0


func _initialize() -> void:
	_verify.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _verify() -> void:
	for i in LEVELS.size():
		var run = load("res://game/run/%s_run.tscn" % LEVELS[i]).instantiate()
		root.add_child(run)
		run.set_physics_process(false)
		var arena := run.get_node("Arena") as Landscape
		_check(arena.scenery.has_node(LANDMARKS[i]), LEVELS[i] + " landmark")
		_check(arena.scenery.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"Decorative geometry should not block play")
		for station in run.objective.stations:
			_check(station.has_node("LanternPlinth"), "Missing beacon in " + LEVELS[i])
		if run.ferry:
			var bridge := arena.scenery.get_node("SpanWest") as Node3D
			_check(bridge.rotation.z > .8, "Bridge starts raised")
			run.objective.stations[0].lit = true
			run.ferry.sync_objective()
			await create_timer(.34).timeout
			_check(absf(bridge.rotation.z) < .01 and run.ferry._deck.visible, "Both deck and joint released")
		if run.salt:
			var hz := Engine.physics_ticks_per_second
			run.salt.sync_start(0, 1, false, 9 * hz)
			_check(run.salt._spray.visible and run.salt._spray.position.z < -1.45, "North tide warning")
			run.salt.advance(12 * hz)
			_check(run.objective.stations[1].submerged and is_equal_approx(run.salt._spray.position.z, -1.45),
				"Foam must stop at the high ground")
			run.salt.advance(16 * hz)
			_check(not run.salt._spray.visible, "Foam clears in calm water")
		if run.city:
			run.objective.stations[0].lit = true
			run.objective.lit_count = 1
			run.objective.station_lit.emit(run.objective.stations[0])
			_check(run.city._floor.get_shader_parameter("links") == Vector4(0,1,1,1),
				"Only the cut district loses its inlay")
		var music := run.get_node_or_null("CityMusic") as AudioStreamPlayer
		var playback: WeakRef
		if music and music.playing:
			playback = weakref(music.get_stream_playback())
		run.free()
		await process_frame
		if playback:
			# The audio thread drains in real time, even when fixed-fps simulation runs faster.
			var deadline := Time.get_ticks_msec() + 1000
			while playback.get_ref() and Time.get_ticks_msec() < deadline:
				OS.delay_msec(5)
				await process_frame
			_check(playback.get_ref() == null, "City music released on arena exit")
	print("Landscape smoke finished with %d failure(s)." % failures)
	quit(1 if failures else 0)
