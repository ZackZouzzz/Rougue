extends RefCounted

# Batch the fixed scenery by shape. Instance colours allow local variation
# without a separate material or draw call for every basalt column.
var _batches := {}
var _stone := StandardMaterial3D.new()
var _lit := StandardMaterial3D.new()
var block := BoxMesh.new()
var rock := SphereMesh.new()
var pillar := CylinderMesh.new()
var taper := CylinderMesh.new()
var gem := CylinderMesh.new()
var ring := TorusMesh.new()
var rng := RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = 10719
	for material in [_stone, _lit]:
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.94
	_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rock.radial_segments = 7
	rock.rings = 3
	for mesh in [pillar, taper, gem]:
		mesh.radial_segments = 7
		mesh.rings = 0
		mesh.height = 1.0
	taper.top_radius = 0.07
	gem.top_radius = 0.0
	gem.radial_segments = 4
	ring.inner_radius = 0.91
	ring.outer_radius = 1.0
	ring.rings = 36
	ring.ring_segments = 5


func shape(mesh: Mesh, center: Vector3, size: Vector3, color: Color,
		rotation := Vector3.ZERO, glow := false) -> void:
	var basis := Basis.from_euler(rotation).scaled_local(size)
	_store(mesh, Transform3D(basis, center), color, glow)


func rod(a: Vector3, b: Vector3, radius: float, color: Color, cone := false, glow := false) -> void:
	var axis := b - a
	var basis := Basis(Quaternion(Vector3.UP, axis.normalized()))
	var dimensions := Vector3(radius * 2.0, axis.length(), radius * 2.0)
	_store(taper if cone else pillar, Transform3D(basis.scaled_local(dimensions), (a + b) * 0.5), color, glow)


func _store(mesh: Mesh, transform: Transform3D, color: Color, glow: bool) -> void:
	if not _batches.has(mesh):
		_batches[mesh] = [[], []]
	_batches[mesh][int(glow)].append([transform, color if glow else color.darkened(0.24)])


func bake(parent: Node3D) -> void:
	for mesh: Mesh in _batches:
		for layer in 2:
			var items: Array = _batches[mesh][layer]
			if items.is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_colors = true
			batch.mesh = mesh
			batch.instance_count = items.size()
			for i in items.size():
				batch.set_instance_transform(i, items[i][0])
				batch.set_instance_color(i, items[i][1])
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = batch
			instance.material_override = _stone if layer == 0 else _lit
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(instance)
	_batches.clear()


func basalt(center: Vector3, width: float, height: float, moss: bool) -> void:
	var tone := Color("#343048").lerp(Color("#596172"), rng.randf())
	var tilt := Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.13, 0.13))
	shape(pillar, center + Vector3.UP * (height * 0.5), Vector3(width, height, width), tone, tilt)
	var crown := center + Vector3.UP * height
	var tint := Color("#428566").lerp(Color("#234d47"), rng.randf()) if moss else tone.lightened(0.08)
	shape(rock, crown, Vector3(width, width * 0.43, width), tint, tilt)
	if moss and rng.randf() < 0.22:
		fern(crown + Vector3.UP * width * 0.16, rng.randf_range(0.19, 0.46))


func fern(base: Vector3, length: float) -> void:
	for j in 7:
		var angle := j * 2.4
		var tip := base + Vector3(cos(angle), rng.randf_range(0.24, 1.5), sin(angle)) * length
		var green := Color("#0c453b").lerp(Color("#609b54"), rng.randf())
		rod(base, tip, length * 0.19, green, true)
	if rng.randf() < 0.48:
		var bud := base + Vector3(0.07, length * 1.26, 0.0)
		rod(base, bud, 0.013, Color("#8aa445"))
		shape(taper, bud, Vector3(0.105, 0.13, 0.105), Color("#ffe894"), Vector3(0.0, 0.0, -0.38), true)


