extends RefCounted
## The tall sedge in moor.glb ends at the wall. Scatter shorter tufts inside
## that edge in a single batch, keeping the central clearing and beacons free.

const Grass = preload("res://game/world/landscapes/meadow.gdshader")
const LAMPS := [Vector2(-6.4,-3.5), Vector2(6.2,-3.8), Vector2(.7,5.2)]


static func plant(arena: Node3D, quality: int) -> ShaderMaterial:
	var rng := RandomNumberGenerator.new()
	rng.seed = 47531
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _tuft(rng)
	var clusters := [54, 96, 148][quality] as int
	batch.instance_count = clusters*8
	var count := 0
	for cluster in clusters:
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(3.52, 8.48)
		var center := Vector2(cos(angle)*1.54, sin(angle)) * radius
		var shade := Color("#945441").lerp(Color("#e9ab55"),rng.randf())
		for i in 8:
			var p := center + Vector2(rng.randfn()*.46, rng.randfn()*.24)
			if absf(p.x) > 12.63 or absf(p.y) > 7.64 or not _open(p):
				continue
			var edge := smoothstep(4.3,7.5,(p * Vector2(.67,1.)).length())
			var scale := rng.randf_range(.59,1.14) * (.55 + .71 * edge)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE * scale)
			batch.set_instance_transform(count, Transform3D(basis, Vector3(p.x,.006,p.y)))
			batch.set_instance_color(count, shade.darkened(rng.randf()*.27))
			count += 1
	batch.visible_instance_count = count
	var grass := MultiMeshInstance3D.new()
	grass.name = "WindblownSedge"
	grass.multimesh = batch
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.extra_cull_margin = .7
	var material := ShaderMaterial.new()
	material.shader = Grass
	grass.material_override = material
	arena.add_child(grass)
	return material


static func _open(p: Vector2) -> bool:
	for lamp: Vector2 in LAMPS:
		if lamp.distance_squared_to(p) < 1.68:
			return false
	# Keep a clear path to the cottage steps.
	return p.y >= -4.6 or absf(p.x) > 1.55


static func _tuft(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 9:
		var a := blade * 2.4
		var axis := Vector3(cos(a),0.,sin(a))
		var width := Vector3(-axis.z,0.,axis.x) * rng.randf_range(.019,.043)
		var root := axis * rng.randf_range(.01,.105)
		var tip := axis * rng.randf_range(.09,.29) + Vector3.UP * rng.randf_range(.14,.44)
		var knee := root + tip*.42 + Vector3.UP*.063
		var left := knee - width*.61
		var right := knee + width*.61
		for p: Vector3 in [root-width,root+width,left, left,root+width,right, left,right,root+tip]:
			st.add_vertex(p)
	return st.commit()
