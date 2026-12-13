shader_type spatial;
render_mode unshaded, shadows_disabled;
void fragment(){
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = mix(vec3(0.04,0.93,0.81),vec3(0.79,1.0,1.0),rim);
	ALPHA = 0.12 + 0.88 * rim;
}
