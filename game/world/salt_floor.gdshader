shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D crust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float bank;
uniform float east;
uniform float active_side;
uniform int phase;
uniform float seconds;
uniform float remaining;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

float seam(float x, float w) {
	return 1.0 - smoothstep(w, w + 0.018, abs(x));
}

void fragment() {
	vec2 p = ground;
	float shore = min(abs(p.y) - bank, east - p.x);
	float d = abs(p.y) - bank;
	vec3 color = textureLod(stone,UV,4.).rgb;
	vec3 blocks = paint_tile(detail,p*.123+.5);
	vec3 pans = paint_tile(crust,vec2(p.x,abs(p.y)-4.)*.118+.5+step(.0,p.y)*vec2(.3,.0));
	vec2 current = p*.19+.09*texture(noise_tex,p*.064).rg;
	vec3 waves = texture(noise_tex,current+vec2(TIME*.018,TIME*.031)).rgb;
	if (shore <= 0.0) {
		color = (color*.67+blocks*vec3(.68,.54,.48))*(.89+.12*waves.g);
		color = mix(color, vec3(0.58, 0.82, 0.66), seam(shore + 0.08, 0.035));
		color = mix(color, vec3(0.06, 0.15, 0.16), seam(shore + 0.19, 0.045));
		if (p.x > east) {
			vec2 center = p - vec2(8.3, 0.0);
			float r = length(center);
			float tick = step(0.88, cos(24.0 * atan(center.y, center.x + 0.00001)));
			float ring = max(seam(r - 2.15, 0.018), seam(r - 1.96, 0.01 + 0.07 * tick));
			color = mix(color, vec3(0.66, 0.44, 0.20), ring * 0.77);
		}
	} else {
		color = mix(color,pans*vec3(1.04,.89,.89),.91);
		float ripple = .16*waves.r+.07*sin(p.x*4.+TIME);
		vec3 spray = texture(noise_tex,p*vec2(.307,.41)+vec2(.012,sign(p.y)*.12)*TIME+waves.gb*.21).rgb;
		float foam = 1.-smoothstep(.012,.067,abs(spray.g-.49));
		vec3 tide = mix(vec3(.033,.165,.34),vec3(.07,.73,.82),waves.r);
		tide += vec3(.39,.61,.8)*foam*smoothstep(.48,.77,waves.b);
		// A shallow reflective film remains at low water. Only the active basin floods.
		float wet = smoothstep(.33,.78,waves.g)*.22;
		if (phase==0 && p.y<0.) wet=.51+.29*waves.g;
		color=mix(color,tide,wet);
		color+=vec3(.25,.21,.15)*smoothstep(.77,.97,spray.b);
		color = mix(color, vec3(0.73, 0.75, 0.64), seam(shore, 0.045));
		if (active_side * p.y > 0.0 && phase >= 2) {
			float wave = fract(d * 1.45 + ripple + seconds * 1.45);
			float stripe = step(0.72, fract((p.x + d) * 1.6 + seconds * 0.6));
			if (phase == 2) {
				color = mix(color, vec3(0.76, 0.31, 0.045), 0.50 + 0.24 * stripe);
				float front = 5.75 * remaining / 3.0;
				color = mix(color, vec3(1.0, 0.97, 0.78), seam(d - front + ripple, 0.055));
			} else {
				color = tide * (.61+.41*wave);
				color = mix(color, vec3(0.69, 0.97, 1.0), smoothstep(0.91, 0.99, wave));
			}
			// Chevrons point toward the safe causeway; motion uses the battle clock.
			float lane = abs(mod(p.x + 1.0, 2.0) - 1.0);
			float arrow = abs(mod(d + seconds * 1.05 - lane * 0.72, 1.55) - 0.77);
			color = mix(color, vec3(1.0, 0.96, 0.80), seam(arrow, 0.045) * (1.0 - smoothstep(0.26, 0.28, lane)));
		}
	}
	ALBEDO = color;
}
