shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"

uniform sampler2D slate : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D paving : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D moss : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform bool bridge = false;
uniform float awakened = 0.0;
varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 p = ground;
	vec3 cloud = texture(grain, p*.099).rgb;
	vec3 fleck = texture(grain, p*.61).rgb;
	vec3 base;
	float metal = 0.;
	float runes = 0.;
	float rim;
	if (bridge) {
		base = paint_tile(paving, p*vec2(.145,.132)+.5)*vec3(.88,.67,.59);
		metal = 1.-smoothstep(.012,.03,abs(abs(p.y)-1.48));
		float zig = abs(fract((p.x+abs(p.y)*.65)*.46)-.5);
		metal += (1.-smoothstep(.008,.021,zig))*smoothstep(.75,.8,abs(p.y))*(1.-smoothstep(1.29,1.34,abs(p.y)));
		rim = smoothstep(1.08,1.72,abs(p.y));
	} else {
		vec2 uv = (p-vec2(sign(p.x)*9.8,0.))/8.94 + .5;
		if (p.x > 0.) uv = vec2(1.-uv.y, uv.x);
		uv += .027*(cloud.rg-.5);
		base = paint_tile(slate,uv);
		float fringe = max(abs(p.y)-3.3,abs(p.x)-15.);
		rim = smoothstep(-1.22,.15,fringe+.28*cloud.r);
		vec3 growth = texture(moss,p*.32).rgb;
		float lichens = smoothstep(.56,1.02,cloud.g*.53+fleck.r*.31+rim*.48);
		lichens *= smoothstep(5.86,7.5,abs(p.x));
		base = mix(base, growth*vec3(.83,.71,.84),lichens*.85);
		float value = dot(base,vec3(.26,.56,.18));
		base = mix(base,vec3(.25*value+.21),.32);
		base *= mix(vec3(1.,.97,.86),vec3(1.08,.96,1.08),smoothstep(-10.,6.,p.x));
		// Tight shadow under the beacon, diffuse pool of amber beyond the rim.
		vec2 plinth = p - (p.x < 0. ? vec2(-8.5,-.85) : vec2(9.8,1.35));
		float contact = length(plinth + vec2(.09,-.06));
		base *= .55 + .45*smoothstep(.48,.93,contact+.12*(fleck.g-.5));
		vec2 local = p-vec2(9.8,0.);
		float radius = length(local);
		float ring = min(abs(radius-2.87),abs(radius-3.04));
		float arc = cos(12.*atan(local.y,local.x+.0001));
		metal = (1.-smoothstep(.012,.028,ring))*step(-.88,arc);
		runes = (1.-smoothstep(.06,.1,abs(radius-2.96)+2.2*(1.-arc)))*awakened;
	}
	// Derive small surface slopes in screen space from the painted chips.
	// The view-space normal keeps the relief aligned as the camera follows.
	float height = dot(base,vec3(.24,.6,.16));
	vec2 slope = clamp(vec2(dFdx(height),dFdy(height))*3.5,vec2(-.22),vec2(.22));
	vec3 gradient = vec3(slope,0.);
	NORMAL = normalize(NORMAL - gradient + NORMAL*dot(gradient,NORMAL));
	base *= (.78+.26*cloud.r+.18*fleck.b)*(1.-rim*.51);
	ALBEDO = mix(base*1.11,vec3(.76,.46,.19),metal);
	EMISSION = vec3(.87,.46,.06)*runes + base*.21;
	if(bridge) {
		float wave = 10.*awakened - p.x - 5.;
		float lit = smoothstep(-.35,.0,wave);
		float glint = exp(-abs(wave)*2.4);
		EMISSION += vec3(.23,.061,.016)*rim;
		EMISSION += vec3(1.,.55,.09)*lit*(metal*(.72+glint)+rim*.13);
	}
	ROUGHNESS = .81;
}
