extends RefCounted

const Lang = preload("res://game/ui/language.gd")
## One timeline per caster. Neither the return pass nor recall schedules another cast.
const Config = preload("res://game/content/combat_config.gd")
const Lamp = preload("res://game/world/lamp_objective.gd")
const LineShader = preload("res://game/combat/fuse_line.gdshader")
const RULE := Config.FUSE_RULE
const HEIGHT := Vector3(0, 0.12, 0)
var casts := 0
var hits := 0
var returns := 0
var echoes := 0
var echo_hits := 0
var pairs := 0
var lines: Array[Dictionary] = []
var _owner: Node3D
var _lamp: Lamp
var _query := PhysicsRayQueryParameters3D.new()
var _tick := 0
var _placement := 0
var _heading := Vector3.ZERO
var _ready_at := 0
var _marks := {}
var _coals := {}
var _meshes := {}
var _preview: MeshInstance3D
var _preview_heading := Vector3.ZERO
var _preview_placement := 0


func _init(owner: Node3D, objective: Lamp) -> void:
	_owner = owner
	_lamp = objective
	_query.collision_mask = 1
	_query.hit_from_inside = true


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)


func _clip(a: Vector3, b: Vector3) -> Vector3:
	a.y = 0
	b.y = 0
	if a.is_equal_approx(b):
		return b
	_query.from = a + HEIGHT
	_query.to = b + HEIGHT
	var wall := _owner.get_world_3d().direct_space_state.intersect_ray(_query)
	return b if wall.is_empty() else Vector3(wall.position.x, 0, wall.position.z)


func visible_from(a: Vector3, b: Vector3) -> bool:
	b.y = 0
	return _clip(a, b).is_equal_approx(b)


func cast(origin: Vector3, direction: Vector3) -> void:
	casts += 1
	_placement = 0 if _lamp.carrying else _lamp.manual_placement
	_heading = direction
	_lay(origin, direction, false)


func recall(point: Vector3) -> void:
	var recorded := _placement != 0 and _placement == _lamp.manual_placement
	_placement = 0
	if not recorded or _tick < _ready_at:
		return
	_ready_at = _tick + _ticks(RULE.echoCooldown)
	echoes += 1
	_lay(point, _heading, true)
	_owner.show_combat_ring(point, 0.65, Color("#ffcaff"), 0.4, Lang.t("回响"))


func _lay(origin: Vector3, direction: Vector3, echo: bool) -> void:
	origin.y = 0
	var end := _clip(origin, origin + direction * RULE.range)
	if origin.is_equal_approx(end):
		return
	var reverse := not echo and _lamp.intersects(origin, end, Lamp.FLAME_HIT_RADIUS)
	if reverse:
		returns += 1
	var line := {"id": casts + echoes, "a": origin, "b": end, "echo": echo, "reverse": reverse,
		"hit": {}, "age": 0, "phase": -1.0}
	line.mesh = _draw(line)
	lines.append(line)


func advance(enemies: Array[Node], alive: bool, apply: Callable, mods: Dictionary) -> void:
	_tick += 1
	if not alive or _lamp.carrying:
		_placement = 0
	_advance_coals()
	var delay := _ticks(RULE.delay)
	var sweep := maxi(1, _ticks(RULE.sweep))
	for i in range(lines.size() - 1, -1, -1):
		var line := lines[i]
		line.age += 1
		var age: int = line.age - delay
		var limit := sweep * (2 if line.reverse else 1)
		if age >= limit:
			if is_instance_valid(line.mesh):
				line.mesh.queue_free()
			lines.remove_at(i)
			continue
		line.phase = float(age) / delay if age < 0 else float(age + 1) / sweep
		if is_instance_valid(line.mesh):
			line.mesh.material_override.set_shader_parameter("phase", line.phase)
		if age < 0:
			continue
		if age == sweep:
			line.hit.clear()
		var back := age >= sweep
		var ratio: float = RULE.echoRatio if line.echo else (RULE.returnRatio if back else 1.0)
		var a: Vector3 = line.b if back else line.a
		var b: Vector3 = line.a if back else line.b
		var direction := a.direction_to(b)
		var step := a.distance_to(b) / sweep
		var start := (age % sweep) * step
		for enemy in enemies:
			if enemy.health <= 0 or line.hit.has(enemy.entity_id) or enemy.is_queued_for_deletion():
				continue
			var pos: Vector3 = enemy.position
			pos.y = 0
			var along := (pos - a).dot(direction)
			# A short trailing edge covers enemies crossing the front between physics ticks.
			if along < maxf(0.0, start - 0.12) or along > start + step + 0.00001:
				continue
			var foot := a + direction * along
			if foot.distance_squared_to(pos) > RULE.width * RULE.width * 0.25 or not visible_from(foot, pos) or enemy.blocks_spell_from(a):
				continue
			line.hit[enemy.entity_id] = true
			hits += 1
			echo_hits += int(line.echo)
			apply.call(RULE, enemy, RULE.baseDamage * ratio, false, false, mods, foot)