func bridge(length: float, width: float) -> void:
	var copper := Color("#c28749")
	var slate := Color("#493843")
	shape(block, Vector3(0, -0.26, 0), Vector3(length, 0.5, width), slate)
	for side in [-1.0, 1.0]:
		var z: float = side * width * 0.5
		shape(block, Vector3(0, -0.14, z), Vector3(length, 0.075, 0.12), copper)
		for support_x in [-4.34, 0.0, 4.34]:
			shape(block, Vector3(support_x, -0.88, z), Vector3(0.67, 1.2, 0.44), slate)
			shape(block, Vector3(support_x, -0.64, z), Vector3(0.78, 0.14, 0.51), copper)
		for i in 22:
			var x := (i - 10.5) * length / 22.0
			shape(block, Vector3(x, 0.005, z), Vector3(length / 22.0 - 0.02, 0.15, 0.16), Color("#70606a"))
		for i in 5:
			var x := (i - 2) * (length - 0.36) / 4.0
			var foot := Vector3(x, 0, z)
			shape(block, foot, Vector3(0.34, 0.89, 0.34), slate)
			for h in [0.11, 0.38]:
				shape(block, foot + Vector3.UP * h, Vector3(0.38, 0.065, 0.38), copper)
			shape(gem, foot + Vector3.UP * 0.52, Vector3(0.17, 0.25, 0.17), Color("#ff9947"), Vector3.ZERO, true)
		for span in [-1.0, 1.0]:
			for i in 16:
				var a := (i + 0.5) * PI / 16.0
				var center := Vector3(span * length * 0.25 + 2.23 * cos(a), -2.58 + 2.14 * sin(a), z)
				shape(block, center, Vector3(0.46, 0.41, 0.28), copper.darkened(0.23), Vector3(0, 0, a))


func wheel(center: Vector3, radius: float) -> void:
	var rim := Color("#93603e")
	var axis := Vector3(PI * 0.5, 0, 0)
	shape(ring, center, Vector3.ONE * radius, rim, axis)
	shape(pillar, center, Vector3(0.62, 0.48, 0.62), rim, axis)
	for i in 12:
		var a := i * TAU / 12.0
		var outward := Vector3(cos(a), sin(a), 0) * radius
		rod(center, center + outward, 0.078, Color("#684533"))
		shape(block, center + outward, Vector3(0.31, 0.2, 0.31), rim, Vector3(0, 0, a))
	for offset in [-2.0, 2.0]:
		for i in 9:
			var point := center + Vector3(offset, 2.3 - i * 0.3, 0.3)
			shape(ring, point, Vector3(0.12, 0.34, 0.21), Color("#80634c"), Vector3(PI * 0.5, (i % 2) * 1.17, 0))


func guardian(center: Vector3) -> void:
	var stone := Color("#81788e")
	var dark := Color("#302636")
	var gold := Color("#ce9959")
	var face := Vector3(-0.54, 0, 0)
	shape(rock, center, Vector3(3.2, 3.12, 1.66), stone, face)
	shape(rock, center + Vector3(0, -0.48, 0.32), Vector3(2.06, 2.0, 1.33), stone, face)
	shape(taper, center + Vector3(0, 0.23, 0.97), Vector3(0.43, 0.86, 0.51), stone.lightened(0.13), face)
	shape(ring, center + Vector3(0, 0.98, 0.53), Vector3.ONE * 0.38, gold, Vector3(0.78, 0, 0))
	shape(gem, center + Vector3(0, 0.96, 0.68), Vector3(0.26, 0.41, 0.28), Color("#ffc558"), face, true)
	for s in [-1.0, 1.0]:
		var brow := center + Vector3(s * 0.64, 0.57, 0.73)
		shape(rock, brow, Vector3(1.26, 0.27, 0.34), stone.lightened(0.09), Vector3(0.4, 0, 0.22 * s))
		shape(rock, center + Vector3(0.62 * s, 0.18, 0.83), Vector3(0.79, 0.15, 0.16), dark, Vector3(0, 0, 0.14 * s))
		rod(center + Vector3(0, -0.26, 1.1), center + Vector3(s * 0.36, -0.33, 1.04), 0.044, dark, true)
		var cheek := center + Vector3(0.7 * s, -0.16, 0.84)
		rod(cheek, center + Vector3(1.22 * s, 0.06, 0.6), 0.036, gold)
		rod(cheek, center + Vector3(0.44 * s, -0.66, 0.81), 0.034, gold)
		var horn := center + Vector3(1.08 * s, 0.57, 0)
		for i in 9:
			var a := -1.38 + (i + 1) * 0.28
			var end := center + Vector3(s * (1.22 + 1.17 * cos(a)), 1.55 + sin(a), 0.16)
			rod(horn, end, 0.42 - i * 0.038, gold if i in [1, 5] else stone.darkened(0.26), i==8)
			horn = end
