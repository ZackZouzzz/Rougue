// Cross-fade the painted borders to the interior of the same material.
// Keep 1:1 texture gradients on both axes; only corners need four taps.
vec3 paint_tile(sampler2D tex, vec2 st) {
	vec2 dx = dFdx(st);
	vec2 dy = dFdy(st);
	vec2 w = smoothstep(vec2(.414),vec2(.493),abs(fract(st)-.5));
	vec3 base = textureGrad(tex,st,dx,dy).rgb;
	if (w.x>0.) {
		base=mix(base,textureGrad(tex,st+vec2(.5,0.),dx,dy).rgb,w.x);
	}
	if (w.y>0.) {
		vec3 other=textureGrad(tex,st+vec2(0.,.5),dx,dy).rgb;
		if (w.x>0.) {
			other=mix(other,textureGrad(tex,st+vec2(.5),dx,dy).rgb,w.x);
		}
		base=mix(base,other,w.y);
	}
	return base;
}
