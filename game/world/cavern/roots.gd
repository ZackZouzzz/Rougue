extends RefCounted
## The roots share one static mesh. UV.y measures distance along the wood so
## the grain follows the bends, including the roots curling over the ledge.

var _mesh := SurfaceTool.new()
var _vertices := 0
var _rng := RandomNumberGenerator.new()


func grow(parent: Node3D) -> void:
	_rng.seed = 7139
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tree(Vector3(-10.73, .16, -3.53), 1., 1.)
	_tree(Vector3(-14.38, .08, -3.6), -.72, .74)
	_tree(Vector3(-7.64, .14, -3.68), -.48, .65)
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://game/world/cavern/bark.gdshader")
	wood.set_shader_parameter("grain", preload("res://game/world/landscapes/swirl.webp"))
	wood.set_shader_parameter("moss", preload("res://game/world/terrain/moss.png"))
	var roots := MeshInstance3D.new()
	roots.name = "SpringRoots"
	roots.mesh = _mesh.commit()
	roots.material_override = wood
	parent.add_child(roots)


func _tree(base: Vector3, lean: float, scale: float) -> void:
	var fork := base + Vector3(.32 * lean, 1.32, -.21)
	var crown := fork + Vector3(.24 * lean, 1.12 + .37 * (1. - scale), .04)
	_branch([base - Vector3.UP * .35, base + Vector3(-.11 * lean, .42, .04),
		fork, crown, crown + Vector3(-.68 * lean, 1.37, .28)], .33 * scale, .19 * scale)
	_branch([fork, fork + Vector3(.82 * lean, .58, -.02),
		crown + Vector3(1.67 * lean, -.28, .17), crown + Vector3(2.7 * lean, 1.12, -.58)],
		.21 * scale, .024)
	_branch([crown, crown + Vector3(-.73 * lean, .26, -.04),
		crown + Vector3(-1.26 * lean, .64, .14), crown + Vector3(-1.91 * lean, 1.3, -.3)],
		.18 * scale, .03)
	for i in 7:
		var side := -1. if i % 2 else 1.
		var span := _rng.randf_range(.53, 1.55) * scale * side
		var tip := base + Vector3(span, -.26, _rng.randf_range(.02, .54))
		var knot := base + Vector3(span * .42, _rng.randf_range(.07, .35), .25)
		var arch := base.lerp(fork, .46) + Vector3(span * .32, .0, .14)
		_branch([fork, arch, knot, tip + Vector3(-.12 * side, .31, .0), tip],
			scale * _rng.randf_range(.087, .16), .018)
		if i % 3 == 0:
			_branch([knot, knot + Vector3(span * .12, -.08, .14),
				knot + Vector3(-span * .12, -.46, .31)], .062, .012)


func _branch(path: Array[Vector3], start: float, end: float) -> void:
	var length_along := 0.
	var last := path[0]
	var first := _vertices
	var axis := Vector3.BACK
	var phase := _rng.randf() * TAU
	var sides := 12 if start > .17 else 8
	var steps := (path.size() - 1) * 5
	for i in steps + 1:
		var n := mini(i / 5, path.size() - 2)
		var a := path[maxi(0, n - 1)]
		var b := path[n]
		var c := path[n + 1]
		var d := path[mini(n + 2, path.size() - 1)]
		var t := i * .2 - n
		var point := b.cubic_interpolate(c, a, d, t)
		var tangent := (b.cubic_interpolate(c, a, d, t + .01) - point).normalized()
		var across := tangent.cross(axis).normalized()
		axis = across.cross(tangent)
		length_along += point.distance_to(last)
		last = point
		var radius := lerpf(start, end, float(i) / steps)
		for j in sides + 1:
			var u := float(j) / sides
			var angle := TAU * u + phase + length_along * .76
			var dir := axis * cos(angle) + across * sin(angle)
			var ridge := .94 + .12 * sin(3. * TAU * u + phase) + .05 * cos(angle * 2.)
			_mesh.set_normal(dir)
			_mesh.set_uv(Vector2(u, length_along))
			_mesh.add_vertex(point + dir * radius * ridge)
			_vertices += 1
			if i and j:
				var k := first + i * (sides + 1) + j
				for index in [k, k-sides-1, k-1, k-1, k-sides-1, k-sides-2]:
					_mesh.add_index(index)
