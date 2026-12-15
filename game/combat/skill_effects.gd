extends RefCounted
## Per-caster state. All timers use the battle clock. No wall-clock timers or shared RNG.
const Config = preload("res://game/content/combat_config.gd")
const Chaser = preload("res://game/world/chaser.gd")
const Wake = preload("res://game/combat/frost_wake.gd")
const Lang = preload("res://game/ui/language.gd")
const BLUE := Color("#72caff")
const ICE := Color("#99efff")
const JADE := Color("#6efec5")
const FusionEffects = preload("res://game/combat/fusion_effects.gd")
var fusion: FusionEffects
var owned: Dictionary
var hz := Engine.physics_ticks_per_second
var ignited := 0
var frozen := 0
var freeze_scale := 1.0
var longest_chain := 0
var charge := 0.0
var ultimates := 0
var shield := false
var _shield_wait := 0
var _last := Vector3.INF
var _heading := Vector3.FORWARD
var _moving := 0
var _due := {}
var _marked_deaths: Array[Vector3] = []
var _frozen_deaths: Array[Vector3] = []
var _resolving := false
var _trail: Array[Dictionary] = []
var _trail_end := Vector3.INF
var _ice_surface: Wake
var _echo_distance := 0.0
var _chime_distance := 0.0
var _winds: Array[Dictionary] = []
var _blades: Array[MeshInstance3D] = []


func _init(stacks: Dictionary) -> void:
	owned = stacks
	fusion = FusionEffects.new(stacks)


func _ready_at(id: StringName, tick: int, interval: int) -> bool:
	if not owned.has(id):
		return false
	if not _due.has(id):
		_due[id] = tick + interval
	if tick < _due[id]:
		return false
	_due[id] = tick + interval
	return true


func speed_factor() -> float:
	return 1.0 + (0.08 if owned.has(&"wind_speed") else 0.0) + (0.12 if _moving >= 2 * hz and owned.has(&"wind_stride") else 0.0)


func block() -> bool:
	if not shield:
		return false
	shield = false
	_shield_wait = 6 * hz
	return true


func advance(magic, tick: int, point: Vector3) -> void:
	var travel := 0.0 if not _last.is_finite() else point.distance_to(_last)
	if travel > 0.6:
		travel = 0.0
		_trail_end = Vector3.INF
	if travel > 0.0001:
		_heading = _last.direction_to(point)
		_moving += 1
	else:
		_moving = 0
	_last = point
	if owned.is_empty():
		return
	if _ready_at(&"book_wick", tick, 8 * hz) and not shield:
		shield = true
		magic._owner.show_combat_ring(point, 1.1, JADE, 0.5, Lang.t("守夜余辉"))
	if _ready_at(&"chapter_dawn", tick, 5 * hz):
		magic._owner.show_combat_ring(point, 4.0, Color("#ffda90"), 0.55, Lang.t("永夜破晓"), &"solar_gold")
		for target in magic._nearby(point, 4.0):
			magic._owner._resolve_hit(target, 36)
	if owned.has(&"volt_shock"):
		_lightning(magic, tick, point, travel)
	if _ready_at(&"ice_age", tick, 6 * hz):
		ultimates += 1
		magic._owner.show_combat_ring(point, 5.0, ICE, 0.65, Lang.t("冰河时代"), &"frost_gold")
		for enemy in magic._nearby(point, 5.0):
			_freeze(enemy, roundi(1.5 * hz))
	if owned.has(&"ice_steps"):
		_footprints(magic, tick, point, travel)
	if owned.has(&"wind_pressure"):
		_wind(magic, tick, point, travel)


