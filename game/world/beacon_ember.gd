extends Node3D
## Solo wasteland only. Run advances this on the same clock as beacon charging.
const Objective = preload("res://game/world/lamp_objective.gd")
const Station = preload("res://game/world/lamp_station.gd")
const Director = preload("res://game/world/spawn_director.gd")
const Config = preload("res://game/content/combat_config.gd")
const Charger = preload("res://game/world/charger.gd")
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const Lang = preload("res://game/ui/language.gd")

@export_range(1, 99) var arrival_percent := 35
@export_range(1, 99) var impact_percent := 75
@export_range(1, 100) var bonus_percent := 20
@export_range(0.1, 10.0) var respite_seconds := 3.0
@export_range(0.0, 1.0) var reinforcement_rate := 0.35
@export_range(0.2, 2.0) var pickup_radius := 0.72
@export_range(0.2, 2.0) var pursuit_pickup_radius := 1.4
@export_range(0.4, 1.5) var pincer_warning_seconds := 0.8
@export_range(0.5, 3.0) var intercept_radius := 2.4
@export_range(1, 4) var intercept_multiplier := 4
@export_range(1, 6) var hard_intercept_multiplier := 5

var station: Station
var carrier_id := 0
var impact_id := 0
var pincer_started := false
var _pincer: Array[Node3D] = []
var _pincer_tick := 0
var ember: Node3D
var collected := false
var record := {
	"start": -1, "guide": -1, "leave": -1, "intercept": -1, "pickup": -1, "return": -1,
	"impact": -1, "wave": "", "lit": -1, "exits": 0, "returns": 0, "recalls": 0,
	"last_leave": -1, "last_return": -1,
}
var _outside := false
var _objective: Objective
var _director: Director
var _marker: Node3D
var _side: int
var _impact_angle: float
var _respite_left := 0
var _closed := false
var _retry_at := 0


func configure(objective: Objective, director: Director, seed_value: int) -> void:
	_objective = objective
	_director = director
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, &"beacon_ember"])
	_side = rng.randi_range(0, 31)
	_impact_angle = rng.randf_range(0.0, TAU)
	objective.recalled.connect(_on_recall)


func advance(player: Vector3, tick: int) -> void:
	if _closed or _objective.first_charge_station == 0:
		return
	if station == null:
		station = _objective.stations[_objective.first_charge_station - 1]
		record.start = tick
	if station.lit:
		close()
		return
	# Save the respite during the walk back. Recalling or switching still runs down the timer.
	if _objective.charging or not _objective.aligned or _objective.station != station:
		_respite_left = maxi(0, _respite_left - 1)
	var required := _objective.required_ticks()
	if carrier_id > 0 and not collected and ember == null:
		_update_intercept(player, tick)
	_track_ring(player, tick)
	var radius := pickup_radius
	if _outside and _objective.station == station and _objective.aligned and record.intercept >= 0:
		radius = maxf(radius, pursuit_pickup_radius)
	if ember != null and player.distance_squared_to(ember.position) <= radius * radius:
		collected = true
		record.pickup = tick
		ember.hide()
		ember.queue_free()
		ember = null
		_respite_left = ceili(respite_seconds * Engine.physics_ticks_per_second)
		_objective.add_charge(station, roundi(required * bonus_percent / 100.0))
	if not _pincer.is_empty() and tick >= _pincer_tick:
		for ring in _pincer:
			if _director.can_add_encounter_enemy(Config.CHASER):
				_director.add_chaser(ring.position)
		_clear_pincer()
	# Don't summon a wave at a different station if the player changes course.
	if _closed or station != _objective.station or not _objective.aligned or tick < _retry_at:
		return
	if not _objective.charging and tick != record.pickup:
		return
	if carrier_id == 0 and station.charged_ticks * 100 >= required * arrival_percent:
		var point := _entry(player, false)
		if point.is_finite():
			var carrier := _director.add_chaser(point)
			carrier_id = carrier.entity_id
			record.guide = tick
			_marker = _mark(carrier, true)
		else:
			_retry_at = tick + 6
	if impact_id == 0 and not pincer_started and station.charged_ticks * 100 >= required * impact_percent:
		var point := _entry(player, true)
		if point.is_finite():
			# Lock the available charge slot before the regular pursuit pass.
			var charger := _director.add_enemy(Config.CHARGER, point) as Charger
			impact_id = charger.entity_id
			charger.chase(player, 0.0)
		elif _director.can_add_encounter_enemy(Config.CHASER):
			_warn_pincer(player, tick)
		else:
			_retry_at = tick + 6
		if impact_id > 0 or pincer_started:
			record.impact = tick
			record.wave = "charge" if impact_id > 0 else "pincer"


