extends RefCounted

# Batch the fixed scenery by shape. Instance colours allow local variation
# without a separate material or draw call for every basalt column.
const Shapes = preload("res://game/world/cavern/formation.gd")
var _outcrops: Array[Mesh] = []
var _leaf := Shapes.leaf()
var _bell := Shapes.bell()
var blooms := PackedVector3Array()
var _petals := ShaderMaterial.new()
var _leaf_mat := ShaderMaterial.new()
var _cliff_mat := ShaderMaterial.new()
var _batches := {}
var _stone := ShaderMaterial.new()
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
	_stone.shader = preload("res://game/world/cavern/carving.gdshader")
	_stone.set_shader_parameter("rock", preload("res://game/world/terrain/basalt.png"))
	_stone.set_shader_parameter("grain", preload("res://game/world/landscapes/swirl.webp"))
	_lit.vertex_color_use_as_albedo = true
	_lit.vertex_color_is_srgb = true
	_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cliff_mat.shader = preload("res://game/world/cavern/crag.gdshader")
	_cliff_mat.set_shader_parameter("basalt", preload("res://game/world/terrain/basalt.png"))
	_cliff_mat.set_shader_parameter("moss", preload("res://game/world/terrain/moss.png"))
	_cliff_mat.set_shader_parameter("grain", preload("res://game/world/landscapes/swirl.webp"))
	_leaf_mat.shader = preload("res://game/world/cavern/leaves.gdshader")
	_petals.shader = preload("res://game/world/cavern/blossom.gdshader")
	for i in 6:
		_outcrops.append(Shapes.outcrop(593+i*733))
	rock.radial_segments = 16
	rock.rings = 8
	_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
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
			if mesh in _outcrops:
				instance.material_override = _cliff_mat
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			elif mesh == _leaf:
				instance.material_override = _leaf_mat
			elif mesh == _bell:
				instance.material_override = _petals
			parent.add_child(instance)
	_batches.clear()


func basalt(center: Vector3, width: float, height: float, moss: bool) -> void:
	var tone := Color("#578e67") if moss else Color("#534257")
	var tilt := Vector3(rng.randf_range(-.12,.12),rng.randf()*TAU,rng.randf_range(-.12,.12))
	var size := Vector3(width,height,width*rng.randf_range(.7,1.18))
	var which := rng.randi_range(0,_outcrops.size()-1)
	shape(_outcrops[which],center+Vector3.UP*height*.5,size,tone.darkened(rng.randf()*.28),tilt)
	var crown := center+Vector3.UP*height
	if width>.45 and rng.randf()<.54:
		var offset := Vector3(cos(tilt.y)*.36,0.,sin(tilt.y)*.36)*width
		shape(_outcrops[(which+1)%6],center+offset+Vector3.UP*height*.33,size*Vector3(.66,.76,.6),tone,tilt)
	if moss and rng.randf() < .25:
		fern(crown, rng.randf_range(.21,.53))


func fern(base: Vector3, length: float, vine_start := Vector3.INF) -> void:
	var phase := base.x * 17.2 + base.z * 21.3
	var hanging := vine_start.is_finite()
	var canopy := base.y > .8
	var spread := .5 + .5 * sin(phase)
	# Keep the same nine sets of three draws and one bloom roll per plant.
	# The following rocks, falls and fireflies all share this generator.
	for j in 9:
		var tint := rng.randf()
		var size := rng.randf_range(.58, 1.26)
		var tilt := rng.randf_range(-.42, .55)
		if hanging:
			_vine_leaf(vine_start, base, j, length, Vector3(tint, size, tilt))
			continue
		# Alternate upright new growth and wider, arching outer leaves.
		if j > 5 + int(3.8 * spread):
			continue
		var young := j < 2
		var angle := j * 2.4 + phase + .25 * tilt
		var green := Color("#0b514c").lerp(Color("#75af54"), .57 * tint + .35 * spread)
		if canopy:
			green = green.darkened(.28)
		var radius := length * size * (.76 if young else 1.0)
		var lean := tilt * .54 + (.58 if young else -.26)
		var scale := Vector3(1., .85, .78 + spread * .55) * radius
		shape(_leaf, base, scale, green, Vector3(.32 * tilt, angle, lean))
	var roll := rng.randf()
	if hanging or length <= .24 or base.y < -.21:
		return
	if roll < (.06 if canopy else .29):
		_bell_pair(base, length, phase)
	elif not canopy and roll > .72:
		_fern_frond(base, length, phase)


