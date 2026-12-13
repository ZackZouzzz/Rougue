extends Node
## Four moving casters over 200 durable targets. Same host simulation, no network traffic.
const Run = preload("res://game/run/run.gd")
const Setup = preload("res://game/run/run_setup.gd")
const Salt = preload("res://game/run/salt_run.tscn")
var run: Run
var frames: Array[int] = []
var previous := 0
var peak_tracks := 0


func _ready() -> void:
	run = Salt.instantiate()
	run.setup = Setup.new(Setup.SALT_LAB, 8042, {1: {}, 2: {}, 3: {}, 4: {}})
	run.is_hosted = true
	add_child(run)
	run._director.enabled = false
	run._player.position = Vector3.ZERO
	run.request_lamp_toggle()
	for id in run.party.members:
		var member := run.party.members[id]
		member.actor.position = Vector3.ZERO
		member.health.protection_ticks = 999999
		for i in 3:
			member.progress.grant_upgrade(&"upg_bright_lantern")
	var rng := RandomNumberGenerator.new()
	rng.seed = 8042
	for i in 200:
		var target := run._director.add_chaser(Vector3(rng.randf_range(-2.8, 2.8), 0, rng.randf_range(-2.8, 2.8)))
		target.move_speed = 0
		target.health = 999999
	get_tree().physics_frame.connect(_steer)


func _steer() -> void:
	var count := 0
	for id in run.party.members:
		var member := run.party.members[id]
		var angle := run.elapsed_ticks / 60.0 + id * TAU / 4
		var goal := Vector3(cos(angle), 0, sin(angle)) * 2.0
		var delta := goal - member.actor.position
		var direction := (Vector2(delta.x, delta.z) * 8.0).limit_length()
		member.updated_at = run.elapsed_ticks
		member.movement = direction
		if id == 1:
			run.touch_movement = direction
		count += member.combat.elemental.wake.tracks.size()
	peak_tracks = maxi(peak_tracks, count)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if previous > 0 and run.elapsed_ticks >= 120:
		frames.append(now - previous)
	previous = now
	if run.elapsed_ticks < 32 * 60:
		return
	frames.sort()
	var hits := 0
	var freezes := 0
	for member in run.party.members.values():
		hits += member.combat.elemental.wake.hits
		freezes += member.combat.elemental.wake.freezes
	var report := JSON.stringify({"frames": frames.size(), "peak_tracks": peak_tracks, "hits": hits,
		"freezes": freezes, "resolution": str(get_window().size),
		"p95_ms": frames[ceili(frames.size() * 0.95) - 1] / 1000.0})
	print(report)
	var path := OS.get_environment("ROUGUE_STRESS_RESULT")
	if not path.is_empty():
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(report)
	get_tree().quit()
