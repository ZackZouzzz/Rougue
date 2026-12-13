shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform int kind;

varying vec2 p;
void vertex(){ p = VERTEX.xz; }
void fragment(){
	vec3 col = texture(stone,UV).rgb;
	vec3 n = texture(noise_tex,p*.11+vec2(-TIME*.009, .0)).rgb;
	// The low-frequency map carries local colour, occlusion and wheel tracks.
	// The detail map maintains texel density as the camera tracks across the level.
	vec2 st = p/(kind==0 ? 7.94 : (kind==1 ? 6.71 : 5.18))+.5;
	vec3 paint = paint_tile(detail, st);
	vec3 light = textureLod(stone,UV,4.).rgb;
	if (kind==0) {
		col = paint*vec3(1.03,1.22,1.29)*(.34+light*1.9)+(col-light)*.46;
		// Wind shadows moving across the moor.
		col *= .84+.32*n.g;
		col += vec3(.084,.046,.116)*smoothstep(.48,.93,n.r)*smoothstep(2.,7.,length(p*vec2(.69,1.)));
	} else if (kind==1) {
		col = paint*(.19+2.07*light)+(col-light)*.13;
		float bank = max(0.,1.-abs(abs(p.x)-1.5)*1.3);
		col+=vec3(.02,.14,.18)*bank*pow(texture(noise_tex,p*.42-vec2(0,TIME*.24)).g,2.);
	} else {
		col = paint*vec3(1.18,.91,1.02)*(.19+light*3.2)+(col-light)*.19;
		col += vec3(.10,.105,.14)*smoothstep(.58,.8,n.r)*exp(-abs(p.x+7.));
	}
	ALBEDO = col*.51;
	EMISSION = col*.53;
}