func _vine_leaf(start: Vector3, end: Vector3, index: int, length: float, variation: Vector3) -> void:
	# Offset paired leaflets along the actual bends in the hanging root.
	var t := (index + .5) / 9.
	var at := start.lerp(end, t)
	var side := 1. if index % 2 == 0 else -1.
	var growth := .5 + .5 * sin(5.1 * at.x + 2.7 * at.y)
	if growth < .24 and index % 3 != 0:
		return
	var angle := (.0 if side > 0 else PI) - side * (.33 + .38 * variation.z)
	var radius := length * (.70 + .36 * variation.y) * (.58 + .64 * growth)
	var shade := Color("#124b42").lerp(Color("#80b651"), .34 * variation.x + .41 * growth)
	shape(_leaf, at, Vector3(1., .49, 1.48) * radius, shade,
			Vector3(side * .36, angle, -.59 + variation.z * .27))


func _fern_frond(base: Vector3, length: float, phase: float) -> void:
	var axis := Basis(Vector3.UP, phase)
	var green := Color("#3d9764")
	var prev := base
	for i in 5:
		var t := (i + 1) * .2
		var at := base + axis * Vector3(.81 * t, t * (2.1 - t * 1.17), 0.) * length
		rod(prev, at, .008, green)
		prev = at
		for side: float in [-1., 1.]:
			var size := length * (.50 - .28 * t)
			shape(_leaf, at, Vector3(1., .48, 1.22) * size, green.lightened(t * .14),
					Vector3(.2 * side, phase + side * (1.29 - .53 * t), .37 - .71 * t))


func _bell_pair(base: Vector3, length: float, phase: float) -> void:
	# Two curved stalks share a low stem. Fit both flower heads to the rosette.
	var lean := sin(phase)
	var scale := clampf(length * 2.25, .72, 1.12)
	var fork := base + Vector3(.045 * lean, length * 1.13, 0.)
	var green := Color("#92ac45")
	rod(base, fork, .012 * scale, green)
	for side: float in [-1., 1.]:
		var tip := fork + Vector3(.17 * side + .07 * lean, .055 * side * lean, .07) * scale
		var control := fork + Vector3(.17 * side, .27, 0.) * scale
		var prev := fork
		for i in 4:
			var t := (i + 1) * .25
			var at := fork.lerp(control, t).lerp(control.lerp(tip, t), t)
			rod(prev, at, .009 * scale, green)
			prev = at
		var tilt := Vector3(-.49, .3 * lean, .21 * side)
		var down := Basis.from_euler(tilt) * Vector3.DOWN * scale
		var center := tip + down * .085
		shape(_bell, center, Vector3(.19, .18, .19) * scale, Color("#ffd78c"), tilt, true)
		shape(rock, center + down * .093, Vector3(.05, .068, .05) * scale, Color("#fffed9"), tilt, true)
		blooms.append(center + down * .07)


func bridge(length: float, width: float) -> void:
	var copper := Color("#c28749")
	var slate := Color("#493843")
	shape(block, Vector3(0, -0.26, 0), Vector3(length, 0.5, width), slate)
	# Cap each join with a sill and two rows of inset studs.
	for side: float in [-1.,1.]:
		var threshold := Vector3(side*length*.5,0.,0.)
		shape(block,threshold,Vector3(.24,.018,width),slate)
		for trim: float in [-.098,.098]:
			shape(block,threshold+Vector3(trim,.011,0.),Vector3(.025,.008,width),copper)
		for index in 13:
			shape(pillar,threshold+Vector3(0,.016,(index-6)*.24),Vector3(.071,.016,.071),copper)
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
			shape(pillar,foot+Vector3.UP*.456,Vector3(.32,.056,.32),copper)
			shape(gem, foot + Vector3.UP * 0.58, Vector3(0.17, 0.25, 0.17), Color("#ffb447"), Vector3.ZERO, true)
			for stud in [-.12,.12]:
				shape(rock,foot+Vector3(stud,.25,.173),Vector3.ONE*.041,copper)
		for span in [-1.0, 1.0]:
			for i in 16:
				var a := (i + 0.5) * PI / 16.0
				var center := Vector3(span * length * 0.25 + 2.23 * cos(a), -2.58 + 2.14 * sin(a), z)
				shape(block, center, Vector3(0.46, 0.41, 0.28), copper.darkened(0.23), Vector3(0, 0, a))


func wheel(center: Vector3, radius: float) -> void:
	var rim := Color("#93603e")
	var axis := Vector3(PI * 0.5, 0, 0)
	shape(ring, center, Vector3.ONE * radius, rim, axis)
	shape(ring,center+Vector3.BACK*.06,Vector3.ONE*radius*.84,Color("#cf9354"),axis)
	shape(ring,center+Vector3.BACK*.21,Vector3.ONE*.34,Color("#db9b4c"),axis)
	shape(pillar, center, Vector3(0.62, 0.48, 0.62), rim, axis)
	for i in 12:
		var a := i * TAU / 12.0
		var outward := Vector3(cos(a), sin(a), 0) * radius
		rod(center, center + outward, 0.078, Color("#684533"))
		shape(block, center + outward, Vector3(0.31, 0.2, 0.31), rim, Vector3(0, 0, a))
		shape(rock,center+outward+Vector3.BACK*.161,Vector3.ONE*.085,Color("#e5af5a"))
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
