extends Button

const Lang = preload("res://game/ui/language.gd")
## App updates the detailed labels first. Collapse their parent only, so each
## level, the tutorial and the LAN replica keep their own instructions.

const Run = preload("res://game/run/run.gd")
const CityBattle = preload("res://game/world/city_battle.gd")
const Salt = preload("res://game/world/salt_arena.gd")
const INSET := 18.0

@onready var _app: Node = owner
@onready var _details: VBoxContainer = $"../Objective"
@onready var _action: Label = $Action
@onready var _time: Label = $Time
@onready var _warning: Label = $Warning
var _run_id := 0
var _right := false
var _pace := ""


func _ready() -> void:
	toggled.connect(_toggle_details)


func _toggle_details(expanded: bool) -> void:
	_details.visible = expanded
	queue_redraw()


func _draw() -> void:
	var center := Vector2(size.x - 18.0, size.y * 0.5)
	var y := 2.5 if button_pressed else -2.5
	draw_polyline(PackedVector2Array([center + Vector2(-5, y), center - Vector2(0, y),
		center + Vector2(5, y)]), Color("#ffda91"), 2.0, true)


func _process(_delta: float) -> void:
	var run := _app.active_run as Run
	visible = run != null and _app.return_button.visible
	if not visible:
		_details.hide()
		return
	if _run_id != run.get_instance_id():
		_run_id = run.get_instance_id()
		_right = false
		button_pressed = false
	_details.visible = button_pressed
	_update_timer(run)
	_action.text = Lang.t("收起目标进度") if button_pressed else _instruction(run)
	_warning.text = "" if button_pressed else _alert(run)
	_warning.visible = not _warning.text.is_empty()
	_place(run)


func _update_timer(run: Run) -> void:
	# The LAN snapshot carries wave_hint but not the host's spawn rate.
	var pace := "" if button_pressed or run.boss_spawned or run.elite_wave_started else run._director.wave_hint
	if pace != _pace:
		_pace = pace
		var extra := 0.0 if pace.is_empty() else 16.0 * pace.length() + 8.0
		size.x = 296.0 + extra
		_time.offset_left = -82.0 - extra
		_action.offset_right = -83.0 - extra
	var seconds := run.remaining_seconds()
	if run.watch:
		seconds = floori(float(run.elapsed_ticks) / Engine.physics_ticks_per_second)
	_time.text = ("" if pace.is_empty() else pace + "  ") + "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _instruction(run: Run) -> String:
	if run.city_lab != null and not run.full_level:
		return _app.objective_hint.text
	if run.surf_lab != null and not run.full_level:
		return run.surf_lab.progress_text()
	if run.ferry_lab != null and not run.full_level:
		return run.ferry_lab.progress_text()
	if run.mine_lab != null and not run.full_level:
		return run.mine_lab.progress_text()
	if run.watch:
		return _app.objective_hint.text
	var objective := run.objective
	if run.beacon_ember != null:
		var progress := run.beacon_ember.progress_hint()
		if not progress.is_empty():
			return progress
	var hint: String = _app.objective_hint.text
	if not _app.objective_hint.visible:
		# The first trial uses its ability line to explain movement and lamp input.
		hint = _app.ability_hint.text
		if not objective.carrying and not objective.aligned and hint.contains("·"):
			return hint.get_slice("·", 1).strip_edges()
	elif run.ferry != null and run.ferry.beam.remaining > 0:
		return hint.replace(" · ", " ")
	elif run.city != null and not run.boss_spawned and objective.carrying:
		if objective.near_station or _app.ability_hint.text.begins_with(Lang.t("队友持灯")):
			hint = _app.ability_hint.text
	elif objective.charging and not run.boss_spawned and run.city == null and run.salt == null:
		hint = Lang.t("守住灯阵  %d%%") % floori(100.0 * objective.charged_ticks / objective.required_ticks())
	# English uses more, narrower glyphs. Keep the input prompt when it fits.
	if Lang.english and hint.contains("·"):
		if hint.length() <= 21:
			return hint
		var prompt := hint.get_slice("·", 1).strip_edges()
		if prompt.begins_with("Tap ") or prompt.begins_with("Space "):
			return prompt
		return hint.get_slice("·", 0).strip_edges()
	if hint.length() > 13 and hint.contains("·") and not hint.begins_with("WASD"):
		hint = hint.get_slice("·", 0).strip_edges()
	return hint


