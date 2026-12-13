shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 links;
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
	float connected = links[district];
	vec2 stone = p / vec2(1.05, 0.72);
	stone.x += 0.5 * mod(floor(stone.y), 2.0);
	vec2 edge = abs(fract(stone) - 0.5);
	float joint = smoothstep(0.472, 0.495, max(edge.x, edge.y));
	float grain = fract(sin(dot(floor(stone), vec2(51.5, 77.1))) * 768.0);
	vec3 col = mix(vec3(0.095,0.098,0.19), vec3(0.18,0.20,0.315), grain);
	float d = length(q - gate);
	float ring = length(p);
	float road = abs(dot(q, normalize(vec2(-gate.y,gate.x))));
	float path = dot(q, normalize(gate));
	if (path < length(gate) && road < 1.06) {
		col += vec3(0.052,0.055,0.074);
		col = mix(col, vec3(0.63,0.48,0.26), line(road-0.99,0.021) * 0.65);
	}
	if (d < 2.36) {
		col = mix(col, tint, 0.16);
		col = mix(col, tint, line(d-2.28,0.027) * 0.63);
	}
	col *= 1.0 - 0.25 * joint;
	if (ring > 1.2 && path < length(gate) && d > 0.63) {
		float lane = line(road,0.033) * 0.85 + line(road-0.125,0.012) * 0.45;
		if (district == incoming) {
			lane += line(road-0.36,0.038);
			lane += line(fract(2.0*path - 1.6*road)-0.5,0.055) * step(road,0.32);
		}
		col = mix(col, tint, lane * connected);
	}
	if (ring < 1.47) {
		float angle = atan(p.y,p.x+0.00001);
		float mark = cos(angle * 16.0) > 0.76 ? 0.135 : 0.035;
		float rays = line(ring-1.14,mark) + line(ring-1.42,0.018) + line(max(q.x,q.y)+min(q.x,q.y)*0.41-0.84,0.02);
		col = mix(col, vec3(0.83,0.65,0.35), min(1.0,rays));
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
