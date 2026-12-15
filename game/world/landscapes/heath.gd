extends RefCounted
## Seed heads and bellflowers use two shared meshes. All coordinates are local
## to the arena, so no terrain collision or navigation objects are needed.
const Blade = preload("res://game/world/landscapes/heath.gdshader")
const Meadow = preload("res://game/world/landscapes/meadow.gd")


static func plant(arena: Node3D, quality: int) -> ShaderMaterial:
	var rng := RandomNumberGenerator.new()
	rng.seed = 46921
	var mat := ShaderMaterial.new()
	mat.shader = Blade
	for violet: bool in [false, true]:
		var batch := MultiMesh.new()
		batch.mesh = _sprig(violet)
		batch.transform_format = MultiMesh.TRANSFORM_3D
		var groups := (27 if violet else 61) * quality
		var stalks := 5 if violet else 14
		batch.instance_count = groups * stalks
		var i := 0
		for cluster in groups:
			# Deep planted corners give way to low, broken banks by the tracks.
			var angle := rng.randf()*TAU
			var radius := rng.randf_range(5.1, 8.8)
			if cluster % 5 == 0:
				radius = rng.randf_range(3.7,5.15)
			var center := Vector2(cos(angle)*1.58,sin(angle))*radius
			if cluster < 5:
				center = [Vector2(-6.1,5.8),Vector2(7.6,6.6),Vector2(-4.8,-6.9),
					Vector2(3.5,-6.4),Vector2(-9.4,-4.4)][cluster]
			for j in stalks:
				var p := center+Vector2(rng.randfn()*.52, rng.randfn()*.29)
				if absf(p.x)>13.65 or absf(p.y)>8.36 or not Meadow._open(p):
					continue
				if absf(p.x)<1.78 and p.y<0.:
					continue
				var scale := rng.randf_range(.65,1.19)*(.33+.68*smoothstep(4.25,7.3,Vector2(p.x*.63,p.y).length()))
				var tilt := rng.randf_range(-.44,.31)
				var basis := Basis(Vector3.UP,rng.randf_range(-.96,.96))*Basis(Vector3.BACK,tilt)
				batch.set_instance_transform(i, Transform3D(basis.scaled(Vector3.ONE*scale),Vector3(p.x,.015,p.y)))
				i += 1
		batch.visible_instance_count = i
		var field := MultiMeshInstance3D.new()
		field.name = "Heather" if violet else "WildRye"
		field.multimesh = batch
		field.extra_cull_margin = .86
		field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		field.material_override = mat
		arena.add_child(field)
	return mat


static func _sprig(violet: bool) -> Mesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := Color("#64513c") if not violet else Color("#394544")
	var light := Color("#f1bd70") if not violet else Color("#8e77c0")
	var neck := Vector3(.095,.56,0.)
	var top := Vector3(.32,.87,.03)
	if violet:
		top = Vector3(.14,.82,.02)
	_leaf(mesh,Vector3.ZERO,neck,.015,base,light)
	_leaf(mesh,neck,top,.018,light,light)
	for side: float in [-1.,1.]:
		_leaf(mesh,neck*.26,neck*.72+Vector3(side*.22,0,.08),.036,base,base.lightened(.25))
		for j in 6:
			var u := float(j)/6.
			var bud := neck.lerp(top,u)
			if violet:
				var end := bud+Vector3(side*(.10-.05*u),.047,.042*sin(j*2.2))
				_leaf(mesh,bud,end,.048,Color("#522771"),Color("#c69df7"))
			else:
				var end := bud+Vector3(.061+side*.068,.103+.024*side,.018)
				_leaf(mesh,bud,end,.024,Color("#a6602d"),Color("#ffd990"))
				_leaf(mesh,end,end+Vector3(.048+side*.038,.084,0.),.006,light,Color("#ffebae"))
	return mesh.commit()


static func _leaf(mesh: SurfaceTool, a: Vector3, b: Vector3, w: float, dark: Color, bright: Color) -> void:
	var mid := a.lerp(b,.43)
	var side := (b-a).cross(Vector3.BACK).normalized()*w
	for p: Vector3 in [a,mid-side,mid+side,mid+side,mid-side,b]:
		mesh.set_color(bright if p==b else dark.lerp(bright,.31 if p!=a else .0))
		mesh.add_vertex(p)
