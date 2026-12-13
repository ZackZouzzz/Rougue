shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://game/world/terrain/paint.gdshaderinc"

uniform sampler2D magma : source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D bed : source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform bool molten = false;
uniform bool waterfall = false;
uniform float wake = 0.;
varying vec3 world;

uniform vec2 spring;
const float ARC = .36;

void vertex(){
	if (waterfall) {
		float lower=UV.y;
		VERTEX.z+=lower*lower*(molten?.28:ARC)+sin(UV.x*31.+TIME*3.)*.022;
		VERTEX.x+=(sin(UV.y*6.-TIME*2.+UV.x*8.)*.015+(.07*lower+.023*sin(UV.y*12.))*(UV.x-.5));
		if (!molten) {
			// Narrow below the lip and fan out at the plunge pool.
			VERTEX.x*=1.-.17*sin(lower*3.14)+.19*lower*lower;
		}
	}
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

// A soft crest on either side of the phase boundary, without a hard sawtooth cut.
float crest(float phase, float width) {
	return 1.-smoothstep(0.,width,abs(fract(phase+.5)-.5));
}

void fragment(){
	float t=TIME*(molten?.14:.53);
	vec2 flow=waterfall ? vec2(0.,t*1.45) : vec2(t*.32,t*.63);
	vec2 p=waterfall ? world.xy*vec2(1.8,-.23) : world.xz;
	vec3 a=texture(grain,p*.22-flow*.34).rgb;
	vec2 stretch = (molten || waterfall) ? vec2(1.) : vec2(.57,1.46);
	vec3 b=texture(grain,p*.56*stretch+a.rg*.14-flow*.54).rgb;
	vec3 fizz=texture(grain,p*.99*stretch+b.gb*.11-flow*.79).rgb;
	if (molten) {
		float heat = .48*a.r+.32*b.b+.2*fizz.g;
		float seam = abs(heat-.54);
		float crust = smoothstep(.035,.226,seam);
		vec3 lava = mix(vec3(1.,.34,.034),vec3(.25,.033,.063),crust);
		lava += vec3(.43,.35,.112)*(1.-smoothstep(.002,.023,seam))*(.45+.55*b.g);
		lava *= .69+.41*a.g;
		if (waterfall) {
			float rim=abs(UV.x-.5)+.10*(b.r-.5);
			// A thin yellow thread inside the cooling outer skin.
			lava+=vec3(.47,.24,.025)*smoothstep(.24,.44,rim);
			lava*=1.-.52*smoothstep(.44,.52,rim);
		} else {
			vec2 eddy = p*.125+vec2(.5,.46)+.052*(a.rg-.5)+.021*(b.rb-.5);
			eddy+=vec2(.012,-.006)*t;
			lava = paint_tile(magma,eddy)*(.77+.16*fizz.r)+lava*.08;
			float under_bridge = 1.-smoothstep(1.42,2.91,abs(p.y)+.28*(a.b-.5));
			// Cool broad sheets of lava, leaving a few narrow hot seams.
			lava *= (.62+.29*smoothstep(.73,.94,heat))*(1.-.59*under_bridge);
		}
		ALBEDO=lava;
	} else if (waterfall) {
		// Let the strands run faster at the bottom while widening into spray.
		float descent=UV.y*(1.45-.5*UV.y);
		float thread = texture(grain,vec2(p.x*1.68+.057*(a.g-.5),descent*.33-TIME*.47)).g;
		float edge=abs(UV.x-.5)*2.;
		float boundary=.91+.22*(b.r-.5)+.14*(fizz.r-.5)-edge;
		if (boundary<0.) discard;
		float veil = smoothstep(.35,.78,.57*thread+.27*b.g+.16*fizz.g);
		vec3 silky=mix(vec3(.09,.24,.34),vec3(.53,.77,.91),veil);
		float filament=1.-smoothstep(.007,.067,abs(thread-.64));
		silky+=vec3(.25,.28,.29)*filament*smoothstep(.22,.63,b.r);
		silky+=vec3(.18,.21,.23)*(1.-smoothstep(.02,.15,boundary));
		float spray=smoothstep(.81,1.,UV.y+.31*(fizz.r-.46)+.14*(b.b-.5));
		ALBEDO=mix(silky*(.79+.17*UV.y),vec3(.67,.86,.93),spray);
	} else {
		// Refraction moves across fixed pebbles. Long reflections read as water,
		// even on the narrow sections between the two rows of rocks.
		vec2 uv=p/5.3+(b.rb-.5)*.009+(fizz.gr-.5)*.003;
		vec3 pebbles=paint_tile(bed,uv);
		vec2 bank=max(abs(p)-vec2(15.21,3.47),vec2(0.));
		float coast=length(bank)+.29*(a.r-.5)+.12*(b.g-.5);
		float shallows=smoothstep(.08,.88,coast);
		vec3 water=pebbles*vec3(.76,.83,.82)*(.60+.42*a.r);
		water=mix(vec3(.026,.13,.17),water,.49+.51*shallows);
		water+=vec3(.018,.079,.082)*smoothstep(.26,.73,b.g);
		float glint=(1.-smoothstep(.002,.05,abs(b.r-.55+.12*(a.g-.5))))*smoothstep(.45,.81,fizz.g);
		water+=vec3(.24,.43,.49)*glint;
		float glow=smoothstep(.68,.81,a.g)*smoothstep(.70,.85,fizz.b);
		water+=vec3(.58,.47,.09)*glow*.63;
		water*=vec3(.87,.94,1.)*(1.-.54*smoothstep(4.28,5.33,-p.y));

		// Break the crests up into arcs around the rocks and expanding rings
		// below the waterfall. Both use the same noise as the river current.
		float surf=crest(coast*4.-TIME*.56+.23*fizz.b,.14);
		float foam=surf*smoothstep(.34,.71,b.b)*(1.-smoothstep(.19,.66,coast))*.72;
		float splash=length((p-spring-vec2(0.,ARC))*vec2(.69,1.));
		float ring=crest(splash*3.2-TIME*1.18+.23*fizz.r+.22*b.g,.15);
		foam+=ring*(1.-smoothstep(.36,1.36,splash))*(.32+.77*fizz.g);
		foam+=1.-smoothstep(.19,.62,splash+.38*(fizz.b-.5)+.24*(b.b-.5));
		if (wake>0. && wake<1.) {
			float d=length(p-vec2(-8.5,-.85))+.11*fizz.g-wake*9.;
			float ripple=exp(-abs(d)*9.)+.45*exp(-abs(d+.42)*12.);
			water+=vec3(.68,.86,.36)*ripple*sin(wake*3.14159);
		}
		ALBEDO=mix(water,vec3(.71,.89,.96),clamp(foam,0.,1.));
	}
}
