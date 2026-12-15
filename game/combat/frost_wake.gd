extends RefCounted

const Lang = preload("res://game/ui/language.gd")
## One emitter per caster. Each footprint owns its hit set. Peer identity is implicit.
const Config = preload("res://game/content/combat_config.gd")
const Ice = preload("res://game/combat/frost_surface.gdshader")
const RULE := Config.WAKE_RULE
const RAY_HEIGHT := Vector3(0, 0.12, 0)
var casts := 0
var hits := 0
var freezes := 0
var boss_slows := 0
var tracks: Array[Dictionary] = []
var _history := PackedVector3Array()
var _marks := {}
var _tick := 0
var _moved_at := -1
var _owner: Node3D
var _query := PhysicsRayQueryParameters3D.new()


func _init(owner: Node3D) -> void:
	_owner = owner
	_query.collision_mask = 1
	_query.hit_from_inside = true


func _clip(a: Vector3, b: Vector3) -> Vector3:
	if a.is_equal_approx(b):
		return b
	_query.from = a + RAY_HEIGHT
	_query.to = b + RAY_HEIGHT
	var wall := _owner.get_world_3d().direct_space_state.intersect_ray(_query)
	return b if wall.is_empty() else Vector3(wall.position.x, 0, wall.position.z)


func sample(pos: Vector3, alive: bool) -> void:
	_tick += 1
	if _tick % 60 == 0:
		for id in _marks.keys():
			if _marks[id].until < _tick:
				_marks.erase(id)
	if not alive:
		_history.clear()
		_marks.clear()
		return
	pos.y = 0
	if not _history.is_empty():
		var last := _history[-1]
		if pos.distance_squared_to(last) < 0.000001:
			return
		if pos.distance_squared_to(last) > 0.36 or not _clip(last, pos).is_equal_approx(pos):
			_history.clear()
		else:
			_moved_at = _tick
	_history.append(pos)
	# Keep a densely sampled arc for gameplay. Compress only collinear samples for rendering.
	var length := 0.0
	for i in range(_history.size() - 1, 0, -1):
		var segment := _history[i].distance_to(_history[i - 1])
		if length + segment >= RULE.range:
			_history[i - 1] = _history[i].move_toward(_history[i - 1], RULE.range - length)
			_history = _history.slice(i - 1)
			break
		length += segment


func lay(inside: bool) -> void:
	if _history.is_empty():
		return
	var path := PackedVector3Array()
	if _tick - _moved_at < 0.25 * Engine.physics_ticks_per_second:
		for point in _history:
			var n := path.size()
			if n >= 2:
				var a := path[n - 2]
				var b := path[n - 1]
				if b.distance_to(Geometry3D.get_closest_point_to_segment(b, a, point)) < 0.005 and _clip(a, point).is_equal_approx(point):
					path[n - 1] = point
					continue
			path.append(point)
	if path.size() < 2:
		path = PackedVector3Array([_history[-1]])
	var radius: float = RULE.stationaryRadius if path.size() == 1 else RULE.width * 0.5
	var seconds: float = RULE.duration + (RULE.insideBonus if inside else 0.0)
	casts += 1
	tracks.append({"id": casts, "points": path, "radius": radius, "hit": {}, "life": roundi(seconds * Engine.physics_ticks_per_second),
		"mesh": draw_track(path, radius)})


func advance(enemies: Array[Node], apply: Callable) -> void:
	for i in range(tracks.size() - 1, -1, -1):
		var track := tracks[i]
		var points: PackedVector3Array = track.points
		for enemy in enemies:
			if enemy.health <= 0 or track.hit.has(enemy.entity_id):
				continue
			var pos: Vector3 = enemy.position
			pos.y = 0
			for j in points.size():
				var foot := points[0] if j == 0 else Geometry3D.get_closest_point_to_segment(pos, points[j - 1], points[j])
				if foot.distance_squared_to(pos) > track.radius * track.radius or not _clip(foot, pos).is_equal_approx(pos):
					continue
				track.hit[enemy.entity_id] = true
				hits += 1
				apply.call(RULE, enemy, RULE.baseDamage, false, false, {}, foot)
				break
		track.life -= 1
		if track.life <= 0:
			if is_instance_valid(track.mesh):
				track.mesh.queue_free()
			tracks.remove_at(i)
		elif is_instance_valid(track.mesh):
			track.mesh.material_override.set_shader_parameter("fade", minf(track.life / 18.0, 1.0))


