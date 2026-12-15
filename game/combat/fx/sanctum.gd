extends RefCounted
## Reduced rose-window tracery for the combat canvas. Positions, reach and
## clock come from the projectile or its replicated hit, never a second cast.

const GOLD := Color("#ffb743")
const IVORY := Color("#fff2b9")
const LAPIS := Color("#247ecc")
const CINDER := Color("#d73411")
const UP := Vector3.UP


static func missile(f, ice: bool, pos: Vector3, dir: Vector3, tail: Array, gold: bool, clock: float) -> void:
	var axis: Vector3 = dir.normalized() if not dir.is_zero_approx() else Vector3.FORWARD
	var side: Vector3 = axis.cross(UP).normalized()
	var tint: Color = f.ink
	var glint: Color = IVORY if gold else f.hot
	var edge: Color = IVORY if gold else (tint if ice else GOLD)
	var w: float = 1.18 if gold else 1.
	# A travelling spiral follows the sampled path even if the bolt has turned.
	if tail.size() >= 2:
		f.line(tail, f.alpha(LAPIS if ice else CINDER, .83), (.15 if ice else .25)*w, .003)
		f.line(tail, glint, (.039 if ice else .064)*w, .001)
		var helix: Array[Vector3] = []
		var opposite: Array[Vector3] = []
		var distance: float = 0.
		var last: Vector3 = pos
		for p: Vector3 in tail:
			distance += last.distance_to(p)
			last = p
			var phase: float = clock*14. - distance*5.2
			var radius: float = minf(.17, .052 + .12*distance)*w
			var v: Vector3 = (side*cos(phase) + UP*sin(phase)*.67)*radius
			helix.append(p+v)
			if not ice and opposite.size() < 5:
				opposite.append(p-v)
		f.line(helix, edge, .041*w, .003)
		if not ice:
			f.line(opposite, tint, .067*w, .006)
	var head: Vector3 = pos+axis*(.23 if ice else .16)
	var nock: Vector3 = pos-axis*(.59 if ice else .39)
	f.crystal(nock,head,(.077 if ice else .107)*w,GOLD if gold else tint)
	for sign_z: float in [-1.,1.]:
		var vane: Vector3 = nock+side*sign_z*(.15 if ice else .27)*w+UP*.082
		if ice:
			f.beam(pos-axis*.16,vane,edge,.042,.004)
		else:
			f.line([pos,pos.lerp(vane,.58)+UP*.073,vane],edge,.067*w,.003)
	f.halo(pos,f.alpha(tint,.78),(.68 if ice else .96)*w)
	f.star(pos+axis*.074,glint,(.39 if ice else .54)*w,clock*2.)


static func impact(f, ice: bool, at: Vector3, radius: float, age: float, gold: bool) -> void:
	if age < 0. or age >= .46 or radius <= .0:
		return
	var p: Vector3 = f.pin(at)
	var core: Vector3 = p+UP*.25
	var flash: float = 1.-smoothstep(.0,.164,age)
	var fade: float = 1.-smoothstep(.115,.46,age)
	var open: float = 1.-pow(1.-clampf(age/.132,0.,1.),3.)
	var r: float = radius*(.19+.81*open)
	var color: Color = f.ink
	var rim: Color = GOLD if gold or not ice else f.hot
	var accent: Color = f.alpha(rim,.92*fade)
	var glass: Color = f.alpha(color,.81*fade)
	var size: float = minf(1.53,radius+.22)
	var phase: float = .17+age*(1.31 if ice else .91)
	f.halo(core,f.alpha(color,flash*.88+.12*fade),size*2.22)
	f.star(core,f.alpha(f.hot,flash),size*1.31,phase)
	f.light(core,color,flash*2.03,1.+size*1.32)
	f.ring(p,r,accent,.026+.032*flash,30 if ice else 36)
	f.ring(p,r*.84,glass,.046 if not ice else .027,24)
	# Six lancets form one bounded sigil. The outer ring stays on the hit radius.
	for i in 6:
		var a: float = phase+i*PI/3.
		var d: Vector3 = f.polar(a,r)
		var across: Vector3 = Vector3(-d.z,0.,d.x)
		var root: Vector3 = p+d*.17
		var tip: Vector3 = p+d*.82
		var lip: Vector3 = p+d*.91
		var corner: Vector3 = across*.061
		f.line([lip-corner,p+d,lip+corner,p+d*.77,lip-corner],accent,.019)
		if ice:
			f.beam(root,tip,glass,.037,.012)
			for s: float in [-1.,1.]:
				f.beam(p+d*.38,p+d*.61+across*.17*s,accent,.02,.003)
			if i%2 == 0:
				var shard: Vector3 = p+d*.61
				var end: Vector3 = shard+d*.36+UP*(.59+.13*cos(a))*fade*open
				f.crystal(shard,end,.073*fade*open,color)
				f.star(end,f.alpha(IVORY,fade),.206*fade,phase)
		else:
			var mid: Vector3 = p+d*.49
			f.line([root,mid+across*.19,tip,mid-across*.19,root],glass,.03)
			f.beam(root,mid,accent,.036,.003)
			var h: float = (.64+.17*sin(i*2.4))*open*fade
			var peak: Vector3 = tip+UP*h+across*.14*h
			f.beam(tip,peak,glass,.13*h,.003)
			f.beam(tip,peak,accent,.048*h,.003)
	# Rising embers and falling diamond dust share a deterministic burst.
	for i in (9 if ice else 17):
		var seed: float = fposmod(.618034*i+.173,1.)
		var d: Vector3 = f.polar(i*2.4+.47,radius*(.44+.64*seed))
		var u: float = minf(1.,age*(2.04+.58*seed))
		var y: float = (.33+.92*seed)*sin(u*2.87)
		var spark: Vector3 = core+d*(1.-pow(1.-u,3.))+UP*y
		var tail: Vector3 = d*.21*(1.-u)+UP*(.12-.18*u)
		f.beam(spark,spark-tail,f.alpha(IVORY if i%2 else color,fade),.041*fade,.003)
		if i%3 == 0:
			f.halo(spark,glass,.26)