func station_rate() -> float:
	return reinforcement_rate if _respite_left > 0 and station == _objective.station else 1.0


func return_to_lamp() -> bool:
	return (not _closed and collected and _objective.station == station
		and _objective.aligned and not _objective.charging and not _danger())


func _danger() -> bool:
	var impact := _director.enemy_at(impact_id) as Charger
	return not _pincer.is_empty() or (impact != null and impact.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING])


# A short pursuit opens the guide's guard. Keep spell targeting and reaction status independent.
func _update_intercept(player: Vector3, tick: int) -> void:
	var carrier := _director.enemy_at(carrier_id)
	if carrier == null or carrier.health <= 0:
		return
	var close_by := player.distance_squared_to(carrier.position) <= intercept_radius * intercept_radius
	var outside := _objective.station == station and _objective.aligned and not _objective.contains(player)
	# Hard's 81 HP guide otherwise survives an exposed 18-damage opening bolt.
	var exposed := hard_intercept_multiplier if _director.difficulty_id == Config.HARD else intercept_multiplier
	var multiplier := exposed if close_by and outside else 1
	if carrier.intercept_multiplier == multiplier:
		return
	carrier.intercept_multiplier = multiplier
	var label := _marker.get_node("Label") as Label3D
	label.modulate = Color("#ffda77") if multiplier == 1 else Color.WHITE
	label.text = Lang.t("引灯者") if multiplier == 1 else Lang.t("破绽 ×%d") % multiplier
	if multiplier > 1 and record.intercept < 0:
		record.intercept = tick


func on_defeat(id: int, point: Vector3) -> void:
	if _closed or carrier_id == 0 or id != carrier_id or collected or ember != null:
		return
	var limit := _director.arena_half_size - Vector2.ONE * Director.WALL_INSET
	# The moor has perimeter walls only. Knockback can put a death at the wall.
	ember = _mark(self, false)
	ember.position = Vector3(clampf(point.x, -limit.x, limit.x), 0.0, clampf(point.z, -limit.y, limit.y))


func _entry(player: Vector3, impact: bool) -> Vector3:
	if not _director.can_add_encounter_enemy(Config.CHARGER if impact else Config.CHASER):
		return Vector3.INF
	var camera := _director.camera
	var bounds := camera.get_viewport().get_visible_rect()
	var limit := _director.arena_half_size - Vector2.ONE * Director.WALL_INSET
	var actors := _director.get_children()
	for i in 32:
		var angle := (_impact_angle if impact else _side * TAU / 32.0) + i * TAU * 9.0 / 32.0
		var axis := Vector2.from_angle(angle)
		var point := player + Vector3(axis.x, 0, axis.y) * 4.6
		if impact:
			var screen := camera.unproject_position(to_global(point))
			if not bounds.grow(-28).has_point(screen) or not _clear_of_hud(screen / bounds.size):
				continue
		else:
			var rim := axis / maxf(absf(axis.x), absf(axis.y))
			var screen := bounds.get_center() + rim * bounds.size * Vector2(0.415, 0.355)
			if not _clear_of_hud(screen / bounds.size):
				continue
			var ray := camera.project_ray_normal(screen)
			var origin := camera.project_ray_origin(screen)
			point = to_local(origin - ray * (origin.y / ray.y))
			point.y = 0.0
			if point.distance_squared_to(player) < 16.0:
				continue
		if absf(point.x) > limit.x or absf(point.z) > limit.y:
			continue
		var clear := true
		for actor: Node3D in actors:
			if actor.position.distance_squared_to(point) < Director.SPAWN_SPACING ** 2:
				clear = false
				break
		if clear:
			return point
	return Vector3.INF


