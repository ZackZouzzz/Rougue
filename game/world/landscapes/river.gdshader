shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"
uniform sampler2D bed : source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable,filter_linear_mipmap;
uniform bool sea;
varying vec2 point;
void vertex(){point=VERTEX.xz;}
void fragment(){
	vec2 p=point;
	float t=TIME*(sea?.17:.89);
	vec2 flow=p*vec2(.46,.27);
	vec3 a=texture(noise_tex,flow*.53-vec2(t*.024,t*.315)).rgb;
	vec3 b=texture(noise_tex,flow+vec2(.06,-.41*t)+a.rg*.13).rgb;
	float field=dot(a,vec3(.33,.43,.24))*.57+b.g*.43;
	vec3 color=mix(vec3(.025,.085,.235),vec3(.035,.65,.72),smoothstep(.23,.82,field));
	vec3 stones=paint_tile(bed,p*.24+.5+.021*(b.rg-.5)+.029*(a.rb-.5));
	float ford = 1.-smoothstep(.91,1.15,abs(p.y-3.1));
	float shallow = sea ? .22 : .17+.52*ford;
	color=mix(color,stones*vec3(.47,.73,.98),shallow);
	float foam=abs(b.r-.51+.19*(a.g-.5));
	float edge=1.-smoothstep(.0,.22,abs(abs(p.x)-1.47)+.12*a.r);
	if (!sea) {
		edge+=ford*.57;
		edge+=1.-smoothstep(-6.3,-4.95,p.y);
	}
	color+=vec3(.05,.22,.21)*(1.-smoothstep(.016,.14,foam));
	color+=vec3(.28,.49,.56)*(1.-smoothstep(.0,.032,foam))*smoothstep(.47,.77,a.b+.39*edge);
	color+=vec3(.42,.67,.72)*smoothstep(.66,.98,field+edge*.29);
	if (!sea) {
		// Diffuse shadows under the abutments and broken lantern reflections.
		color *= vec3(.79,.78,.84)*(1.-.34*ford);
		vec2 pier = vec2(1.67-abs(p.x),abs(p.y+1.85)-1.08);
		float shade = 1.-smoothstep(.16,.84,length(pier));
		color *= 1.-.4*shade;
		float light = 1.-smoothstep(.10,1.08,length(pier+vec2(.34*(b.r-.5),.28*(a.g-.5))));
		color += vec3(.99,.48,.13)*light*(.13+.86*a.b*b.g);
		// Foam collects on the upstream edge of the stepping stones.
		float crest = 1.-smoothstep(.018,.13,abs(p.y-2.06+.17*(a.g-.5)));
		color += vec3(.43,.72,.79)*crest*b.b;
	}
	ALBEDO=sea ? mix(color*.64,vec3(.085,.14,.28),.34) : color;
}
