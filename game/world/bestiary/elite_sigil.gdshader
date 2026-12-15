shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// Fixed radius identifies the elite without an expanding attack telegraph.
void fragment() {
	vec2 p = (UV - 0.5) * 0.92;
	float r = length(p);
	float a = atan(p.y,p.x);
	float aa = max(fwidth(r),0.001);
	float band = 1.0-smoothstep(0.005,0.005+aa,abs(r-0.35));
	float tick = abs(fract(a*1.27323954+0.5)-0.5);
	float diamond = abs(r-0.35)+tick*0.21;
	float jewel = 1.0-smoothstep(0.016,0.016+aa,diamond);
	float glint = (1.0-smoothstep(0.004,0.004+aa,abs(r-0.376)))*smoothstep(0.48,0.92,cos(a*8.0));
	float halo = exp(-abs(r-0.35)*52.0);
	ALBEDO = mix(vec3(0.70,0.33,0.99),vec3(1.0,0.78,0.45),max(jewel,glint));
	ALPHA = clamp(halo*0.35+band*0.72+jewel+glint,0.0,1.0);
}