func _lightning(magic, tick: int, point: Vector3, travel: float) -> void:
	if owned.has(&"chapter_rod"):
		if magic._objective.carrying:
			_due.erase(&"chapter_rod")
		elif _ready_at(&"chapter_rod", tick, 2 * hz):
			var lamp: Vector3 = magic._objective.lamp.position
			var targets: Array = magic._nearby(lamp, 3.0)
			for target in targets.slice(0, 3):
				magic._owner.show_lightning(lamp + Vector3.UP, target.position, BLUE)
				magic._owner._resolve_hit(target, 16)
	if _ready_at(&"volt_guard", tick, 3 * hz):
		magic._owner.show_combat_ring(point, 2.8, BLUE, 0.36, "", &"volt_pulse")
		for enemy in magic._nearby(point, 2.8):
			enemy.push_away_from(point, 4.0)
			magic._owner._resolve_hit(enemy, 14)
	if _ready_at(&"volt_storm", tick, (3 if owned.has(&"book_storm") else 4) * hz):
		var groups := {}
		var most := 0
		var center := point
		for enemy in magic._nearby(point, 7.0):
			var cell := Vector2i(floori(enemy.position.x / 2.5), floori(enemy.position.z / 2.5))
			var count := int(groups.get(cell, 0)) + 1
			groups[cell] = count
			if count > most:
				most = count
				center = enemy.position
		if most:
			magic._owner.show_lightning(center + Vector3.UP * 4, center, BLUE)
			magic._owner.show_combat_ring(center, 2.5, BLUE, 0.38, "", &"volt_pulse")
			for enemy in magic._nearby(center, 2.5):
				magic._owner._resolve_hit(enemy, 22)
	if not owned.has(&"volt_avatar"):
		return
	charge = minf(12.0, charge + travel)
	if charge >= 12.0 and tick % 6 == 0:
		var targets: Array = magic._nearby(point, 6.0)
		if targets.is_empty():
			return
		charge = 0.0
		ultimates += 1
		magic._owner.show_combat_ring(point, 6.0, BLUE, 0.48, Lang.t("雷神降临"), &"volt_pulse")
		for enemy in targets.slice(0, 10):
			magic._owner.show_lightning(point, enemy.position, BLUE)
			magic._owner._resolve_hit(enemy, 32)


func needle_hit(enemy: Chaser) -> float:
	if not owned.has(&"ice_cold"):
		return 0.0
	var s := enemy.status
	var bonus := 5.0 if s.cold_ticks > 0 else 0.0
	s.cold_hits = s.cold_hits + 1 if s.cold_ticks > 0 else 1
	s.cold_ticks = 3 * hz
	if s.cold_hits >= 2 and owned.has(&"ice_freeze"):
		s.cold_hits = 0
		_freeze(enemy, hz)
		if owned.has(&"ice_shatter") and enemy.config_id != Config.GATEKEEPER:
			bonus += 16.0
	return bonus


func count_ignite(enemy: Chaser) -> void:
	if not enemy.status.counted_ignite:
		enemy.status.counted_ignite = true
		ignited += 1


func _freeze(enemy: Chaser, ticks: int) -> void:
	if enemy.config_id == Config.GATEKEEPER:
		enemy.status.frost_slow_ticks = maxi(ticks, enemy.status.frost_slow_ticks)
	else:
		if not enemy.status.counted_freeze:
			enemy.status.counted_freeze = true
			frozen += 1
		if owned.has(&"book_ice"):
			ticks += roundi(0.5 * hz)
		enemy.status.freeze_ticks = maxi(roundi(ticks * freeze_scale), enemy.status.freeze_ticks)
	enemy.update_status_marks()


