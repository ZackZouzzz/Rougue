extends Node3D
## One cosmetic canvas per caster. Base projectile meshes and ground indicators
## stay active even if the decorative budget is exhausted.
const Bolt = preload("res://game/combat/configured_bolt.gd")
const Loom = preload("res://game/combat/fx/loom.gd")
const Sanctum = preload("res://game/combat/fx/sanctum.gd")
const Plumage = preload("res://game/combat/fx/plumage.gd")
const Rift = preload("res://game/combat/fx/rift.gd")
const MAX_TRAILS := 16
const MAX_FLASHES := 10
const MAX_FIELDS := 6
var _bolts: Node3D
var _canvas := Loom.new()
var _clock := 0.
var _trails := {}
var _flashes: Array[Dictionary] = []
var _fields: Array[Dictionary] = []
var _dirty := false
var _crowded := false


func _init(bolts: Node3D) -> void:
	_bolts = bolts
	_canvas.build(self)


func impact(point: Vector3, radius: float, ice: bool, gold: bool) -> void:
	_flash({"style": 1 if ice else 0, "point": point, "radius": radius, "gold": gold, "life": .46})


func lightning(a: Vector3, b: Vector3, tint: Color) -> void:
	_flash({"style": 2, "point": a, "end": b, "tint": tint, "life": .24})


func _flash(event: Dictionary) -> void:
	event.age = 0.
	_flashes.append(event)
	if _flashes.size() > MAX_FLASHES:
		_flashes.pop_front()


func fuse(strip: MeshInstance3D, a: Vector3, b: Vector3, echo: bool) -> void:
	_fields.append({"strip": strip, "a": a, "b": b, "echo": echo})


func wake(strip: MeshInstance3D, path: PackedVector3Array, radius: float) -> void:
	_fields.append({"strip": strip, "path": path, "radius": radius, "age": 0.})


func _process(delta: float) -> void:
	_clock += delta
	if not _dirty and _flashes.is_empty() and _fields.is_empty() and not _bolts.get_child_count():
		return
	# Keep all projectiles and danger markers. Cap only decorative trails and glints.
	_crowded = _bolts.get_child_count() >= 64
	_canvas.begin()
	for i in range(_flashes.size()-1, -1, -1):
		var event := _flashes[i]
		if _crowded and i < _flashes.size() - 4:
			_flashes.remove_at(i)
			continue
		_canvas.color_for(event.style)
		if event.style == 2:
			Sanctum.lightning(_canvas, event.point, event.end, event.tint, event.age)
		else:
			Sanctum.impact(_canvas, event.style == 1, event.point, event.radius, event.age, event.gold)
		event.age += delta
		if event.age >= event.life:
			_flashes.remove_at(i)
	_draw_fields(delta)
	_draw_bolts()
	_dirty = _canvas.finish()


func _draw_fields(delta: float) -> void:
	var budget := MAX_FIELDS
	for i in range(_fields.size()-1, -1, -1):
		var field := _fields[i]
		if not is_instance_valid(field.strip) or field.strip.is_queued_for_deletion():
			_fields.remove_at(i)
			continue
		if field.has("path"):
			field.age += delta
		if budget <= 0:
			continue
		budget -= 1
		var mat: ShaderMaterial = field.strip.material_override
		if field.has("path"):
			_canvas.color_for(5)
			Plumage.wake(_canvas, field.path, field.radius, field.age, .36 * float(mat.get_shader_parameter("fade")))
		else:
			Rift.draw(_canvas, field.a, field.b, field.echo, mat.get_shader_parameter("phase"))


func _draw_bolts() -> void:
	var live := {}
	for bolt in _bolts.get_children():
		if not bolt is Bolt or bolt.is_queued_for_deletion():
			continue
		var element := StringName(bolt.rule.get("element", bolt.get_meta(&"spell_element", &"")))
		if element == &"":
			continue
		var wind := element == &"WIND"
		var ice := element == &"ICE"
		var dir := Vector3(sin(bolt.rotation.y), 0., cos(bolt.rotation.y))
		var gold: bool = bolt.empowered or bolt.has_meta(&"empowered")
		var pos: Vector3 = bolt.position + Vector3.UP * .08
		var id: int = bolt.get_instance_id()
		var trail: Array = _trails.get(id, [])
		if not trail.is_empty() and pos.distance_squared_to(trail[0]) > 2.25:
			trail.clear()
		if trail.is_empty() or pos.distance_squared_to(trail[0]) > .0001:
			trail.push_front(pos)
			if trail.size() > (12 if wind else 7):
				trail.pop_back()
		elif wind and trail.size() > 1 and bolt._linger_left > 0.:
			trail.pop_back()
		live[id] = trail
		if wind:
			_canvas.color_for(3)
			Plumage.hawk(_canvas, pos, dir, trail, gold, _clock)
		else:
			_canvas.color_for(1 if ice else 0)
			Sanctum.missile(_canvas, ice, pos, dir, trail, gold, _clock)
		if live.size() >= (6 if _crowded else MAX_TRAILS):
			break
	_trails = live
