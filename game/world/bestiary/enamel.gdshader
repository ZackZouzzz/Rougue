shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float hurt = 0.0;
uniform float frost = 0.0;
uniform float flare = 0.0;
uniform float rage = 0.0;
uniform float armor = 0.0;
uniform bool batched = false;
varying vec2 impact;
varying vec3 local;
varying vec3 pigment;

void vertex() {
	impact = batched ? INSTANCE_CUSTOM.xy : vec2(hurt, frost);
	local = VERTEX;
	pigment = sqrt(max(COLOR.rgb, vec3(0.0)));
}

void fragment() {
	vec3 p = fract(floor(local * 96.0) * vec3(0.103, 0.113, 0.139));
	p += dot(p,p.zxy+17.3);
	float wear = fract((p.x+p.y)*p.z) - 0.5;
	float fire = smoothstep(0.69,0.9,pigment.r) * (1.0 - smoothstep(0.35,0.55,pigment.g));
	float magic = smoothstep(0.69,0.92,pigment.b) * (1.0-smoothstep(0.44,0.64,pigment.g));
	float patina = smoothstep(0.32,0.55,pigment.r - pigment.b);
	vec3 paint = pigment * (1.0 + wear * 0.09);
	float edge = pow(1.0-clamp(abs(NORMAL.z),0.0,1.0),2.6);
	paint = mix(paint,vec3(0.45,0.86,1.0),impact.y*0.72);
	paint = mix(paint,vec3(1.0,0.62,0.18),armor*0.36);
	ALBEDO = paint * 0.82;
	EMISSION = paint * (0.31 + (fire + magic)*(0.82 + flare*1.35))
		+ edge * mix(vec3(0.13,0.14,0.23),vec3(0.94,0.19,0.06),rage)
		+ vec3(0.83,0.39,0.08) * (armor*edge + patina*0.17)
		+ vec3(1.0,0.55,0.36) * impact.x + vec3(0.15,0.49,0.72)*impact.y*edge;
}