func _footprints(magic, tick: int, point: Vector3, travel: float) -> void:
	if not _trail_end.is_finite():
		_trail_end = point
	if travel > 0 and _trail_end.distance_squared_to(point) >= 0.36:
		if not _ice_surface:
			_ice_surface = Wake.new(magic._owner)
		var radius := 1.0 if owned.has(&"ice_domain") else 0.5
		var path := PackedVector3Array([_trail_end, point])
		_trail.append({"a": _trail_end, "b": point, "r": radius, "mesh": _ice_surface.draw_track(path, radius),
			"end": tick + (3 if owned.has(&"ice_trail") else 2) * hz})
		_trail_end = point
	while not _trail.is_empty() and _trail[0].end <= tick:
		var old: Dictionary = _trail.pop_front()
		if is_instance_valid(old.mesh):
			old.mesh.queue_free()
	if tick % 6 != 0 or _trail.is_empty():
		return
	for enemy: Chaser in magic._enemies:
		if enemy.health <= 0 or enemy.is_queued_for_deletion():
			continue
		for f in _trail:
			if enemy.position.distance_squared_to(f.b) > 4.0:
				continue
			var near := Geometry3D.get_closest_point_to_segment(enemy.position, f.a, f.b)
			if enemy.position.distance_squared_to(near) > f.r * f.r or enemy.blocks_spell_from(near):
				continue
			enemy.status.chill(18, 0.5 if owned.has(&"ice_domain") else 0.7)
			var damage := (4 if owned.has(&"ice_trail") else 0) + (4 if owned.has(&"chapter_rime") else 0)
			if damage > 0 and tick >= enemy.status.trail_ready:
				enemy.status.trail_ready = tick + roundi(hz * 0.5)
				magic._owner._resolve_hit(enemy, damage)
			break


func pull(magic, center: Vector3) -> void:
	var tick: int = magic._combat_ticks
	if not owned.has(&"wind_pull") or tick < int(_due.get(&"pull", 0)):
		return
	_due[&"pull"] = tick + roundi(0.4 * hz)
	var radius := 3.0 if owned.has(&"wind_gather") else 1.8
	if owned.has(&"book_wind"):
		radius += 1.0
	for enemy in magic._nearby(center, radius):
		if enemy.config_id != Config.GATEKEEPER and enemy.position != center:
			enemy.push_away_from(center, -3.5)
	if owned.has(&"wind_vortex"):
		_winds.append({"point": center, "radius": radius, "end": tick + 2 * hz, "kind": &"vortex"})
	elif owned.has(Config.Skills.Fusion.TWISTER):
		# Pull is the recipe prerequisite. Even without Twister it leaves a potential ignition point.
		_winds.append({"point": center, "radius": radius, "end": tick + 2 * hz, "kind": &"spark"})
	magic._owner.show_combat_ring(center, radius, JADE, 0.35)


func _wind(magic, tick: int, point: Vector3, travel: float) -> void:
	if owned.has(&"chapter_chime"):
		_chime_distance += travel
		if _chime_distance >= 6.0:
			_chime_distance -= 6.0
			magic._owner.show_combat_ring(point, 2.5, JADE, 0.4, Lang.t("环风铃"))
			for target in magic._nearby(point, 2.5):
				target.push_away_from(point, 3.0)
				magic._owner._resolve_hit(target, 12)
	if owned.has(&"wind_orbit"):
		_orbit(magic, point, tick)
	if owned.has(&"wind_shield") and not shield:
		_shield_wait -= 1
		if _shield_wait <= 0:
			shield = true
			magic._owner.show_combat_ring(point, 1.1, JADE, 0.5, Lang.t("风盾就绪"))
	if owned.has(&"wind_echo"):
		_echo_distance += travel
		if _echo_distance >= 2:
			_echo_distance -= 2.0
			_winds.append({"point": point, "radius": 1.7, "end": tick + roundi(0.6 * hz), "kind": &"echo"})
			magic._owner.show_combat_ring(point, 1.7, JADE, 0.6)
	if _ready_at(&"wind_eye", tick, 6 * hz):
		ultimates += 1
		var center := point + _heading * 1.8
		_winds.append({"point": center, "radius": 4.0, "end": tick + 2 * hz, "kind": &"eye"})
		magic._owner.show_combat_ring(center, 4.0, JADE, 0.55, Lang.t("风暴之眼"))
	for i in range(_winds.size() - 1, -1, -1):
		var zone := _winds[i]
		var left := int(zone.end) - tick
		if left <= 0:
			_winds.remove_at(i)
		elif zone.kind == &"echo" or left % 6 != 0:
			continue
		if zone.kind == &"spark" and not zone.get("lit", false):
			continue
		var pulse := left % roundi(0.5 * hz) == 0
		if pulse:
			magic._owner.show_combat_ring(zone.point, zone.radius, JADE, 0.42)
		for enemy in magic._nearby(zone.point, zone.radius):
			if zone.kind != &"echo" and enemy.config_id != Config.GATEKEEPER:
				var force := 2.2 if zone.kind == &"eye" or owned.has(&"wind_gather") else 1.1
				enemy.status.impulse = enemy.position.direction_to(zone.point) * force
			if zone.kind == &"vortex" and pulse and enemy.status.vortex_ready <= tick:
				enemy.status.vortex_ready = tick + roundi(hz * 0.5)
				magic._owner._resolve_hit(enemy, 5)
			elif left <= 0 and zone.kind in [&"eye", &"echo"]:
				magic._owner._resolve_hit(enemy, 36 if zone.kind == &"eye" else 18)


