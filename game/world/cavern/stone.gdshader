shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec2 ground;
uniform bool bridge = false;
uniform float awakened = 0.0;

vec2 hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.xx + v.yz) * v.zy);
}

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = ground;
	float grain = hash(floor(p*95.0)).x - 0.5;
	float margin;
	float shade;
	float metal = 0.0;
	float rim;
	float runes = 0.0;
	if (bridge) {
		vec2 bricks = p * vec2(0.98, 1.46);
		bricks.x += 0.5 * mod(floor(bricks.y+0.5), 2.0);
		vec2 edge = abs(fract(bricks+0.5)-0.5);
		margin = 0.5 - max(edge.x, edge.y);
		shade = hash(floor(bricks+0.5)).x;
		metal = 1.0 - smoothstep(0.018, 0.034, abs(abs(p.y)-1.48));
		float zig = abs(fract((p.x+abs(p.y)*0.65)*0.46)-0.5);
		metal += (1.0 - smoothstep(0.008,0.021,zig))*smoothstep(0.75,0.8,abs(p.y))*(1.0-smoothstep(1.29,1.34,abs(p.y)));
		rim = smoothstep(1.12,1.76,abs(p.y));
	} else {
		vec2 tile = p * vec2(1.3,1.62);
		tile += 0.029*sin(tile.yx*6.0)+0.012*sin(tile.yx*13.0)+0.006*sin(tile*32.0)+grain*0.018;
		float best = 5.0;
		float second = 5.0;
		shade = 0.0;
		for(int y=-1; y<=1; y++){
			for(int x=-1; x<=1; x++){
				vec2 cell = floor(tile)+vec2(float(x),float(y));
				vec2 seed = hash(cell);
				vec2 offset = cell + 0.14 + 0.72*seed - tile;
				float d = dot(offset,offset);
				if(d < best) {
					second = best;
					best = d;
					shade = seed.x;
				} else { second = min(second, d); }
			}
		}
		margin = (second-best)*0.47;
		rim = smoothstep(2.4,3.48,abs(p.y));
		vec2 local = p-vec2(9.8,0.0);
		float radius = length(local);
		float ring = min(abs(radius-2.87),abs(radius-3.04));
		float arc = cos(12.0*atan(local.y, local.x+0.0001));
		metal = (1.0-smoothstep(0.012,0.028,ring))*step(-0.88,arc);
		runes = (1.0-smoothstep(0.06,0.1,abs(radius-2.96)+2.2*(1.0-arc)))*awakened;
	}
	vec3 base = mix(vec3(0.246,0.325,0.343),vec3(0.325,0.292,0.364),smoothstep(-9.0,7.0,p.x));
	float stain = sin(p.x*2.1+sin(p.y*3.8))*sin(p.y*1.9+cos(p.x*3.2));
	base *= (0.78 + 0.29*shade + grain*0.09 + 0.064*stain) * (0.67 + 0.33*smoothstep(0.0,0.032,margin));
	base += 0.029*(1.0-smoothstep(0.0,0.016,abs(margin-0.034)));
	base *= 1.0 - rim*0.55;
	ALBEDO = mix(base, vec3(0.61,0.38,0.18)*(0.8+0.2*shade), metal);
	EMISSION = vec3(0.87,0.46,0.06)*runes;
	if(bridge) { EMISSION += vec3(0.38,0.085,0.016)*rim; }
	ROUGHNESS = 0.88;
}
