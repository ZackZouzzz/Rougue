extends Node

const Run = preload("res://game/run/run.gd")
const FULL_RUN = preload("res://game/run/full_run.tscn")
const ENEMIES := 200
const BOLTS := 300
const SPAWN_SEED := 9413

var _run: Run
var _director: Node3D
var _rng := RandomNumberGenerator.new()
var _frame_us: Array[int] = []
var _previous_frame := 0
var _started_at := 0
var _maximum_enemies := 0
var _maximum_bolts := 0
var _duration := 120
var _diagnostics := false
var _window_us: Array[int] = []
var _physics_us: Array[int] = []
var _window_started := 0
var _draw_calls := 0
var _peak_calls := 0
var _tick_started_us := 0
var _batch_us := 0
var _step_count := 0
var _longest_step_us := 0
var _before_draw_us := 0
var _after_draw_us := 0
var _trace: Array[PackedInt64Array] = []


func _ready() -> void:
	_run = FULL_RUN.instantiate() as Run
	add_child(_run)
	_director = _run.get_node("Enemies")
	_director.enabled = false
	_run.combat.auto_cast = false
	_run.health.protection_ticks = 1000000
	_run.progression.level = 1000000
	_run.time_limit_seconds = 0
	_rng.seed = SPAWN_SEED
	_started_at = Time.get_ticks_msec()
	_window_started = _started_at
	_diagnostics = OS.get_environment("ROUGUE_STRESS_DIAGNOSTICS") == "1"
	set_physics_process(_diagnostics)
	if _diagnostics:
		# Finish each measurement after Run has processed the same physics tick.
		process_physics_priority = 100
		RenderingServer.frame_pre_draw.connect(_before_draw)
		RenderingServer.frame_post_draw.connect(_after_draw)
	if OS.has_environment("ROUGUE_STRESS_SECONDS"):
		_duration = maxi(1, int(OS.get_environment("ROUGUE_STRESS_SECONDS")))
	get_tree().physics_frame.connect(_fill)


func _fill() -> void:
	if _diagnostics:
		_tick_started_us = Time.get_ticks_usec()
	for index in range(_director.get_child_count(), ENEMIES):
		_director.add_chaser(Vector3(_rng.randf_range(-11.8, 11.8), 0.0, _rng.randf_range(-7.1, 7.1)))
	for index in range(_run.combat.bolts.get_child_count(), BOLTS):
		var direction := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0.0, TAU))
		var origin := Vector3(_rng.randf_range(-11.0, 11.0), 0.0, _rng.randf_range(-6.8, 6.8))
		_run.combat._launch_bolt(origin, direction)
	_maximum_enemies = maxi(_maximum_enemies, _director.get_child_count())
	_maximum_bolts = maxi(_maximum_bolts, _run.combat.bolts.get_child_count())


func _physics_process(_delta: float) -> void:
	if _tick_started_us == 0:
		return
	var step_us := Time.get_ticks_usec() - _tick_started_us
	_batch_us += step_us
	_step_count += 1
	_longest_step_us = maxi(_longest_step_us, step_us)
	_tick_started_us = 0


func _before_draw() -> void:
	_before_draw_us = Time.get_ticks_usec()


func _after_draw() -> void:
	_after_draw_us = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _previous_frame > 0 and _run.elapsed_ticks >= 120:
		_frame_us.append(now - _previous_frame)
		if _diagnostics:
			# The draw between two _process calls belongs to the earlier frame.
			# Keep missing draw callbacks distinct from a zero-duration draw.
			var drawn := _before_draw_us >= _previous_frame and _after_draw_us >= _before_draw_us
			_trace.append(PackedInt64Array([now - _previous_frame, _run.elapsed_ticks, _step_count,
				_batch_us, _longest_step_us, _before_draw_us - _previous_frame if drawn else -1,
				_after_draw_us - _before_draw_us if drawn else -1, int(get_window().has_focus()),
				get_window().mode, _run.progression.drop_count()]))
			_sample_window(now - _previous_frame)
	_batch_us = 0
	_step_count = 0
	_longest_step_us = 0
	_previous_frame = now
	var real_seconds := (Time.get_ticks_msec() - _started_at) / 1000.0
	if _run.elapsed_ticks < (_duration + 2) * 60 and real_seconds < (_duration + 2) * 2:
		return
	var path := OS.get_environment("ROUGUE_STRESS_RESULT")
	if _diagnostics and not path.is_empty():
		var trace := FileAccess.open(path + ".trace.csv", FileAccess.WRITE)
		if trace:
			trace.store_line("frame_us,tick,steps,physics_batch_us,max_step_us,before_draw_us,draw_us,focused,window_mode,drops")
			for row in _trace:
				trace.store_line("%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % Array(row))
			trace.close()
		var samples := FileAccess.open(path + ".us.csv", FileAccess.WRITE)
		if samples:
			samples.store_line("frame_us")
			for length_us in _frame_us:
				samples.store_line(str(length_us))
			samples.close()
	_frame_us.sort()
	var report := {
		"spawn_seed": SPAWN_SEED, "display": DisplayServer.get_name(),
		"release": OS.has_feature("release"), "physics_hz": Engine.physics_ticks_per_second,
		"vsync_disabled": DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED,
		"complete": _run.elapsed_ticks >= (_duration + 2) * 60,
		"requested_seconds": _duration, "warmup_seconds": 2,
		"sampled_sim_seconds": maxi(0, _run.elapsed_ticks - 120) / 60.0,
		"p50_ms": _percentile(0.50), "p95_ms": _percentile(0.95), "p99_ms": _percentile(0.99),
		"peak_draw_calls": maxi(_peak_calls, _draw_calls), "memory": OS.get_static_memory_usage(),
		"frames": _frame_us.size(), "simulated_seconds": _run.elapsed_ticks / 60.0,
		"drops": _run.progression.drop_count(), "drop_nodes": _run.progression.get_child_count(),
		"real_seconds": real_seconds, "max_enemies": _maximum_enemies, "max_bolts": _maximum_bolts,
		"resolution": str(get_window().size), "engine": Engine.get_version_info().string,
	}
	var output := JSON.stringify(report)
	if not path.is_empty():
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_string(output)
	print(output)
	# Let the mixer release the map stream after timing has finished.
	get_tree().physics_frame.disconnect(_fill)
	_run.free()
	OS.delay_msec(160)
	get_tree().quit()


func _percentile(fraction: float) -> float:
	return _percentile_of(_frame_us, fraction)


func _sample_window(frame_time: int) -> void:
	_window_us.append(frame_time)
	_physics_us.append(roundi(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000000))
	_draw_calls = maxi(_draw_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	var now := Time.get_ticks_msec()
	if now - _window_started < 5000:
		return
	_peak_calls = maxi(_peak_calls, _draw_calls)
	_window_us.sort()
	_physics_us.sort()
	print("sample sec=%.1f frames=%d frame p50/p95/max=%.2f/%.2f/%.2f ms physics p95=%.2f ms max draw calls=%d drops=%d" % [
		(now - _started_at) / 1000.0, _window_us.size(), _percentile_of(_window_us, 0.50),
		_percentile_of(_window_us, 0.95), _window_us.back() / 1000.0, _percentile_of(_physics_us, 0.95),
		_draw_calls, _run.progression.drop_count()])
	_window_started = now
	_window_us.clear()
	_physics_us.clear()
	_draw_calls = 0


func _percentile_of(sorted_samples: Array[int], fraction: float) -> float:
	if sorted_samples.is_empty():
		return -1.0
	return sorted_samples[ceili(sorted_samples.size() * fraction) - 1] / 1000.0