# Match the fixed combat viewport, including the space above a guide for its name.
func _clear_of_hud(uv: Vector2) -> bool:
	if uv.y < 0.25 or (uv.y < 0.45 and uv.x < 0.45):
		return false
	return uv.y < 0.67 or (uv.x > 0.24 and uv.x < 0.76)


func _warn_pincer(player: Vector3, tick: int) -> void:
	# Special caps are already occupied. Telegraph two ordinary flankers instead.
	var limit := _director.arena_half_size - Vector2.ONE * Director.WALL_INSET
	var available := mini(2, _director.population_cap() - _director.get_child_count())
	for i in 12:
		var angle := _impact_angle + (i % 2) * PI + floori(i / 2.0) * PI / 6.0
		var point := player + Vector3(cos(angle), 0, sin(angle)) * 3.2
		if absf(point.x) > limit.x or absf(point.z) > limit.y:
			continue
		var camera := _director.camera
		var uv := camera.unproject_position(to_global(point)) / camera.get_viewport().get_visible_rect().size
		if not Rect2(0.06, 0.1, 0.88, 0.78).has_point(uv) or not _clear_of_hud(uv):
			continue
		if not _pincer.is_empty() and point.distance_to(_pincer[0].position) < 4.0:
			continue
		var ring := _ring(self, 0.48, Color("#ff5042"))
		ring.position = point
		Fx.glow(ring, 1.35, Color("#ff4023")).position.y = 0.18
		_pincer.append(ring)
		if _pincer.size() == available:
			break
	pincer_started = not _pincer.is_empty()
	_pincer_tick = tick + ceili(pincer_warning_seconds * Engine.physics_ticks_per_second)


func _clear_pincer() -> void:
	for ring in _pincer:
		ring.hide()
		ring.queue_free()
	_pincer.clear()


func _ring(parent: Node3D, radius: float, color: Color) -> Node3D:
	var mark := Node3D.new()
	parent.add_child(mark)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.rings = 32
	torus.ring_segments = 6
	torus.inner_radius = radius
	torus.outer_radius = torus.inner_radius + 0.057
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	torus.material = mat
	ring.mesh = torus
	ring.position.y = 0.045
	mark.add_child(ring)
	return mark


func _mark(parent: Node3D, moving: bool) -> Node3D:
	var mark := _ring(parent, 0.41 if moving else 0.31, Color("#ff9d29"))
	var height := 1.04 if moving else 0.29
	Fx.glow(mark, 1.35, Color("#ff7618"), true).position.y = height
	var label := Label3D.new()
	label.name = "Label"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = height + 0.37
	label.text = Lang.t("引灯者") if moving else Lang.t("余烬 +%d%%") % bonus_percent
	label.modulate = Color("#ffda77")
	label.outline_modulate = Color("#431702")
	label.font_size = 40
	label.pixel_size = 0.0075
	label.outline_size = 11
	mark.add_child(label)
	return mark


# Show the gain on the progress line, so a simultaneous red-line warning stays readable.
func progress_hint() -> String:
	if _closed or station == null or _objective.station != station or not _objective.aligned:
		return ""
	var percent := floori(100.0 * station.charged_ticks / _objective.required_ticks())
	if _respite_left > 0:
		var title := Lang.t("守阵 %d%%  (+%d%%)") if _objective.charging else Lang.t("返阵 %d%%  (+%d%%)")
		return title % [percent, bonus_percent]
	if not _objective.charging:
		if not collected and (ember != null or _director.enemy_at(carrier_id) != null):
			return Lang.t("离圈保留  %d%%") % percent
		return Lang.t("返阵续充  %d%%") % percent
	return ""