static func lightning(f, a: Vector3, b: Vector3, col: Color, age: float) -> void:
	if age < .0 or age >= .24:
		return
	var from: Vector3 = f.pin(a)+UP*.37
	var to: Vector3 = f.pin(b)+UP*.37
	var fade: float = 1.-smoothstep(.083,.24,age)
	var pulse: float = (.71+.29*cos(age*47.))*fade
	var phase: float = to.x*1.74+to.z*2.3+age*23.
	var hot: Color = f.alpha(f.hot,pulse)
	var charge: Color = f.alpha(col,pulse*.91)
	var gold: Color = f.alpha(GOLD,fade*.85)
	if from.distance_squared_to(to) > .0001:
		_fork(f,from,to,phase,charge,hot)
	var crown: Vector3 = to+UP*(.62+.14*age)
	var turn: float = .38+age*3.4
	f.ring(f.pin(b),.49+.22*smoothstep(.0,.14,age),charge,.032,24)
	f.ring(crown,.276,gold,.022,18)
	for i in 3:
		var point: Vector3 = crown+f.polar(turn+TAU*i/3.,.276)
		f.star(point,gold,.18,turn)
	f.crystal(crown-UP*.096,crown+UP*.154,.064*fade,col)
	# Keep the extra strike local so a long chain doesn't fill the upper HUD.
	if age<.17:
		var top: Vector3 = crown+Vector3(.16,.91,-.12)
		var strength: float = pulse*(1.-smoothstep(.055,.17,age))
		_fork(f,top,to,phase+1.6,f.alpha(col,strength),f.alpha(IVORY,strength*.83))
	f.star(to,hot,.79,.24+age)
	f.halo(to,charge,1.33)
	f.light(to,col,pulse*1.41,1.9)


static func _fork(f, a: Vector3, b: Vector3, phase: float, edge: Color, core: Color) -> void:
	var length: float = a.distance_to(b)
	var count: int = clampi(ceili(length*5.),5,17)
	var amp: float = minf(.176,length*.116)
	var spine: Array[Vector3] = [a]
	for i in range(1,count):
		var s: float = float(i)/count
		var wiggle := Vector3(sin(i*2.2+phase),cos(i*2.68-phase),sin(i*3.94+phase*.71))
		var p: Vector3 = a.lerp(b,s)+wiggle*amp*sin(s*PI)
		spine.append(p)
		if i%5 == 0:
			var offshoot: Vector3 = p+wiggle*amp*2.1
			f.line([p,offshoot,offshoot+(b-a)*.087],edge,.041,.001)
	spine.append(b)
	f.line(spine,edge,.119,.051)
	f.line(spine,core,.036,.019)
