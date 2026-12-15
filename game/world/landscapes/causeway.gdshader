shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"
uniform sampler2D detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform int kind;
uniform vec4 lit_districts = vec4(0.);
uniform int moor_quality = 0;
uniform float storm = 0.;
uniform float dusk = 0.;
uniform sampler2D moor_moss : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 moor_pools[5]; // center XZ and inverse radii, shared with the footfall test

varying vec2 p;
void vertex(){ p = VERTEX.xz; }
void fragment(){
	vec3 col = texture(stone,UV).rgb;
	vec3 n = texture(noise_tex,p*.11+vec2(-TIME*.009, .0)).rgb;
	// The low-frequency map carries local colour, occlusion and wheel tracks.
	// The detail map maintains texel density as the camera tracks across the level.
	vec2 st = p/(kind==0 ? 7.94 : (kind==1 ? 6.71 : 5.18))+.5;
	vec3 paint = paint_tile(detail, st);
	vec3 light = textureLod(stone,UV,4.).rgb;
	if (kind==0) {
		col = paint*vec3(1.03,1.22,1.29)*(.34+light*1.9)+(col-light)*.46;
		// Two wagon paths peel off the old wheel ruts towards the inn and the cart.
		// Sample the soil in stationary coordinates so the grooves never drift.
		vec3 soil = texture(noise_tex, p*.36).rgb;
		float u = p.x - 1.1;
		float v = p.x - 2.2;
		float cart = abs(p.y - (4.92 - .11*u + .048*u*u)) / length(vec2(1.,-.11+.096*u));
		float inn = abs(p.y - (-4.91 + .22*v - .22*v*v)) / length(vec2(1.,.22-.44*v));
		float fork = p.y > 0. ? cart : inn;
		float rut = abs(fork - .39 + .14*(soil.r-.5));
		float lip = 1. - smoothstep(.024,.095,abs(rut-.126));
		float groove = 1. - smoothstep(.018,.093,rut);
		float worn = smoothstep(.14,.72,soil.b + .18*soil.g) * smoothstep(0.,1.3,p.y > 0. ? u : -v);
		col *= 1. + (.14*lip - .43*groove)*worn;
		// Fainter, much older tracks lead across the playable clearing.
		float trail = abs(p.x - .66 - .68*sin(.68*p.y) + .17*(soil.g-.5));
		float bend = abs(p.y + 3.55 - 3.08*exp(-.109*p.x*p.x) + .19*(soil.r-.5));
		float track = min(trail, bend + max(abs(p.x)-6.,0.));
		float patina = smoothstep(.11,.74,soil.g+.15*soil.b)*(1.-smoothstep(4.1,5.3,abs(p.y)));
		col *= 1.-.29*(1.-smoothstep(.01,.125,abs(track-.36)))*patina;
		col += vec3(.105,.061,.025)*(1.-smoothstep(.43,1.24,track))*patina;
		// Broken banks of dry grass and wind shadows away from the central clearing.
		float verge = smoothstep(4.55,7.5,length(p*vec2(.67,1.)) + 1.55*(soil.g-.5));
		float grass = verge * smoothstep(.22,.78,soil.r) * smoothstep(.45,.94,fork);
		col = mix(col,vec3(.34,.19,.105)*(.51+soil.g),grass*.55);
		col *= .86+.28*n.g;
		col += vec3(.084,.046,.116)*smoothstep(.48,.93,n.r)*verge;
		// Repeat the distant lights on the ground beside their matching stations.
		vec3 d = vec3(length(p-vec2(-6.4,-3.5)),length(p-vec2(6.2,-3.8)),length(p-vec2(.7,5.2)));
		float warm = dot(lit_districts.xyz,1.-smoothstep(vec3(.45),vec3(2.95),d));
		col += vec3(.123,.053,.011)*warm*(.53+soil.b);
		if (moor_quality > 0) {
			// Eroded lips retain moisture after rain; the warm ruts remain visible.
			float basin = 4.;
			for (int i=0; i<5; i++) {
				vec2 q = (p-moor_pools[i].xy)*moor_pools[i].zw;
				basin = min(basin,dot(q,q));
			}
			float relief = dot(paint,vec3(.44,.38,.18));
			float height = .57*soil.r+.26*soil.b+.43*relief;
			float shore = basin + .84*(height-.54) + .24*(soil.g-.5) - storm*.18;
			float pool = 1.-smoothstep(.77,1.04,shore);
			float damp = (1.-smoothstep(.82,1.85,shore))*.59 + .32*worn*groove
				+ (.11+.42*storm)*(1.-smoothstep(.31,.71,height));
			col *= 1.-vec3(.29,.25,.14)*damp;
			float lichen = smoothstep(.42,.79,verge*.48+damp*.43+soil.b*.51)
				* (1.-smoothstep(.21,.49,relief))*(1.-pool);
			vec3 moss = vec3(.136,.208,.091)*(.63+.61*soil.g);
			if (moor_quality > 1) {
				moss = mix(moss,texture(moor_moss,p*.43).rgb*vec3(1.6,.68,.66),.7);
			}
			col = mix(col,moss,lichen*.64);
			// Derive the slope from the painted relief and pressed track edges.
			float bump = (.021*height+.03*relief+.005*(lip-groove)*worn)*(1.-pool*.97);
			vec3 sx = dFdx(VERTEX);
			vec3 sy = dFdy(VERTEX);
			vec3 tx = cross(sy,NORMAL);
			vec3 ty = cross(NORMAL,sx);
			float det = dot(sx,tx);
			NORMAL = normalize(abs(det)*NORMAL-sign(det)*(dFdx(bump)*tx+dFdy(bump)*ty));
			float glint = smoothstep(.60,.90,n.b+.34*soil.g-.12*height);
			col += vec3(.085,.084,.126)*glint*damp;
			// Distorted blue sky and amber window reflections only inside depressions.
			if (shore < 1.22) {
				vec3 wave = textureLod(noise_tex,p*vec2(.37,1.34)+vec2(.03,-.07)*TIME+soil.bg*.11,1.).rgb;
				float sky = smoothstep(.24,.77,.55*n.r+.32*wave.g+.2*soil.b);
				vec3 reflection = mix(vec3(.097,.084,.15),vec3(.33,.39,.52),sky);
				reflection *= mix(vec3(1.),vec3(.68,.69,.93),dusk);
				float streak = smoothstep(.57,.84,wave.b+.17*wave.g);
				float window = 1.-smoothstep(.18,1.36,abs(p.x+.9+.67*(wave.r-.5)));
				reflection += vec3(.41,.19,.044)*streak*(warm+window*smoothstep(2.,5.,-p.y));
				col = mix(col,reflection,pool*.78);
				col += vec3(.17,.18,.23)*(1.-smoothstep(.01,.11,abs(shore-.86)))*wave.g;
			}
		}
	} else if (kind==1) {
		col = paint*(.19+2.07*light)+(col-light)*.13;
		vec3 silt = texture(noise_tex,p*.52).rgb;
		float bank = abs(p.x)-1.5;
		float wet = 1.-smoothstep(.08,.97,bank+.58*(silt.r-.5));
		col *= mix(vec3(1.),vec3(.55,.79,.86),wet);
		float moss = smoothstep(.48,.77,silt.g+.17*silt.b)*wet;
		col = mix(col,vec3(.055,.25,.20)*(.54+.67*silt.r),moss*.68);
		float ripple = texture(noise_tex,p*vec2(.65,.47)-vec2(0,TIME*.17)).g;
		col += vec3(.054,.27,.24)*wet*ripple*ripple;
	} else {
		col = paint*vec3(1.18,.91,1.02)*(.19+light*3.2)+(col-light)*.19;
		col += vec3(.10,.105,.14)*smoothstep(.58,.8,n.r)*exp(-abs(p.x+7.));
		// The main gallery and both branch lines are worn into the ballast.
		vec3 ore = texture(noise_tex,p*.83).rgb;
		float rail = max(abs(p.y),p.x-7.43);
		float branch = max(abs(p.x),abs(p.y)-4.64);
		float fork = abs(length(vec2(p.x+1.7,abs(p.y)-1.7))-1.7);
		fork = max(fork,max(-1.7-p.x,abs(p.y)-1.7));
		float bed = min(rail,min(branch,fork));
		float dust = 1.-smoothstep(.53,.90,bed+.18*(ore.r-.5));
		col *= 1.-dust*(.33-.21*ore.g);
		col += vec3(.17,.085,.03)*dust*smoothstep(.57,.78,ore.b);
	}
	ALBEDO = col*.51;
	EMISSION = col*.53;
}
