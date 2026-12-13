extends RefCounted
## Mesh variants share a unit footprint. MultiMesh places them at the stream banks
## and cliff face with independent rotation, size and moss coverage.


static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		tool.set_normal(normal)
		tool.add_vertex(p)


static func outcrop(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := rng.randi_range(9, 11)
	var erosion := rng.randf()
	var split := rng.randf_range(-.31, -.115)
	var drift := Vector3(rng.randf_range(-.11,.11), 0, rng.randf_range(-.08,.08))
	# Radius, height, crevice shade and exposed edge. The seam dips around
	# the rock independently of the slope of the worn crown.
	var profile: Array[Vector4] = [
		Vector4(.53, -.54, .66, 0),
		Vector4(.47, split, .64, 0),
		Vector4(.545, split+.067, .96, .27),
		Vector4(.50, .326-.15*erosion, 1, .08),
		Vector4(.45-.05*erosion, .439-.049*erosion, 1, .85),
		Vector4(.352-.10*erosion, .485, 1, .19)
	]
	var points := PackedVector3Array()
	var sides := PackedVector3Array()
	for i in count:
		var a := TAU * (i + rng.randf_range(-.18,.18)) / count
		var axis := Vector3(cos(a), 0, sin(a))
		var square := .92 / maxf(absf(axis.x), absf(axis.z))
		sides.append(axis * lerpf(square, 1., erosion) * rng.randf_range(.84,1.15))
	for row in profile.size():
		var layer := profile[row]
		for side in sides:
			var y := layer.y + rng.randf_range(-.016,.016)
			if row == 1 or row == 2:
				y += side.z * .083 - side.x * .033
			elif row >= 3:
				y += side.x * .066 + side.z * .021
			var radius := layer.x * rng.randf_range(.94,1.06)
			if row >= 3:
				radius *= 1. - .22 * maxf(0., -side.x)
			points.append(side * radius + drift * y + Vector3.UP * y)
	var summit := drift * .5 + Vector3.UP * .51
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Share vertices across the rings so the cap doesn't shade as a fan.
	for row in profile.size():
		var first := row * count
		var layer := profile[row]
		for j in count:
			var index := first + j
			var next := first + (j + 1) % count
			var tangent := points[next] - points[first + (j + count - 1) % count]
			var lower := points[index-count] if row > 0 else points[index]
			var upper := points[index+count] if row+1 < profile.size() else summit
			var normal := (upper-lower).cross(tangent).normalized()
			st.set_normal(normal)
			st.set_uv(Vector2(layer.z, layer.w))
			st.add_vertex(points[index])
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(1,0))
	st.add_vertex(summit)
	for row in range(1, profile.size()):
		for j in count:
			var index := row * count + j
			var next := row * count + (j+1) % count
			st.add_index(index-count)
			st.add_index(next-count)
			st.add_index(next)
			st.add_index(index-count)
			st.add_index(next)
			st.add_index(index)
	var last := points.size() - count
	for j in count:
		st.add_index(last + j)
		st.add_index(last + (j+1) % count)
		st.add_index(points.size())
	return st.commit()


static func leaf() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedVector3Array()
	for i in 7:
		var t := i/6.0
		var half_width := .206*pow(sin(t*3.135+.002),.71)
		var row := PackedVector3Array()
		for k in [-1,0,1]:
			var pos := Vector3(t,.43*sin(t*2.71)+t*.09+half_width*(.41 if k==0 else 0.),half_width*k)
			row.append(pos)
		if i>0:
			for k in 2:
				_face(st,prev[k],row[k],row[k+1])
				_face(st,prev[k],row[k+1],prev[k+1])
		prev=row
	return st.commit()


static func bell() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev := PackedVector3Array()
	for v in [Vector2(.01,.49), Vector2(.26,.21), Vector2(.34,-.17), Vector2(.48,-.37)]:
		var row := PackedVector3Array()
		for j in 12:
			var a := j*TAU/12.
			row.append(Vector3(cos(a)*v.x,v.y-(.18*(j%2) if v.y < -.3 else 0.),sin(a)*v.x))
		if not prev.is_empty():
			for j in 12:
				_face(st,prev[j],row[j],row[(j+1)%12])
				_face(st,prev[j],row[(j+1)%12],prev[(j+1)%12])
		prev=row
	return st.commit()
