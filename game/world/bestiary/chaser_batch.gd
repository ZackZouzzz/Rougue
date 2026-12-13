extends Node3D
## Shared visual state for one arena. The actor still owns collision, HP and animation time.
const Fx = preload("res://game/world/heroes/hero_fx.gd")
const MODEL = preload("res://game/world/bestiary/chaser.glb")
const ENAMEL = preload("res://game/world/bestiary/enamel.gdshader")
const PARTS := ["Chest", "Head", "Bell", "ArmL", "ArmR", "LegL", "LegR"]
const BURST_LIMIT := 16

var _meshes: Array[MultiMesh] = []
var _pivots: Array[Vector3] = []
var _bursts: Array[CPUParticles3D] = []
var _capacity := 0
var _flames := MultiMesh.new()


func _ready() -> void:
	# Read the GLB pivots once. The same meshes and material serve all ordinary and heavy chasers.
	process_priority = 100
	var source := MODEL.instantiate()
	var paint := Fx.material(ENAMEL)
	paint.set_shader_parameter("batched", true)
	for part in PARTS:
		var node := source.get_node(part) as MeshInstance3D
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_colors = true
		instances.use_custom_data = true
		instances.mesh = node.mesh
		var display := MultiMeshInstance3D.new()
		display.multimesh = instances
		display.material_override = paint
		display.name = part
		add_child(display)
		_meshes.append(instances)
		_pivots.append(node.position)
	source.free()
	_flames.transform_format = MultiMesh.TRANSFORM_3D
	var marks := MultiMeshInstance3D.new()
	marks.name = "Flames"
	marks.multimesh = _flames
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marks)


func _process(_delta: float) -> void:
	var actors := get_parent().get_children()
	if actors.size() > _capacity:
		_capacity = maxi(32, nearest_po2(actors.size()))
		_flames.instance_count = _capacity
		for mesh in _meshes:
			mesh.instance_count = _capacity
			# White preserves the source mesh's vertex colors on the compatibility renderer.
			for index in _capacity:
				mesh.set_instance_color(index, Color.WHITE)
	var count := 0
	var burning := 0
	for actor: Node3D in actors:
		var rig = actor.rig
		if rig.crowd != self or not rig.is_visible_in_tree():
			continue
		_pose(count, actor.transform * rig.transform, rig.pose, rig._hurt, rig._frozen)
		count += 1
		if actor.status.burn_ticks > 0 and actor.health > 0:
			if _flames.mesh == null:
				_flames.mesh = actor._burn_mark.mesh
			_flames.set_instance_transform(burning, actor.transform * actor._burn_mark.transform)
			burning += 1
	_flames.visible_instance_count = burning
	for mesh in _meshes:
		mesh.visible_instance_count = count


func _pose(index: int, body: Transform3D, pose: Vector4, hurt: float, frozen: bool) -> void:
	var step := pose.x
	var breath := pose.y
	var lunge := pose.z
	var tint := Color(hurt * 0.83, float(frozen), 0.0, 0.0)
	var root := body * Transform3D(Basis.from_euler(Vector3(-0.12 * hurt, 0, -step * 0.038)),
		Vector3(0, absf(step) * 0.109, 0.09 * lunge))
	_part(0, index, root, Basis.IDENTITY, tint)
	_part(1, index, root, Basis.from_euler(Vector3(-0.32 + 0.047 * breath + 0.085 * step, pose.w, 0)), tint)
	_part(2, index, root, Basis(Vector3.BACK, 0.64 * step + 0.18 * breath), tint)
	var swing := -0.12 - 0.81 * lunge
	_part(3, index, root, Basis(Vector3.RIGHT, swing - step * 0.75), tint)
	_part(4, index, root, Basis(Vector3.RIGHT, swing + step * 0.75), tint)
	_part(5, index, root, Basis(Vector3.RIGHT, step * 0.58), tint)
	_part(6, index, root, Basis(Vector3.RIGHT, -step * 0.58), tint)


func _part(part: int, index: int, root: Transform3D, rotation_basis: Basis, tint: Color) -> void:
	_meshes[part].set_instance_transform(index, root * Transform3D(rotation_basis, _pivots[part]))
	_meshes[part].set_instance_custom_data(index, tint)


func burst(point: Vector3) -> void:
	# Cap only overlapping cosmetic sparks, never the actor, damage or XP drop.
	var sparks: CPUParticles3D
	for emitter in _bursts:
		if not emitter.emitting and not emitter.visible:
			sparks = emitter
			break
	if sparks == null:
		if _bursts.size() >= BURST_LIMIT:
			return
		sparks = Fx.motes(self, 7, Color("#ff2f45"), false)
		sparks.spread = 130.0
		sparks.initial_velocity_max *= 0.93
		sparks.scale_amount_max = 0.93
		sparks.finished.connect(sparks.hide)
		_bursts.append(sparks)
	sparks.global_position = point
	sparks.show()
	sparks.restart()
