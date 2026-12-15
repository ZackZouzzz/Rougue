extends MultiMeshInstance3D
## A single bounded batch for boot prints, disturbed water and spell traces.
## No physics queries and no writes to combat or network state.

const Player = preload("res://game/world/player.gd")
const Combat = preload("res://game/combat/spell_combat.gd")
const Bolt = preload("res://game/combat/configured_bolt.gd")
const Imprint = preload("res://game/world/landscapes/moor_imprint.gdshader")
const STEP := .31
const POOLS := [
	Vector4(-2.72,.14,.73,1.32), Vector4(3.32,2.07,.68,1.59),
	Vector4(-.94,-5.44,.93,1.87), Vector4(7.59,-1.98,.74,1.18),
	Vector4(-6.46,3.16,.61,1.46)
]
enum Trace { BOOT, SPLASH, CINDER, FROST, ARC, WIND, RAIN }

var _floor: ShaderMaterial
var _walkers: Dictionary[Player, Vector3] = {}
var _high := false
var _clock := 0.
var _next_rain := .1
var _drop := 0
var _slot := 0


static func install(arena: Node3D, floor_mat: ShaderMaterial, quality: int) -> void:
	floor_mat.set_shader_parameter("moor_quality", quality)
	if quality <= 0:
		return
	floor_mat.set_shader_parameter("moor_pools", PackedVector4Array(POOLS))
	if quality > 1:
		floor_mat.set_shader_parameter("moor_moss", preload("res://game/world/terrain/moss.png"))
	var marks = new()
	marks.name = "MoorGround"
	marks._floor = floor_mat
	marks._high = quality > 1
	arena.add_child(marks)


func _ready() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = 48 if _high else 24
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-14,-.1,-9), Vector3(28,.5,18))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Imprint
	mat.render_priority = -50
	mat.set_shader_parameter("grain", preload("res://game/world/landscapes/swirl.webp"))
	material_override = mat
	var run := get_parent().get_parent()
	for child in run.get_children():
		_observe(child)
	run.child_entered_tree.connect(_observe)


func _observe(child: Node) -> void:
	if child is Player:
		var actor := child as Player
		_walkers[actor] = Vector3(actor.position.x, 1., actor.position.z)
		actor.tree_exiting.connect(_forget.bind(actor), CONNECT_ONE_SHOT)
	elif child is Combat:
		# Local casts and replayed hits share the same ground feedback.
		child.solar_impact.connect(_scorch)
		child.get_node("Effects").child_entered_tree.connect(_impact, CONNECT_DEFERRED)
		child.get_node("Bolts").child_exiting_tree.connect(_spent)


func _forget(actor: Player) -> void:
	_walkers.erase(actor)


func _scorch(point: Vector3) -> void:
	_stamp(point, Trace.CINDER, 1.05, 1.36)


func _impact(fx: Node) -> void:
	if not is_instance_valid(fx) or not fx is MeshInstance3D:
		return
	var mat := fx.material_override as ShaderMaterial
	if fx.mesh is PlaneMesh and mat and mat.shader == preload("res://game/world/heroes/arc.gdshader"):
		var end: Vector3 = fx.position + fx.basis.z * (fx.mesh.size.y * .5)
		_stamp(end, Trace.ARC, .80, .74)


func _spent(node: Node) -> void:
	if not node is Bolt or not node.is_queued_for_deletion():
		return
	match node.rule.get("element", ""):
		"ICE": _stamp(node.position, Trace.FROST, .66, .94)
		"WIND": _stamp(node.position, Trace.WIND, .84, .53)


func _process(delta: float) -> void:
	_clock += delta
	material_override.set_shader_parameter("clock", _clock)
	for actor: Player in _walkers:
		var last := _walkers[actor]
		var shift := Vector3(actor.position.x-last.x,0.,actor.position.z-last.z)
		var distance := shift.length_squared()
		if distance < STEP*STEP:
			continue
		_walkers[actor] = Vector3(actor.position.x,-last.y,actor.position.z)
		if distance > 1.44 or not actor.visible:
			continue
		var direction := shift.normalized()
		var foot := actor.position + Vector3(direction.z,0.,-direction.x)*(.067*last.y)
		if _in_pool(foot):
			_stamp(foot, Trace.SPLASH, .79, .61)
		else:
			_stamp(foot, Trace.BOOT, .25, 2.36 if _high else 1.62, atan2(direction.x,direction.z))
	if _high and _clock >= _next_rain:
		var intensity: Variant = _floor.get_shader_parameter("storm")
		var rain := float(intensity) if intensity != null else 0.
		_next_rain = _clock + lerpf(.48,.082,rain)
		var pool: Vector4 = POOLS[_drop % POOLS.size()]
		var pos := Vector3(pool.x+.36*sin(_drop*2.4),0.,pool.y+.19*cos(_drop*1.71))
		_stamp(pos, Trace.RAIN, .46, .67)
		_drop += 1


static func _in_pool(point: Vector3) -> bool:
	for pool: Vector4 in POOLS:
		if Vector2((point.x-pool.x)*pool.z,(point.z-pool.y)*pool.w).length_squared() < .84:
			return true
	return false


func _stamp(point: Vector3, kind: Trace, size: float, life: float, turn := 0.) -> void:
	var basis := Basis(Vector3.UP,turn).scaled(Vector3.ONE*size)
	multimesh.set_instance_transform(_slot,Transform3D(basis,Vector3(point.x,.004,point.z)))
	multimesh.set_instance_custom_data(_slot,Color(_clock,kind,life,0.))
	_slot = (_slot+1) % multimesh.instance_count
	if multimesh.visible_instance_count < multimesh.instance_count:
		multimesh.visible_instance_count += 1
