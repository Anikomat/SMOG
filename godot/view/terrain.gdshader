shader_type canvas_item;
#include "res://view/weather.gdshaderinc"
uniform sampler2D relief : filter_linear,repeat_disable;
uniform sampler2D horizons : filter_nearest,repeat_disable;
uniform bool baked = false;
uniform sampler2D fog : filter_nearest,repeat_disable;
uniform sampler2D depthmap : filter_nearest,repeat_disable;
uniform sampler2D ownership : filter_nearest,repeat_disable;
uniform float extent;
uniform float world_scale = 1.0;
uniform vec2 origin;
uniform float zoom;
uniform vec2 period;
uniform bool control;
varying vec2 projected;

void vertex(){
	projected=((MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy-origin)/zoom;
}

void fragment(){
	vec2 st=projected/extent;
	st.x=st.x*.5+.5;
	vec2 packed_z = round(texture(depthmap,st).rg * 255.);
	float h = packed_z.x < 128. ? dot(packed_z,vec2(256.,1.))*world_scale/64. : 0.;
	vec2 p = projected;
	p = vec2(p.y+p.x*.5,p.y-p.x*.5)+h;
	vec3 col = texture(TEXTURE,UV).rgb;
	if(baked && fine){
		vec2 addr3=clamp(p/extent,vec2(.0),vec2(1.));
		vec3 lit=texture(relief,addr3).rgb;
		vec3 crest=texture(horizons,addr3).rgb;
		vec2 gradient=(lit.rg*255.-128.)/188.;
		float tile=round(crest.b*7.96875);
		float axis=mix(crest.g,crest.r,sun.x*.5+.5)*.64;
		float shade=(1.-smoothstep(sun.y*.75-.017,sun.y*.75+.084,axis))*.38*sun.z;
		float strength=1.-weather.x*.72;
		float light=clamp(dot(gradient,sun_axis()),-.60,.68);
		// Suppress the old painted hill highlight at grazing sun angles.
		float rock=clamp(length(gradient)*2.7,0.,1.);
		float contour=dot(gradient,vec2(.62,.37));
		col*=clamp(1.+light*.85*strength*(1.26-.5*sun.y)-contour*.28,.62,1.39);
		col*=(.68+.32*lit.b)*(1.-shade*strength);
		bool water=tile==5.|| (col.b>col.r*1.94&&col.b>col.g*1.12&&col.b>.32);
		vec2 st2=floor(projected*5.)/5.;
		if(water){
			vec2 w=st2*vec2(.006,.038);
			float k=texture(sky_noise,w-vec2(.022,.057)*seconds).g;
			float l=texture(sky_noise,w*vec2(.38,.67)+vec2(.041,.036)*seconds).g;
			float gleam=smoothstep(1.37,1.63,l+k);
			float ripple=rain_ripples(projected,zoom);
			col+=vec3(.53,.68,.73)*((k-.48)*.12+gleam*.36*strength+ripple*.32);
		}else if(surface_state.x+surface_state.y>.002){
			vec3 grit=texture(sky_noise,st2*vec2(.0021,.0033)).rgb;
			float road=tile==1.||tile==6.?1.:0.;
			float pooling=smoothstep(.57,.71,grit.g+(grit.r-.5)*.48)
				*(1.-rock)*surface_state.x;
			col*=vec3(1.)-surface_state.x*vec3(.18,.15,.10);
			vec3 puddle=vec3(.31,.398,.45)+vec3(.14,.15,.12)*grit.r;
			col=mix(col,puddle,pooling*(.46+road*.1));
			col+=pooling*smoothstep(.80,.93,grit.b)*.084;
			if(pooling>.05) col+=vec3(.18,.22,.24)*pooling*rain_ripples(projected,zoom);
			float ice=surface_state.y*(1.-surface_state.w*.78);
			float white=smoothstep(.73,1.04,ice+grit.r*.42+grit.g*.33-rock*.21-road*.23);
			col=mix(col,vec3(.745,.821,.87)*(.95+.11*grit.g+light*.33),white*.9);
		}
	}
	col=local_light(daylight(col,cloud(projected)),projected*zoom+origin);
	// One odd-row address drives both layers, including at tile boundaries.
	vec2 a=floor(p/period+.5);
	vec2 b=floor(p/period)+.5;
	vec2 d=p-a*period, e=p-b*period;
	vec2 c=dot(d,d)<=dot(e,e)?a:b;

	vec2 addr=(vec2(floor(c.x),c.y*2.)+.5)/vec2(textureSize(fog,0));
	float light=texture(fog,addr).r;
	col=ground_fog(col,light);
	if(control && light>.6){
		float team=round(texture(ownership,addr).r*255.);
		if(team>0.) col=mix(col,team<1.5?vec3(.09,.61,.88):vec3(.94,.22,.13),.32);
	}


	float edge=min(min(p.x,p.y),min(extent-p.x,extent-p.y));
	if(edge<0.) col=mix(col,vec3(.035,.085,.105),.73);
	COLOR=vec4(col,1.);
}
