extends RefCounted
## Shared world-space spell geometry for the 55° combat camera.
const VIEW := Vector3(0,.819152,.573576)
const SKY := Vector3(0,.573576,-.819152)
const PALETTE := ["#ff5219","#38ceff","#9856ff","#1ffbc4","#ff3921","#25dcff"]
const HOT := ["#fff0a5","#e1ffff","#ffeaff","#dffff0","#ffdc89","#ddfffe"]
var ink: Color
var hot: Color
var _fx := ImmediateMesh.new()
var _fill := ImmediateMesh.new()
var _lights: Array[OmniLight3D] = []
var _light_id := 0
var _painted := false
var _emitting := false

func build(root: Node3D) -> void:
	for mesh in [_fill,_fx]:
		var node := MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.mesh = mesh
		var mat := ShaderMaterial.new()
		var shader := Shader.new()
		if mesh==_fx:
			shader.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
void fragment(){
	float u=abs(UV.x);
	float mask;
	if(UV.y < 1.5) {
		mask=(1.-smoothstep(.14,.39,u))*.78+exp(-4.*u*u)*.22;
	} else {
		vec2 p=vec2(UV.x,UV.y-3.);
		float d=dot(p,p);
		if(d>=1.) discard;
		mask=pow(1.-d,3.5)*.34+.66*exp(-19.*d);
	}
	ALBEDO=COLOR.rgb;
	ALPHA=COLOR.a*mask*.73;
}"""
			mat.render_priority = -2
		else:
			shader.code = """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
void fragment(){ ALBEDO=COLOR.rgb; ALPHA=COLOR.a; }"""
			mat.render_priority = -3
		mat.shader=shader
		node.material_override=mat
		root.add_child(node)
	for i in 2:
		var lamp := OmniLight3D.new()
		lamp.omni_attenuation=.83
		lamp.hide()
		root.add_child(lamp)
		_lights.append(lamp)

func color_for(k:int) -> void:
	ink=Color(PALETTE[k])
	hot=Color(HOT[k])

func begin() -> void:
	for lamp in _lights: lamp.hide()
	_light_id=0
	_painted=false
	_emitting=false
	_fx.clear_surfaces()
	_fill.clear_surfaces()

func finish() -> bool:
	if _painted: _fill.surface_end()
	if _emitting: _fx.surface_end()
	return _painted or _emitting

func alpha(c:Color,a:float) -> Color:
	return Color(c,sat(a))
func sat(x:float) -> float:
	return clampf(x,0.,1.)
func pin(p:Vector3) -> Vector3:
	return Vector3(p.x,.05,p.z)
func polar(a:float,r:float=1.) -> Vector3:
	return Vector3(cos(a)*r,0.,sin(a)*r)
func light(p:Vector3,c:Color,power:float,radius:float=3.) -> void:
	if power<=.001 or _light_id>=_lights.size(): return
	var node := _lights[_light_id]
	_light_id+=1
	node.position=p
	node.omni_range=radius
	node.light_energy=minf(1.6,power*.5)
	node.light_color=c
	node.show()

func tri(a:Vector3,b:Vector3,d:Vector3,c:Color) -> void:
	if c.a<.002: return
	if not _painted:
		_fill.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_painted=true
	_fill.surface_set_color(c)
	_fill.surface_add_vertex(a)
	_fill.surface_add_vertex(b)
	_fill.surface_add_vertex(d)

func _glow(c:Color) -> void:
	if not _emitting:
		_fx.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		_emitting=true
	_fx.surface_set_color(c)
func _point(p:Vector3,x:float,y:float=0.) -> void:
	_fx.surface_set_uv(Vector2(x,y))
	_fx.surface_add_vertex(p)

func _strip(a:Vector3,b:Vector3,m:Vector3,n:Vector3) -> void:
	_point(a-m,-1.)
	_point(a+m,1.)
	_point(b+n,1.)
	_point(a-m,-1.)
	_point(b+n,1.)
	_point(b-n,-1.)

func beam(a:Vector3,b:Vector3,c:Color,w:float,tail:float=-1.) -> void:
	if c.a<.003 or (w<=0. and tail<=0.): return
	var ortho := (b-a).cross(VIEW).normalized()*1.68
	_glow(c)
	_strip(a,b,ortho*w,ortho*(tail if tail>=0. else w))

func line(points:Array,c:Color,w:float,end_width:float=-1.) -> void:
	var last := points.size()-1
	if last<1 or c.a<.003: return
	if end_width<0.: end_width=w
	_glow(c)
	var previous := Vector3.ZERO
	for i in last+1:
		var tangent:Vector3=points[mini(last,i+1)]-points[maxi(0,i-1)]
		var edge:=tangent.cross(VIEW).normalized()*1.68*lerpf(w,end_width,float(i)/last)
		if i>0: _strip(points[i-1],points[i],previous,edge)
		previous=edge

func arc(center:Vector3,r:float,start_angle:float,end:float,c:Color,w:float,n:int=36) -> void:
	if c.a<.003 or w<=0. or r<=0.: return
	var points: Array[Vector3]=[]
	for i in n+1:
		points.append(center+polar(lerpf(start_angle,end,float(i)/n),r))
	line(points,c,w)
func ring(center:Vector3,r:float,c:Color,w:float,n:int=56) -> void:
	arc(center,r,0.,TAU,c,w,n)

func halo(p:Vector3,c:Color,diameter:float) -> void:
	if c.a<.003 or diameter<=0.: return
	_glow(c)
	var a:=Vector3.RIGHT*diameter*.5
	var b:=SKY*diameter*.5
	_point(p-a-b,-1.,2.)
	_point(p+a-b,1.,2.)
	_point(p+a+b,1.,4.)
	_point(p-a-b,-1.,2.)
	_point(p+a+b,1.,4.)
	_point(p-a+b,-1.,4.)

func star(p:Vector3,c:Color,diameter:float,angle:float=0.) -> void:
	if c.a<.003 or diameter<=.003: return
	var d := (Vector3.RIGHT*cos(angle)+SKY*sin(angle))*diameter*.5
	var q:=VIEW.cross(d)*.71
	halo(p,c,diameter*.72)
	for ray:Vector3 in [d,-d,q,-q]:
		beam(p,p+ray,c,.069*diameter,.0)
	halo(p,Color(1.,.97,.88,c.a),diameter*.33)

func crystal(a:Vector3,b:Vector3,r:float,c:Color) -> void:
	if c.a<.004 or r<.001: return
	var axis:=(b-a).normalized()
	var side:=axis.cross(VIEW).normalized()*r
	var depth:=side.cross(axis)
	var mid:=a.lerp(b,.37)
	var p:=mid+side
	var q:=mid-side
	var tip:=mid+depth
	tri(p,a,tip,c.darkened(.55))
	tri(q,a,tip,c.darkened(.37))
	tri(p,tip,b,c.darkened(.18))
	tri(q,tip,b,c.lightened(.28))
	beam(p,b,c,r*.19,.002)
	beam(tip,b,Color(.84,1.,1.,c.a*.79),r*.28,.001)
