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
uniform float front;
uniform bool demonstration;
uniform vec2 actor;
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
	vec3 salt = texture(noise_tex,p*.31).rgb;
	vec2 current = p*.19+.09*texture(noise_tex,p*.064).rg;
	vec3 waves = texture(noise_tex,current+vec2(TIME*.018,TIME*.031)).rgb;
	if (shore <= 0.0) {
		color = (color*.67+blocks*vec3(.68,.54,.48))*(.89+.12*waves.g);
		float deposit = smoothstep(-.75,.0,shore+.31*(salt.b-.5)) * smoothstep(.34,.74,salt.r);
		color = mix(color,vec3(.98,.82,.72),deposit*.32);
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
		// Pale ridges remain dry above shallow, reflective pools of brine.
		float height = dot(pans,vec3(.46,.36,.18)) + .11*(salt.r-.5);
		float ridge = smoothstep(.53,.76,height);
		float wet = (1.-ridge)*(.08+.28*smoothstep(.35,.72,salt.g+.13*waves.g));
		if (phase==0 && p.y<0.) wet += .46*(1.-ridge);
		color=mix(color,tide,wet);
		color+=vec3(.14,.14,.11)*ridge*(.24+smoothstep(.75,.94,spray.b));
		color = mix(color, vec3(0.73, 0.75, 0.64), seam(shore, 0.045));
		if (active_side * p.y > 0.0 && phase >= 2) {
			// A dashed turquoise rehearsal preserves the visible salt bed.
			// Only live warnings use amber hatching and a continuous crest.
			float dash = step(.39,fract(p.x*1.55));
			vec3 signal_color = demonstration ? vec3(.60,1.,.96) : vec3(1.,.95,.73);
			if (phase == 2) {
				if (demonstration) {
					color = mix(color,vec3(.10,.64,.68),.37);
				} else {
					float stripe = step(.72,fract((p.x+d)*1.6+seconds*.6));
					color = mix(color,vec3(.81,.27,.035),.51+.22*stripe);
				}
				float crest = seam(abs(p.y)-front+(ripple-.08)*.51,.061);
				color = mix(color,signal_color,crest*(demonstration ? dash : 1.));
			} else {
				float wave = fract(d*1.15+ripple+seconds*1.15);
				color = mix(color,tide*(.55+.42*wave),demonstration ? .42 : 1.);
				color = mix(color,vec3(.65,.90,1.),smoothstep(.91,.99,wave)*(demonstration ? dash*.5 : .53)*spray.r);
			}
			// Distance to the nearer safe edge decreases in the direction of travel.
			float across = east-p.x < d ? d-.8 : p.x;
			float lane = abs(mod(across+1.,2.)-1.);
			float arrow = abs(mod(shore+seconds*1.05-lane*.78,1.65)-.825);
			float mask = (1.-smoothstep(.24,.28,lane))*smoothstep(.04,.22,shore);
			float reach = distance(p,actor);
			mask *= smoothstep(.48,.85,reach)*(1.-smoothstep(2.4,3.55,reach));
			color = mix(color,vec3(.055,.13,.19),seam(arrow,.077)*mask*.7);
			color = mix(color,signal_color,seam(arrow,.044)*mask);
			float edge = seam(shore-.10,.032);
			color = mix(color,demonstration ? signal_color : vec3(1.,.53,.13),edge*(demonstration ? dash : 1.));
		}
	}
	ALBEDO = color;
}