func _alert(run: Run) -> String:
	if not run.full_level and (run.mine_lab != null or run.ferry_lab != null or run.surf_lab != null or run.city_lab != null):
		return _app.ability_hint.text
	if run.full_level and not run.boss_spawned:
		if run.fireflies != null and run.fireflies.visible:
			return _app.ability_hint.text
		if run.surf_lab != null and run.surf_lab.rally_active():
			return _app.ability_hint.text
		if run.ferry_lab != null and (run.ferry_lab._pad.visible or run.ferry_lab._warning()):
			return _app.ability_hint.text
		if run.mine_lab != null and run.mine_lab.visible and not run.objective.carrying and run.mine.is_junction_socket(run.objective.lamp.position):
			return _app.ability_hint.text if _app.ability_hint.visible else ""
		if run.city_lab != null:
			return _app.ability_hint.text
	if run.beacon_ember != null:
		return run.beacon_ember.hint(run._player.position)
	if run.watch:
		return _app.ability_hint.text
	# Keep timed hazards visible even when the full station report is closed.
	if run.salt != null and run.salt.phase in [Salt.Phase.WARNING, Salt.Phase.FLOOD]:
		return _app.ability_hint.text
	if run.city != null:
		var battle := run.city.battle
		if run.city.locked_in():
			return _app.ability_hint.text
		if battle.action != CityBattle.REST or battle.smith_position.is_finite():
			if run.objective.charging and run.city.preview().is_empty():
				return _app.ability_hint.text
			return _app.station_report.text
	if run.boss_spawned:
		return _app.ability_hint.text
	if run.setup.contract == Run.RunSetup.VIGIL and run.elapsed_ticks < run.vigil_hint_until:
		return Lang.t("裂壳 · 每 2 秒转向，绕背增伤")
	if run.setup.contract == Run.RunSetup.REVERSE and run.salt.phase == Salt.Phase.IDLE and run.elapsed_ticks < 240:
		return Lang.t("逆流 · 首潮方向对调")
	if run.setup.contract == Run.RunSetup.BANKS and run.objective.lit_count < 2:
		if run.objective.station.locked or (not run.objective.carrying and run.objective.station.lit):
			return _app._banks_hint()
	return ""


func _place(run: Run) -> void:
	var top := 80.0
	if run.city != null and not run.city.locked_in() and not button_pressed:
		top = 138.0 if run.setup.journey else 172.0
	var stack := size
	if button_pressed:
		_details.reset_size()
		stack.x = maxf(stack.x, _details.size.x)
		stack.y += _details.size.y + 3.0
	elif _warning.visible:
		stack.y += _warning.size.y + 3.0
	var left := Rect2(Vector2(INSET, top), stack)
	# Use the local actor on both host and replica. A wider return margin
	# prevents the panel flickering between sides as the camera follows.
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var feet := camera.unproject_position(run._player.global_position)
		var actor := Rect2(feet - Vector2(30, 70), Vector2(60, 85))
		_right = left.grow(46.0 if _right else 10.0).intersects(actor)
	var edge := get_parent_area_size().x - INSET
	position = Vector2(edge - size.x if _right else INSET, top)
	if not run.watch and run.level_id == Run.RunSetup.WASTELAND and run.full_level and not button_pressed and not _right and camera:
		# The first lamp sits directly under the usual top-left panel at spawn.
		var station := camera.unproject_position(run.objective.stations[0].global_position)
		if left.grow(26.).has_point(station):
			var middle := Rect2(Vector2((get_parent_area_size().x-size.x)*.5,top),stack)
			var feet := camera.unproject_position(run._player.global_position)
			if not middle.grow(40.).has_point(feet):
				position = middle.position
	if button_pressed:
		_details.position = Vector2(edge - _details.size.x if _right else INSET, top + size.y + 3.0)
