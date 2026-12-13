shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D basalt : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D moss : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 point;
varying vec3 normal;
varying vec3 pigment;
varying float high;
void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	pigment = COLOR.rgb;
	high = VERTEX.y + .5;
}

void fragment() {
	// Keep a hint of each cut plane under the eroded, rounded edges.
	vec3 face = normalize(cross(dFdx(point),dFdy(point)));
	vec3 n = normalize(normal + .87 * face * sign(dot(face,normal)));
	NORMAL = mat3(VIEW_MATRIX) * n;
	vec3 weights = n*n;
	weights *= weights;
	weights /= dot(weights,vec3(1.));
	vec3 p = point * .37;
	vec3 rock = texture(basalt,p.zy).rgb * weights.x
		+ texture(basalt,p.xz).rgb * weights.y + texture(basalt,p.xy).rgb * weights.z;
	vec2 q = vec2(p.x-.54*p.y,p.z+.82*p.y);
	vec3 cloud = texture(grain,q*.73).rgb;
	vec3 fleck = texture(grain,q*3.16).rgb;

	// Moss clings to the lit shoulders and trails down in broken patches.
	float green = step(pigment.r+.026,pigment.g);
	float spread = .35*cloud.r + .17*fleck.b + .23*high + .28*n.y;
	float cover = green * smoothstep(.59,.8,spread);
	vec3 leaves = texture(moss,q*1.24 + .028*(cloud.rg-.5)).rgb;
	vec3 tint = mix(vec3(.09,.83,.39),vec3(.58,.84,.04),smoothstep(.32,.74,cloud.g));
	leaves = leaves * vec3(.6,.36,.59) + leaves.g * tint * .35;
	vec3 col = rock * (.81 + .76*pigment) * (.84 + .34*cloud.b);
	col = mix(col,leaves,cover);
	// UV stores local occlusion under the ledge and the exposed bevel.
	col *= UV.x * (.65 + .43*smoothstep(.12,1.,high));
	col += vec3(.045,.055,.06) * (max(0.,n.y)*.57 + UV.y*fleck.r);

	// Reflected colour at stream level, falling away above the wet band.
	float water = smoothstep(6.42,6.77,abs(point.x));
	float level = point.y + .37 + .046*(fleck.r-.5);
	float damp = water * (1. - smoothstep(.0,.29,level));
	float glint = damp * (1. - smoothstep(.008,.044,abs(level)));
	float shadow = smoothstep(3.6, 5.4, -point.z);
	ALBEDO = col * (1.03 - .28*damp - .23*shadow);
	EMISSION = col*.21 + vec3(.04,.39,.43) * (.18*damp + glint*fleck.g);
	ROUGHNESS = .84 - .39*damp;
}
