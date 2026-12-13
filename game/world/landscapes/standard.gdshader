shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D embroidery : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void vertex() {
	// Fixed at the top batten. The heavier hem only moves a little.
	float v = UV.y;
	float gust = TIME*2.7 + MODEL_MATRIX[3].x;
	VERTEX.z += v*.36 + .078*sin(3.14159*v)*sin(8.*UV.x + 3.*v - gust);
	VERTEX.x += .025*v*sin(gust);
}

void fragment() {
	vec3 thread = texture(embroidery,UV).rgb;
	float trim = 1.-smoothstep(.006,.012,abs(abs(UV.x-.5)-.463));
	thread = mix(thread,vec3(.71,.38,.075),trim);
	ALBEDO = thread*.78;
	EMISSION = thread*.48 + vec3(.012,.019,.042);
}