func hint(player: Vector3) -> String:
	if _closed:
		return ""
	if not _pincer.is_empty():
		var sides := ""
		for ring in _pincer:
			sides += _arrow(player, ring.position)
		return Lang.t("%s 合围 · 避开红圈") % sides
	var impact := _director.enemy_at(impact_id) as Charger
	if impact != null and impact.phase in [Charger.Phase.WARNING, Charger.Phase.CHARGING]:
		return Lang.t("%s 冲锋 · 侧移躲红线") % _arrow(player, impact.position)
	if collected:
		if _respite_left > 0:
			if not _objective.aligned or _objective.station != station:
				return Lang.t("原灯台充能 +%d%%") % bonus_percent
			if not _objective.charging:
				return Lang.t("%s 返阵续充 · 增援减缓") % _arrow(player, _objective.lamp.position)
			return Lang.t("增援减缓 · 剩 %d 秒") % ceili(float(_respite_left) / Engine.physics_ticks_per_second)
		if not _objective.charging and not _objective.carrying and _objective.station == station:
			return Lang.t("%s 返阵续充") % _arrow(player, _objective.lamp.position)
	elif ember != null and _objective.station == station and _objective.aligned:
		return Lang.t("%s 拾取余烬 · 充能 +%d%%") % [_arrow(player, ember.position), bonus_percent]
	else:
		var carrier := _director.enemy_at(carrier_id)
		if carrier != null:
			var arrow := _arrow(player, carrier.position)
			if carrier.intercept_multiplier > 1:
				return Lang.t("%s 引灯者破绽 · 伤害 ×%d") % [arrow, carrier.intercept_multiplier]
			if _objective.station == station and _objective.aligned:
				return Lang.t("%s 守阵或离圈追击 · 余烬 +%d%%") % [arrow, bonus_percent]
	return ""


func _arrow(player: Vector3, target: Vector3) -> String:
	var diff := target - player
	if absf(diff.x) > absf(diff.z):
		return "→" if diff.x > 0.0 else "←"
	return "↓" if diff.z > 0.0 else "↑"


func _on_recall(_position: Vector3) -> void:
	# Replacing the lamp starts a new circle, even on the same station.
	if not _closed and station != null and station == _objective.station and _objective.aligned:
		record.recalls += 1
		_outside = false


func _track_ring(player: Vector3, tick: int) -> void:
	if carrier_id == 0 or not _objective.aligned or station != _objective.station:
		return
	var outside := not _objective.contains(player)
	if _outside == outside:
		return
	_outside = outside
	if outside:
		record.exits += 1
		record.last_leave = tick
		if record.leave < 0:
			record.leave = tick
	else:
		record.returns += 1
		record.last_return = tick
		if record.return < 0:
			record.return = tick


func on_lit(player: Vector3, tick: int) -> void:
	# The final charging tick can be the first tick back inside the field.
	_track_ring(player, tick)
	record.lit = tick
	close()


func summary() -> String:
	if carrier_id == 0:
		return ""
	var duration := Lang.t("未点亮")
	if record.lit >= 0:
		duration = Lang.t("%.1f 秒") % (float(record.lit - record.start + 1) / Engine.physics_ticks_per_second)
	return Lang.t("%d 号灯台 · %s · 离圈 %d 次 · %s") % [
		_objective.first_charge_station, duration, record.exits, Lang.t("已拾余烬" if collected else "未拾余烬")]


func close() -> void:
	_closed = true
	var carrier := _director.enemy_at(carrier_id)
	if carrier != null:
		carrier.intercept_multiplier = 1
	_clear_pincer()
	_respite_left = 0
	for mark in [_marker, ember]:
		if is_instance_valid(mark):
			mark.hide()
			mark.queue_free()
	_marker = null
	ember = null