func register_hit(enemy: Node, spell: StringName) -> void:
	if spell not in [Config.ICE, Config.WAKE]:
		return
	var hz := Engine.physics_ticks_per_second
	var id: int = enemy.entity_id
	var mark: Dictionary = _marks.get(id, {})
	if not mark.is_empty() and mark.spell == &"" and _tick < mark.until:
		return
	if mark.is_empty() or mark.spell in [spell, &""] or _tick > mark.until:
		_marks[id] = {"spell": spell, "until": _tick + 2 * hz}
		return
	_marks[id] = {"spell": &"", "until": _tick + 3 * hz}
	var boss: bool = enemy.config_id == Config.GATEKEEPER
	if boss:
		boss_slows += 1
		enemy.status.frost_slow_ticks = hz
	else:
		freezes += 1
		enemy.status.freeze_ticks = roundi(0.6 * hz)
	_owner.show_combat_ring(enemy.position, 0.49, Color("#9af5ff"), 0.42, Lang.t("凝霜 · 缓速") if boss else Lang.t("凝霜"))


func snapshot() -> Array:
	var result := []
	for track in tracks:
		result.append([track.id, track.points, track.radius, track.life])
	return result


func draw_track(path: PackedVector3Array, radius: float) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless" or path.is_empty():
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Join consecutive cross sections once. Only cap the ends so translucent
	# disks cannot accumulate at every sample on a curve.
	if path.size() == 1:
		_cap(surface, path[0], Vector3.RIGHT, radius, 24)
	else:
		var heading := path[0].direction_to(path[1])
		_cap(surface, path[0], -heading, radius, 12)
		for i in range(1, path.size()):
			var prev := path[i - 1]
			var center := path[i]
			var forward := prev.direction_to(center)
			var outgoing := center.direction_to(path[i + 1]) if i + 1 < path.size() else forward
			var hairpin := forward.dot(outgoing) < -0.65
			var next := forward if hairpin else (forward + outgoing).normalized()
			if hairpin:
				_cap(surface, center, forward, radius, 12)
			for side: float in [-radius, radius]:
				var a := _clip(center, center + next.cross(Vector3.UP) * side)
				var b := _clip(prev, prev + heading.cross(Vector3.UP) * side)
				_triangle(surface, prev, center, a, 0)
				_triangle(surface, prev, a, b, 1)
			heading = outgoing if hairpin else next
		_cap(surface, path[-1], heading, radius, 12)
	var strip := MeshInstance3D.new()
	strip.mesh = surface.commit()
	var material := ShaderMaterial.new()
	material.shader = Ice
	material.render_priority = -6
	material.set_shader_parameter("fade", 1.0)
	strip.material_override = material
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strip.position.y = 0.036
	_owner.add_child(strip)
	if _owner.visuals:
		_owner.visuals.wake(strip, path, radius)
	return strip


func _cap(surface: SurfaceTool, center: Vector3, outward: Vector3, radius: float, slices: int) -> void:
	var side := outward.cross(Vector3.UP)
	var edge := _clip(center, center - side * radius)
	for j in slices:
		var angle := -PI * .5 + TAU * (j + 1) / 24.
		var next := _clip(center, center + (outward * cos(angle) + side * sin(angle)) * radius)
		_triangle(surface, center, edge, next, 1)
		edge = next


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, edge: float) -> void:
	for point in [[a, 0.0], [b, edge], [c, 1.0]]:
		surface.set_uv(Vector2(point[1], 0))
		surface.add_vertex(point[0])
