extends RefCounted
## Cosmetic passes only. All positions come from the live bolt or the placed ice track.

const JADE := Color("#52ffd0")
const TEAL := Color("#0da68f")
const GOLD := Color("#ffbe4b")
const IVORY := Color("#fff2bf")
const UP := Vector3.UP


static func hawk(f, pos: Vector3, dir: Vector3, tail: Array, gold: bool, clock: float) -> void:
	var front := Vector3(dir.x, 0., dir.z).normalized()
	if front.is_zero_approx() and tail.size() > 1:
		var previous: Vector3 = tail[1]
		front = Vector3(pos.x - previous.x, 0., pos.z - previous.z).normalized()
	if front.is_zero_approx():
		front = Vector3.RIGHT
	var side := front.cross(UP)
	var scale := 1.26 if gold else 1.
	var edge: Color = GOLD if gold else f.hot
	# The two streamers use the sampled flight history, including its return turn.
	if tail.size() > 1:
		var count := mini(12, tail.size())
		var left: Array[Vector3] = []
		var right: Array[Vector3] = []
		for i in count:
			var u := float(i) / (count - 1)
			var p: Vector3 = tail[i]
			var sweep := clock * 11. - 5. * u
			var drift := (side * cos(sweep) + UP * .56 * sin(sweep)) * (.026 + .14 * u) * scale
			left.append(p + drift)
			right.append(p - drift)
		f.line(left, f.alpha(JADE, .72), .066 * scale, .002)
		f.line(right, f.alpha(edge, .53), .038 * scale, .002)
	# Three curved, vanishing blades. Leave a clear centre for the projectile.
	for i in 3:
		var angle := clock * 8. + i * TAU / 3.
		var plume: Array[Vector3] = []
		for j in 9:
			var u := j / 8.
			var axis: Vector3 = f.polar(angle - u * 1.97)
			var q := pos + (axis * (.46 - .25 * u * u) + UP * .061 * sin(angle * 2. - u * 3.)) * scale
			plume.append(q)
			if j % 3 == 0:
				var tip := q + (UP.cross(axis) * (.28 - .18 * u) + axis * .095) * scale
				f.beam(q, tip, f.alpha(TEAL, .8), .105 * scale, .002)
				f.beam(q, tip, f.alpha(JADE, .88), .026 * scale, .001)
		f.line(plume, f.alpha(JADE, .83), .068 * scale, .002)
		f.line(plume, f.alpha(edge, .78), .026 * scale, .001)
	# Fixed wing roots and delayed outer primaries keep the silhouette legible
	# while the crescent underneath spins much faster.
	for sign_x: float in [-1., 1.]:
		var wing := side * sign_x
		for i in 5:
			var u := i * .25
			var lift := .09 + u * (.092 + .12 * sin(clock * 10. - u * .94))
			var root := pos + scale * (wing * .45 * u + UP * lift + front * .07)
			var tip := root + scale * (wing * (.045 + .13 * u) - front * (.24 + .31 * u))
			var vane := root.lerp(tip, .46) + wing * .033 * scale
			f.beam(root, vane, f.alpha(TEAL, .82), .023 * scale, .116 * scale)
			f.beam(vane, tip, f.alpha(JADE, .79), .116 * scale, .002)
			f.beam(root, tip, f.alpha(GOLD if i == 4 else edge, .78), .029 * scale, .001)
	f.halo(pos, f.alpha(JADE, .38), .94 * scale)
	f.star(pos + front * .116 + UP * .105, edge, .36 * scale, clock * 3.)


static func wake(f, path: PackedVector3Array, radius: float, age: float, remaining: float) -> void:
	if path.is_empty() or radius <= 0. or remaining <= 0.:
		return
	var opacity := smoothstep(0., .12, age + .04) * smoothstep(0., .36, remaining)
	var end: Vector3 = f.pin(path[-1])
	var length := 0.
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	if length < radius * .8:
		_window(f, end, radius, age, opacity, true)
		return
	# The simulation removes collinear samples. Walk by arc length so a long
	# straight segment gets the same ornament spacing as a curved track.
	var points := PackedVector3Array([path[0]])
	var segment := 1
	var walked := 0.
	for i in range(1, 10):
		var target := i * length / 10.
		while segment < path.size() - 1:
			var distance := path[segment - 1].distance_to(path[segment])
			if walked + distance >= target:
				break
			walked += distance
			segment += 1
		points.append(path[segment - 1].move_toward(path[segment], target - walked))
	points.append(path[-1])
	for sign_x: float in [-1., 1.]:
		var trim: Array[Vector3] = []
		for i in points.size():
			var tangent := points[mini(i + 1, 10)] - points[maxi(0, i - 1)]
			var side := tangent.normalized().cross(UP) * sign_x
			var q: Vector3 = f.pin(points[i]) + side * radius * (.87 + .055 * sin(i * 1.8 - age * 4.))
			trim.append(q)
		f.line(trim, f.alpha(f.ink, opacity * .65), .044, .066)
		f.line(trim, f.alpha(IVORY, opacity * .9), .012, .018)
	_window(f, end, radius, age, opacity, false)
	if length > radius * 2.:
		for i in [1, 5]:
			var q: Vector3 = f.pin(points[i])
			var r := minf(radius * .67, .11 * length)
			var side := (points[i + 1] - points[i - 1]).normalized().cross(UP)
			var bud := q + side * radius * (.68 if i == 1 else -.68)
			_branch(f, q, r, age * .35, opacity * .72)
			f.ring(q, r, f.alpha(GOLD, opacity * .79), .013, 12)
			_icicle(f, bud, q, age, opacity, radius)


static func _branch(f, center: Vector3, radius: float, turn: float, opacity: float) -> void:
	for i in 6:
		var spoke: Vector3 = f.polar(turn + i * TAU / 6., radius)
		f.beam(center, center + spoke, f.alpha(f.hot, .84 * opacity), .029, .008)


static func _window(f, p: Vector3, radius: float, age: float, opacity: float, full: bool) -> void:
	var r := radius * (.72 + .25 * smoothstep(.0, .22, age))
	var turn := age * .34
	f.halo(p, f.alpha(f.ink, opacity * .27), 2.22 * r)
	f.ring(p, r, f.alpha(GOLD, opacity), .022, 30 if full else 18)
	_branch(f, p, r, turn, opacity)
	if full:
		f.ring(p, r * .83, f.alpha(f.hot, opacity * .83), .022, 24)
	for i in 6:
		var spoke: Vector3 = f.polar(turn + TAU * i / 6., r)
		var cross := spoke.cross(UP)
		var joint := p + spoke * .43
		var tip := p + spoke * .71
		for sign_x: float in [-1., 1.]:
			f.beam(joint, tip + cross * .21 * sign_x, f.alpha(IVORY, .9 * opacity), .022, .005)
		if full:
			var hub := p + spoke * .84
			var edge := cross * .083
			f.line([hub - edge, p + spoke, hub + edge, tip, hub - edge], f.alpha(GOLD, opacity), .017)
			if i % 2 == 0:
				_icicle(f, p + spoke * .63, p, age, opacity, radius)


static func _icicle(f, base: Vector3, center: Vector3, age: float, opacity: float, radius: float) -> void:
	var growth := smoothstep(.02, .31, age) * opacity
	if growth < .03:
		return
	var top := base + ((base - center) * .33 + UP * radius * .85) * growth
	f.crystal(base, top, radius * .115 * growth, f.alpha(f.ink, opacity))
	f.star(top, f.alpha(IVORY, opacity), radius * .43 * growth, age)