func _orbit(magic, point: Vector3, tick: int) -> void:
	var count := 3 if owned.has(&"wind_blades") else 1
	for i in count:
		var angle := TAU * (float(tick) / (1.6 * hz) + float(i) / count)
		var blade := point + Vector3(cos(angle), 0, sin(angle)) * 1.65
		if DisplayServer.get_name() != "headless":
			if _blades.size() <= i:
				_blades.append(_make_blade(magic._owner))
			_blades[i].position = blade + Vector3.UP * 0.3
			_blades[i].rotation.y = -angle
		if tick % 2 == 0:
			for enemy in magic._nearby(blade, 0.8):
				if tick >= enemy.status.orbit_ready and not enemy.blocks_spell_from(point):
					enemy.status.orbit_ready = tick + roundi(0.35 * hz)
					magic._owner._resolve_hit(enemy, 20)
					fusion.orbit(magic, enemy.position, enemy.entity_id)


func _make_blade(owner: Node3D) -> MeshInstance3D:
	var blade := MeshInstance3D.new()
	var arc := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	arc.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for i in 15:
		var t := i / 14.0
		var spine := Vector3(0.28 * sin(t * PI) - 0.14, 0, t * 1.2 - 0.6)
		arc.surface_set_color(Color("#269d98"))
		arc.surface_add_vertex(spine - Vector3.RIGHT * 0.19 * sin(t * PI))
		arc.surface_set_color(Color("#cdfff1"))
		arc.surface_add_vertex(spine)
	arc.surface_end()
	blade.mesh = arc
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner.add_child(blade)
	return blade


func shard_hit(owner: Node3D, enemy: Chaser, damage: int) -> void:
	_resolving = true
	owner._resolve_hit(enemy, damage)
	_resolving = false


func on_death(enemy: Chaser) -> void:
	if _resolving:
		return
	fusion.on_death(enemy)
	if enemy.status.shock_ticks > 0 and owned.has(&"volt_discharge"):
		_marked_deaths.append(enemy.position)
	if enemy.status.freeze_ticks > 0 and owned.has(&"ice_shatter"):
		_frozen_deaths.append(enemy.position)


func finish_tick(magic) -> void:
	_resolving = true
	for point in _marked_deaths:
		var used := {}
		var origin := point
		for i in (4 if owned.has(&"volt_burst") else 2):
			var target: Chaser = magic._nearest(origin, 3.5, used, Vector2.ZERO, true)
			if not target:
				break
			used[target.entity_id] = true
			magic._owner.show_lightning(origin, target.position, BLUE)
			magic._owner._resolve_hit(target, 14 if i < 2 else 10)
			if i >= 1:
				origin = target.position
	for point in _frozen_deaths:
		magic._owner.show_combat_ring(point, 1.2, ICE, 0.42, "", &"frost_hit")
		var count := 10 if owned.has(&"book_shatter") else 6
		for i in count:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count)
			magic.spawn_bolt(Config.spell(Config.ICE), {"shard": true}, 8.0, point + magic.SHOT_HEIGHT, dir, false, false)
	_marked_deaths.clear()
	_frozen_deaths.clear()
	_resolving = false
