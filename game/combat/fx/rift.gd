extends RefCounted
## Phase is the fuse simulation's sweep coordinate, including LAN and the return leg.
const VOID := Color("#09051e")
const PINK := Color("#ff297f")
const IRIS := Color("#994cff")
const EMBER := Color("#ff5323")
const EDGE := Color("#ffd9a4")


static func draw(f, start: Vector3, end: Vector3, echo: bool, phase: float) -> void:
	var a := start + Vector3.UP * .078
	var b := end + Vector3.UP * .078
	if phase > 1.:
		var swap := a
		a = b
		b = swap
		phase -= 1.
	var tint := IRIS if echo else EMBER
	var axis := a.direction_to(b)
	var normal := axis.cross(Vector3.UP)
	var front := a.lerp(b, maxf(phase, 0.))
	var charge := smoothstep(-1., 0., phase)
	var count := clampi(ceili(a.distance_to(b) * 2.7), 3, 12)
	for i in count:
		var u := (i + .5) / count
		var sign_side := 1. if i % 2 else -1.
		var base := a.lerp(b, u) + normal * sign_side * .12
		var lag := phase - u
		var strength := smoothstep(-.13, .045, lag) * (1. - smoothstep(.06, .54, lag))
		var scale := .1 * charge + strength
		if scale < .02: continue
		var tip := base + (Vector3.UP * (.59 + .26 * sin(i * 2.4)) - axis * .24 + normal * sign_side * .22) * scale
		var side := (tip - base).cross(f.VIEW).normalized() * .107 * sqrt(scale)
		var mid := base.lerp(tip, .32)
		f.tri(base, mid-side, tip, VOID)
		f.tri(base, mid+side, tip, Color("#371449"))
		f.beam(mid-side, tip, tint, .066*scale, .007)
		f.beam(mid+side, tip, PINK, .042*scale, .001)
		f.beam(base, tip, EDGE, .026*scale, .001)
		if strength > .32:
			f.star(tip, tint, .28 * scale)
	var p := front + Vector3.UP * (.18 + .21 * charge)
	var r := .064 + .143 * charge
	var last := p + Vector3.RIGHT * r
	for i in range(1, 21):
		var angle := i * TAU / 20.
		var next: Vector3 = p + (Vector3.RIGHT * cos(angle) + f.SKY * sin(angle)) * r
		f.tri(p, last, next, VOID)
		f.beam(last, next, PINK if i % 5 else EDGE, .05, .02)
		last = next
	var orbit: Array[Vector3] = []
	for i in 19:
		var angle := i * TAU / 18.
		orbit.append(p + r * (Vector3.RIGHT * cos(angle) * 2.1 + f.SKY * (.38 * sin(angle) + .51 * cos(angle))))
	f.line(orbit, tint, .042, .017)
	f.star(orbit[9], EDGE, .42 * charge)
	f.halo(front, f.alpha(tint, .58 * charge), 1.4)
	f.light(p, tint, charge, 1.8)
