extends Node

const Run = preload("res://game/run/run.gd")
const FULL_RUN = preload("res://game/run/full_run.tscn")
const ENEMIES := 200
const BOLTS := 300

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


func _ready() -> void:
	_run = FULL_RUN.instantiate() as Run
	add_child(_run)
	_director = _run.get_node("Enemies")
	_director.enabled = false
	_run.combat.auto_cast = false
	_run.health.protection_ticks = 1000000
	_run.progression.level = 1000000
	_run.time_limit_seconds = 0
	_rng.seed = 9413
	_started_at = Time.get_ticks_msec()
	_window_started = _started_at
	_diagnostics = OS.get_environment("ROUGUE_STRESS_DIAGNOSTICS") == "1"
	if OS.has_environment("ROUGUE_STRESS_SECONDS"):
		_duration = maxi(1, int(OS.get_environment("ROUGUE_STRESS_SECONDS")))
	get_tree().physics_frame.connect(_fill)


func _fill() -> void:
	for index in range(_director.get_child_count(), ENEMIES):
		_director.add_chaser(Vector3(_rng.randf_range(-11.8, 11.8), 0.0, _rng.randf_range(-7.1, 7.1)))
	for index in range(_run.combat.bolts.get_child_count(), BOLTS):
		var direction := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf_range(0.0, TAU))
		var origin := Vector3(_rng.randf_range(-11.0, 11.0), 0.0, _rng.randf_range(-6.8, 6.8))
		_run.combat._launch_bolt(origin, direction)
	_maximum_enemies = maxi(_maximum_enemies, _director.get_child_count())
	_maximum_bolts = maxi(_maximum_bolts, _run.combat.bolts.get_child_count())


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _previous_frame > 0 and _run.elapsed_ticks >= 120:
		_frame_us.append(now - _previous_frame)
		if _diagnostics:
			_sample_window(now - _previous_frame)
	_previous_frame = now
	var real_seconds := (Time.get_ticks_msec() - _started_at) / 1000.0
	if _run.elapsed_ticks < (_duration + 2) * 60 and real_seconds < (_duration + 2) * 2:
		return
	var path := OS.get_environment("ROUGUE_STRESS_RESULT")
	if _diagnostics and not path.is_empty():
		var samples := FileAccess.open(path + ".us.csv", FileAccess.WRITE)
		if samples:
			samples.store_line("frame_us")
			for length_us in _frame_us:
				samples.store_line(str(length_us))
			samples.close()
	_frame_us.sort()
	var report := {
		"p50_ms": _percentile(0.50), "p95_ms": _percentile(0.95), "p99_ms": _percentile(0.99),
		"peak_draw_calls": _peak_calls, "memory": OS.get_static_memory_usage(),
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
