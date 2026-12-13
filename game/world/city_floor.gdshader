shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 links;
uniform vec4 lit_districts = vec4(0.);
uniform int action = -1;
uniform int incoming = -1;
uniform vec2 center;
uniform vec2 aim;
uniform float progress;
uniform float radius;
uniform float beam_length;
varying vec2 ground;

void vertex() {
	ground = VERTEX.xz;
}

float line(float d, float width) {
	return 1.0 - smoothstep(width, width + 0.021, abs(d));
}

void fragment() {
	vec2 p = ground;
	vec2 q = abs(p);
	vec2 gate = vec2(4.65, 3.0);
	int district = (p.x > 0.0 ? 1 : 0) + (p.y > 0.0 ? 2 : 0);
	vec3 tint = district == 0 ? vec3(0.35,0.84,0.96) : (district == 1 ? vec3(1.0,0.45,0.22) :
		(district == 2 ? vec3(0.99,0.76,0.25) : vec3(0.75,0.48,0.96)));
	float cut = lit_districts[district];
	vec3 dye = textureLod(stone, UV, 4.).rgb;
	vec3 marble = paint_tile(detail,p*.147+.5);
	vec3 col = marble*(dye*2.22+vec3(.026,.043,.097));
	col+=texture(noise_tex,p*.24).r*vec3(.009,.012,.024);
	vec3 brass = vec3(.89,.605,.315);
	float d = length(q - gate);
	float ring = length(p);
	float road = abs(dot(q, normalize(vec2(-gate.y,gate.x))));
	float path = dot(q, normalize(gate));
	// Colour drains away from a disconnected portal, leaving a cool stone inlay.
	float outlying = smoothstep(4.8,7.6,ring);
	col = mix(col,col*vec3(.57,.66,.86),outlying*cut);
	float portal = length(q-vec2(6.25,3.));
	col += tint * (.105*(1.-cut)) * (1.-smoothstep(.22,1.5,portal));
	if (ring > .4 && path < length(gate) && d > .49) {
		float lane = line(road,.014) + line(road-.136,.009);
		float braid = line(road-.11*abs(sin(path*5.)),.006);
		// A single wave shuts the line down from the station to the dial.
		float connected = 1.-smoothstep(.96,1.04,cut+path*.165);
		float race = pow(.5+.5*cos(path*4.+TIME*2.9),5.);
		col += tint * (.10*braid+.09*race)*connected*exp(-road*4.);
		col = mix(col, mix(vec3(.24,.205,.18),tint,.62),clamp(lane,0.,1.)*.41*connected);
		if (district == incoming && links[district] > .5) {
			// Full brightness and chevrons are reserved for incoming support.
			lane += line(road-.36,.038);
			lane += line(fract(2.*path - 1.6*road)-.5,.055) * step(road,.32);
			col = mix(col,tint,clamp(lane,0.,1.));
			col += tint*.32*race*exp(-road*4.);
		}
	}
	if (ring < 4.21) {
		float a=atan(p.y,p.x+.0001);
		float ticks=step(.988,cos(a*60.));
		float hours=step(.991,cos(a*12.));
		float pattern=line(ring-3.78,.023)+line(ring-3.89,.012)+line(ring-3.11,.015)
			+line(ring-2.26,.02)+line(ring-2.11,.012)+line(ring-.28,.054);
		pattern+=ticks*line(ring-3.62,.073)+hours*line(ring-3.41,.22);
		vec2 star=vec2(cos(round(a*6./3.14159)*.523599),sin(round(a*6./3.14159)*.523599))*2.61;
		vec2 delta=abs(p-star);
		pattern+=1.-smoothstep(.38,.53,sqrt(delta.x)+sqrt(delta.y));
		float moon=smoothstep(.78,.81,length(p+vec2(.55,.74)))*(1.-smoothstep(.89,.92,length(p+vec2(.86,.52))));
		col=mix(col,brass,clamp(pattern*.89+.71*moon,0.,1.));
		for (int i=0;i<2;i++){
			float angle=TIME*(i==0?.038:.00317)+(i==0?-.73:3.42);
			vec2 dir=vec2(cos(angle),sin(angle));
			float along=dot(dir,p);
			float width=abs(dot(dir,vec2(-p.y,p.x)));
			float hand=line(width,.052)*(1.-step(i==0?3.57:2.45,along))*step(-.4,along);
			col=mix(col,vec3(1.,.77,.39),hand);
		}
	}
	vec2 v = p-center;
	float r = length(v);
	float front = dot(v,aim);
	float cosine = front / max(0.001,r);
	float cross_dist = abs(dot(v, vec2(aim.y,-aim.x)));
	float danger = 0.0;
	float outline = 0.0;
	if (action == 0 && r < 9.0) {
		if (cosine < 0.78) {
			if (progress < 1.0) {
				danger = 0.22;
				outline = line(r-0.45-2.5*fract(3.0*progress),0.045);
			} else {
				danger = step(abs(r-radius), 0.29);
				outline = line(r-radius,0.065);
			}
		} else {
			col = mix(col, vec3(0.21,0.91,0.73), 0.2 + line(cosine-0.78,0.008)*0.65);
		}
	} else if (action == 1 && front > beam_length && cross_dist < 0.86) {
		col = mix(col,vec3(0.18,0.96,0.83),line(front-beam_length-0.1,0.08) + 0.2*step(front,beam_length+1.2));
	} else if (action == 1 && front > 0.0 && front <= beam_length) {
		danger = step(cross_dist,radius);
		outline = max(line(cross_dist-radius,0.024),line(cross_dist,0.016+0.055*progress));
	} else if (action == 5 || (action == 4 && front >= 0.0)) {
		danger = step(r,radius);
		outline = max(line(r-radius,0.045), line(r-progress*radius,0.033));
	} else if (action == 3) {
		col = mix(col,tint,line(r-progress*1.75,0.05));
	}
	float hatch = step(0.58,fract((p.x+p.y)*2.35));
	col = mix(col,vec3(0.97,0.17,0.13),danger*(0.32+0.2*progress+0.18*hatch));
	col = mix(col,vec3(1.0,0.72,0.41),outline);
	ALBEDO = col;
}
