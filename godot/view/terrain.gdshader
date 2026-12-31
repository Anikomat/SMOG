shader_type canvas_item;
#include "res://view/weather.gdshaderinc"
#include "res://view/ground_detail.gdshaderinc"
#include "res://view/scorched.gdshaderinc"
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

// Decode both bytes before filtering. A one-byte carry on an incline must
// not displace a narrow shoulder or produce stair steps in a rail.
float brush_height(vec2 st){
	ivec2 dim=textureSize(depthmap,0);
	vec2 texel=st*vec2(dim)-.5;
	ivec2 a=clamp(ivec2(floor(texel)),ivec2(0),dim-ivec2(1));
	ivec2 b=clamp(ivec2(floor(texel))+ivec2(1),ivec2(0),dim-ivec2(1));
	vec2 lo=mix(texelFetch(depthmap,a,0).rg,texelFetch(depthmap,ivec2(b.x,a.y),0).rg,fract(texel.x));
	vec2 hi=mix(texelFetch(depthmap,ivec2(a.x,b.y),0).rg,texelFetch(depthmap,b,0).rg,fract(texel.x));
	return dot(mix(lo,hi,fract(texel.y)),vec2(65280.,255.))*world_scale/64.;
}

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
	vec2 ground_uv=UV;
	if(crater_pitch>0.){
		vec2 original=p;
		float shift=crater_lift(p,world_scale);
		if(abs(shift)>.0001){
			// Along the camera ray a steep double impact can oscillate.
			// Bracket its contact inside the bounded deformation range.
			float lo=-18.*world_scale, hi=3.30*world_scale;
			for(int i=0;i<12;i++){
				shift=(lo+hi)*.5;
				if(crater_lift(original+vec2(shift),world_scale)>shift)lo=shift;
				else hi=shift;
			}
			p=original+vec2(shift);
			ground_uv.y+=shift/extent;
		}
	}
	vec3 col = texture(TEXTURE,ground_uv).rgb;
	float pixels=world_scale/max(max(length(dFdx(projected)),length(dFdy(projected))),.0001);
	float near_ground=surface_fade(pixels);
	float grain_amount=ground_fade(pixels);
	if(grain_amount>.001 && baked){
		// Keep fog addressing on the original nearest height sample.
		vec2 f=.84*TEXTURE_PIXEL_SIZE;
		vec3 base=(textureLod(TEXTURE,UV+f,0.).rgb+textureLod(TEXTURE,UV-f,0.).rgb+
			textureLod(TEXTURE,UV+vec2(f.x,-f.y),0.).rgb+textureLod(TEXTURE,UV+vec2(-f.x,f.y),0.).rgb)*.25;
		float edge=smoothstep(.084,.29,length(base-col));
		col=mix(col,base,grain_amount*(.79-.61*edge));
	}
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
		float gain=clamp(1.+light*.85*strength*(1.26-.5*sun.y)-contour*.28,.62,1.39);
		float ambient=(.68+.32*lit.b)*(1.-shade*strength);
		vec3 albedo=col*gain*ambient;
		bool water=tile==5.|| (albedo.b>albedo.r*1.94&&albedo.b>albedo.g*1.12&&albedo.b>.32);
		float soft_z=near_ground>.001?brush_height(st):h;
		vec2 xy=p+vec2(abs(soft_z-h)<4.?soft_z-h:0.);
		vec2 cover=ground_mask(xy/extent,near_ground);
		bool wet=cover_ready && near_ground>.001 ? cover.y<0. : water;
		if(!wet && near_ground>.001){
			albedo=ground_close(col,xy/world_scale,cover,pixels,rock,tile,soft_z/(world_scale*1.28))*gain*ambient;
		}
		col=albedo;
		vec2 st2=floor(projected*5.)/5.;
		if(near_ground>.001)st2=mix(st2,projected,near_ground);
		if(wet||(water && near_ground<1.)){
			vec2 w=st2*vec2(.006,.038);
			float k=texture(sky_noise,w-vec2(.022,.057)*seconds).g;
			float l=texture(sky_noise,w*vec2(.38,.67)+vec2(.041,.036)*seconds).g;
			float gleam=smoothstep(1.37,1.63,l+k);
			float ripple=rain_ripples(projected,zoom);
			col+=vec3(.53,.68,.73)*((k-.48)*.12+gleam*.36*strength+ripple*.32);
			if(wet)col=wavelets(col,xy/world_scale,projected,pixels,zoom,-cover.y);
			else col=mix(col,albedo,near_ground);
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
	if(crater_pitch>0. && (!baked || round(texture(horizons,p/extent).b*7.96875)!=5.))col=scar_color(col,p);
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
