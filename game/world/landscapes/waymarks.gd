extends RefCounted
## Decorative props are placed on the far side of the wall or on blocked rock.
## Local, seeded weather never consumes the encounter RNG.
const Post = preload("res://game/world/landscapes/waypost.glb")
const Fence = preload("res://game/world/landscapes/old_fence.glb")
const Mooring = preload("res://game/world/landscapes/bollards.glb")
const Baskets = preload("res://game/world/landscapes/salt_baskets.glb")
const Cloth = preload("res://game/world/landscapes/standard.gdshader")
const Drift = preload("res://game/world/landscapes/drift.gdshader")
const Fx = preload("res://game/world/heroes/hero_fx.gd")


static func prop(parent: Node3D, scene: PackedScene, mat: ShaderMaterial, at: Vector3, turn := 0., scale := 1.) -> void:
	var model := scene.instantiate() as Node3D
	parent.add_child(model)
	model.position = at
	model.rotation.y = turn
	model.scale = Vector3.ONE*scale
	for part in model.get_children():
		if part is MeshInstance3D:
			part.material_override = mat
	if scene == Post:
		var cloth := QuadMesh.new()
		cloth.size = Vector2(.96, 1.36)
		cloth.subdivide_width = 10
		cloth.subdivide_depth = 14
		var banner := Fx.surface(model, cloth, Cloth)
		banner.material_override.set_shader_parameter("embroidery", preload("res://game/world/landscapes/wayfarer.png"))
		banner.position = Vector3(.65,1.22,.018)
		var fire := Fx.glow(model, 1.16, Color("#ffab42"))
		fire.position = Vector3(1.36,1.78,.04)


static func weather(parent: Node3D, area: Vector2, tint: Color, flow: Vector3, size: float, leaves: bool, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 934 + count
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	batch.instance_count = count
	for i in count:
		var center := Vector3(rng.randf_range(-area.x,area.x), 1.46, rng.randf_range(-area.y,area.y))
		var wide := size * rng.randf_range(.55,1.24)
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE*wide), center))
	var wind := MultiMeshInstance3D.new()
	wind.name = "Windfall"
	wind.multimesh = batch
	wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wind.extra_cull_margin = flow.length()*.5 + .6
	var mat := Fx.material(Drift)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("flow", flow)
	mat.set_shader_parameter("leaf", leaves)
	wind.material_override = mat
	parent.add_child(wind)
