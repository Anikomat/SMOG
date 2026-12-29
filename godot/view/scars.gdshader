shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"
uniform vec2 origin;
uniform float zoom;
uniform bool tracks;
varying flat vec4 data;
varying vec2 projected;
void vertex(){
	data=INSTANCE_CUSTOM;
	projected=((MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy-origin)/zoom;
}
void fragment(){
	vec2 q=vec2(UV.x,1.-UV.y)-.5;
	float age=max(.0,seconds-.2*data.y);
	vec2 coord=floor(projected*6.)/6.;
	vec3 grain=texture(sky_noise,coord*.014+vec2(.38,.02)*data.z).rgb;
	vec4 ink=vec4(0.);
	if(tracks){
		float soft=data.x;
		float w=abs(abs(q.y)-.311);
		float d=mod(q.x*data.w*4.8+q.y*.71,.99);
		float grip=soft>0.?step(.17,d)*.52+.48:1.;
		float track=1.-smoothstep(.055,.101,w);
		float wet=surface_state.x, ice=surface_state.y;
		float decay=1.-smoothstep(6.,42.+33.*ice,age);
		vec3 mud=mix(vec3(.176,.126,.085),vec3(.214,.296,.357),ice);
		ink=vec4(mud,(grip*track*.61+.153*(1.-smoothstep(.36,.45,abs(q.y))))*
			(.32+.39*wet+.48*ice)*(.72+grain.b*.5)*decay);
	}else{
		// Rough ejecta, light-facing lips, road cuts and shallow water.
		q=floor(q*72.)/72.;
		float k=data.x;
		float d=length(q)*2.;
		// An uneven, partly collapsed lip, with dirt thrown downrange.
		float spin=data.z*1.953+data.w*.172;
		vec2 axis=vec2(cos(spin),sin(spin));
		vec2 rim_uv=vec2(dot(q,axis),dot(q,vec2(-axis.y,axis.x)));
		float lobe=.074*sin(23.*rim_uv.x+spin)*cos(17.*rim_uv.y);
		float edge=length(rim_uv*vec2(2.13,1.93))+lobe+(grain.g-.49)*.27+(grain.b-.52)*.139;
		vec3 mud=vec3(.312,.234,.158);
		if(k==1.)mud=vec3(.266,.25,.23);
		if(k==5.)mud=vec3(.35,.39,.42);
		vec3 dark=vec3(.101,.086,.074);
		if(k==2.){
			float c=1.-smoothstep(.19,.91,edge);
			ink=vec4(.092,.077,.064,c*(.62+grain.b*.32));
		}else if(k==3.){
			float phase=fract(age*1.35);
			float wave=abs(d-.23-phase*.6);
			float splash=step(.66,grain.b)*(1.-smoothstep(.04,.49,d));
			ink=vec4(.69,.887,.926,(splash+max(0.,1.-wave*32.))*(1.-smoothstep(.2,1.6,age))*.92);
		}else{
			float lip=1.-smoothstep(.017,.14,abs(edge-.55));
			float facing=clamp(.44-.89*q.x-q.y*1.06,.04,1.);
			float broken=smoothstep(.14,.71,grain.g*.78+grain.b*.51+rim_uv.x*.72);
			float wall=smoothstep(.18,.51,edge);
			if(k==5.) mud=vec3(.258,.281,.304);
			vec3 base=mix(dark,mud,wall);
			base*=.68+.49*(1.-facing)*wall;
			if(k==5.) base+=vec3(.38,.429,.475)*lip*facing*broken;
			else base+=vec3(.33,.261,.18)*lip*facing*broken;
			if(k==1.&&edge>.45)base=mix(base,vec3(.18,.18,.19),step(.71,grain.b));
			base+=vec3((grain.b-.5)*.145);
			base=mix(base,vec3(.178,.215,.24)+grain.g*.064,(1.-smoothstep(.22,.39,edge))*surface_state.x);
			float thrown=step(.81,grain.b)*step(edge,1.)*(.28+.5*grain.g);
			float falloff=1.-smoothstep(.43,.87,edge);
			ink=vec4(base,max(thrown,falloff*(1.-.36*wall*(1.-broken))));
		}
	}
	ink.rgb=daylight(ink.rgb,cloud(projected));
	COLOR=ink;
}