func register_hit(enemy: Node, spell: StringName) -> void:
	if spell not in [Config.FIRE, Config.FUSE]:
		return
	var id: int = enemy.entity_id
	var mark: Dictionary = _marks.get(id, {})
	if not mark.is_empty() and _tick < mark.get("ready", 0):
		return
	if mark.is_empty() or mark.get("spell", spell) == spell or _tick > mark.until:
		_marks[id] = {"spell": spell, "until": _tick + _ticks(RULE.pairWindow)}
		return
	_marks[id] = {"ready": _tick + _ticks(RULE.pairCooldown)}
	_coals[id] = {"target": enemy, "left": RULE.pairTicks, "next": _tick + _ticks(RULE.pairInterval)}
	pairs += 1
	_owner.show_combat_ring(enemy.position, 0.42, Color("#ff9646"), 0.36, Lang.t("留薪"))


func _advance_coals() -> void:
	if _tick % Engine.physics_ticks_per_second == 0:
		for id in _marks.keys():
			var mark: Dictionary = _marks[id]
			if _tick > mark.get("until", mark.get("ready", 0)):
				_marks.erase(id)
	if _coals.is_empty():
		return
	for id in _coals.keys():
		var coal: Dictionary = _coals[id]
		if not is_instance_valid(coal.target) or coal.target.health <= 0 or coal.target.entity_id != id:
			_coals.erase(id)
		elif _tick >= coal.next:
			_owner._resolve_hit(coal.target, RULE.pairDamage, true)
			coal.next += _ticks(RULE.pairInterval)
			coal.left -= 1
			if coal.left == 0:
				_coals.erase(id)


# Called by the local HUD only, including on guests. Never reveal another player's aim.
func update_preview() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var available := not _lamp.carrying and _placement != 0 and _tick >= _ready_at
	if available and _preview_placement == _placement and _heading == _preview_heading:
		return
	if is_instance_valid(_preview):
		_preview.queue_free()
		_preview = null
	_preview_placement = 0
	if not available:
		return
	_preview_placement = _placement
	_preview_heading = _heading
	var a := _lamp.lamp.position
	a.y = 0
	var b := _clip(a, a + _heading * RULE.range)
	if not a.is_equal_approx(b):
		_preview = _draw({"a": a, "b": b, "reverse": false, "echo": true})
		_preview.material_override.set_shader_parameter("preview", true)
		_preview.position.y = 0.07


func hint() -> String:
	if _ready_at > _tick:
		return Lang.t("回响 %d 秒") % ceili(float(_ready_at - _tick) / Engine.physics_ticks_per_second)
	if _lamp.carrying:
		return Lang.t("放灯后铺线")
	return Lang.t("沿紫线收灯回响") if _placement != 0 else Lang.t("等待铺线")


func stats() -> Array:
	return [casts, hits, returns, echoes, echo_hits, pairs, _tick, _ready_at, _placement, _heading]


func snapshot() -> Array:
	var rows := []
	for line in lines:
		rows.append([line.id, line.a, line.b, line.echo, line.reverse, line.phase])
	return rows


func sync(data: Array, rows: Array) -> void:
	casts = data[0]
	hits = data[1]
	returns = data[2]
	echoes = data[3]
	echo_hits = data[4]
	pairs = data[5]
	_tick = data[6]
	_ready_at = data[7]
	_placement = data[8]
	_heading = data[9]
	if DisplayServer.get_name() == "headless":
		return
	var present := {}
	for row in rows:
		var s: Array = row[1]
		var key := Vector2i(row[0], s[0])
		present[key] = true
		if not _meshes.has(key):
			_meshes[key] = _draw({"id": s[0], "a": s[1], "b": s[2], "echo": s[3], "reverse": s[4]})
		_meshes[key].material_override.set_shader_parameter("phase", s[5])
	for key in _meshes.keys():
		if not present.has(key):
			_meshes[key].queue_free()
			_meshes.erase(key)


func _draw(line: Dictionary) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var plane := PlaneMesh.new()
	plane.size = Vector2(line.a.distance_to(line.b), RULE.width)
	var strip := MeshInstance3D.new()
	strip.mesh = plane
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = LineShader
	mat.render_priority = -6
	mat.set_shader_parameter("phase", -1.0)
	mat.set_shader_parameter("echo", line.echo)
	mat.set_shader_parameter("double_pass", line.reverse)
	strip.material_override = mat
	var path: Vector3 = line.b - line.a
	strip.rotation.y = atan2(-path.z, path.x)
	strip.position = (line.a + line.b) * 0.5 + Vector3.UP * (0.055 if line.echo else 0.045)
	_owner.add_child(strip)
	if line.has("id") and _owner.visuals:
		_owner.visuals.fuse(strip, line.a, line.b, line.echo)
	return strip
