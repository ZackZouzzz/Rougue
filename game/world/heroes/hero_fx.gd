extends RefCounted

const PIGMENT = preload("res://game/world/heroes/pigment.gdshader")
const SPARK = preload("res://game/world/heroes/spark.gdshader")
const ARC = preload("res://game/world/heroes/arc.gdshader")
const WAVE = preload("res://game/world/heroes/lantern_wave.gdshader")


static func material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


static func surface(parent: Node3D, mesh: PrimitiveMesh, shader: Shader) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = material(shader)
	parent.add_child(node)
	return node


static func glow(parent: Node3D, size: float, color: Color, star := false) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var node := surface(parent, quad, SPARK)
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("star", 1.6 if star else 0.0)
	return node


static func arc(parent: Node3D, length: float, width: float, color: Color) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	var node := surface(parent, plane, ARC)
	var mat := node.material_override as ShaderMaterial
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("sections", clampf(length * 5.0, 5.0, 26.0))
	return node


static func wave(parent: Node3D, point: Vector3, radius: float, duration: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.12
	var node := surface(parent, plane, WAVE)
	node.position = point + Vector3.UP * 0.07
	var mat := node.material_override as ShaderMaterial
	var tween := node.create_tween()
	tween.tween_method(func(t: float): mat.set_shader_parameter("age", t), 0.0, 1.0, duration)
	tween.tween_callback(node.queue_free)


static func motes(parent: Node3D, amount: int, color: Color, trail: bool) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = not trail
	particles.explosiveness = 0.0 if trail else 0.87
	particles.amount = amount
	particles.lifetime = 0.34 if trail else 0.29
	particles.direction = Vector3(0, 0.25, -1) if trail else Vector3.UP
	particles.spread = 33.0 if trail else 70.0
	particles.initial_velocity_min = 0.24 if trail else 0.48
	particles.initial_velocity_max = 0.85 if trail else 1.32
	particles.gravity = Vector3(0, 0.6 if trail else -1.0, 0)
	particles.scale_amount_min = 0.72 if trail else 0.45
	particles.scale_amount_max = 1.3 if trail else 1.0
	particles.particle_flag_align_y = trail
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = shrink
	var shard := SphereMesh.new()
	shard.radial_segments = 4
	shard.rings = 1
	shard.radius = 0.027
	shard.height = 0.19 if trail else 0.073
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	shard.material = mat
	particles.mesh = shard
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
	return particles
