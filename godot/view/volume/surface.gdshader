shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;
#include "res://view/weather.gdshaderinc"
#include "res://view/volume/pixel.gdshaderinc"
#include "res://view/ground_detail.gdshaderinc"
#include "res://view/scorched.gdshaderinc"

uniform sampler2D heights : filter_linear,repeat_disable;
uniform sampler2D soil : filter_linear_mipmap,repeat_disable;
uniform sampler2D relief : filter_linear,repeat_disable;
uniform sampler2D horizons : filter_nearest,repeat_disable;
uniform sampler2D fog : filter_nearest,repeat_disable;
uniform sampler2D ownership : filter_nearest,repeat_disable;
uniform vec4 stamp_view;
uniform float view_sign=1.;
uniform sampler2D decals : filter_nearest,repeat_disable;
uniform sampler2DArray pages : filter_linear,repeat_disable;
uniform sampler2D slots : filter_nearest,repeat_disable;
uniform bool detailed=false;
uniform bool control=false;
uniform bool baked=false;
uniform float page_count=1.;
uniform float world_scale=1.;
uniform vec4 pixel_profile=vec4(0.,0.,0.,1.);
uniform float extent=1000.;
uniform vec2 period;
varying vec2 cell;
varying float offset;
#include "res://view/volume/water.gdshaderinc"

void vertex(){
	vec2 xy=(MODEL_MATRIX*vec4(VERTEX,1.)).xz*.707106781;
	cell=xy;
	vec2 uv=(xy/world_scale+.5)/vec2(textureSize(heights,0));
	offset=dot(textureLod(heights,uv,0.).rg,vec2(65280.,255.))*world_scale/64.;
	offset+=crater_lift(xy,world_scale);
	VERTEX.y=offset*1.154700538;
}
void fragment(){
	vec2 uv=clamp(cell/extent,vec2(0.),vec2(.999999));
	vec3 c=texture(soil,uv).rgb;
	float pixels=stamp_view.z*pixel_profile.w*world_scale;
	float near_ground=surface_fade(pixels);
	float close_brush=ground_fade(pixels);
	if(detailed){
		vec2 page=uv*page_count;
		float k=round(texelFetch(slots,ivec2(floor(page)),0).r*255.);
		if(k>.5){
			// Preserve the painted texel centre and filter only its boundary.
			vec2 dim=vec2(textureSize(pages,0).xy);
			vec2 q=fract(page)*dim-.5;
			vec2 snap=(floor(q)+.5+smoothstep(vec2(.19),vec2(.81),fract(q)))/dim;
			if(urban)snap=mix(fract(page),snap,smoothstep(1.8,4.2,pixels));
			vec3 paint=textureLod(pages,vec3(snap,k-1.),0.).rgb;
			if(close_brush>.001){
				// Resolve the low-resolution palette stipple into an albedo.
				// Keep authored strokes, then add finer world-locked pigment.
				vec2 t=fract(page);
				vec2 f=vec2(.84)/dim;
				vec3 plane_tone=(textureLod(pages,vec3(t+f,k-1.),0.).rgb+
				                 textureLod(pages,vec3(t-f,k-1.),0.).rgb+
				                 textureLod(pages,vec3(t+vec2(f.x,-f.y),k-1.),0.).rgb+
				                 textureLod(pages,vec3(t+vec2(-f.x,f.y),k-1.),0.).rgb)*.25;
				float edge=smoothstep(.084,.29,length(plane_tone-paint));
				paint=mix(paint,plane_tone,close_brush*(.79-.61*edge));
			}
			// At one rendered pixel per source texel, use the detailed pages.
			// Linear filtering at the first transition avoids snapping to a texel.
			float blend=urban?smoothstep(1.09,2.32,pixels):smoothstep(2.72,4.35,stamp_view.z);
			c=mix(c,paint,blend);
		}
	}
	vec2 plane=view_sign*vec2(cell.x-cell.y,(cell.x+cell.y)*.5)-vec2(0.,offset);
	// Fade in a brush cell only when the camera resolves its full width.
	// At half width adjacent samples would all change phase on the same frame.
	float brush=smoothstep(.72,1.38,stamp_view.z*pixel_profile.w/5.);
	vec2 grad=vec2(0.);
	float water_depth=-1.;
	float sheen=0.;
	if(baked){
		vec3 irradiance=texture(relief,uv).rgb;
		grad=(irradiance.rg*255.-128.)/188.;
		vec3 ridge=texture(horizons,uv).rgb;
		float kind=round(ridge.b*7.96875);
		float side=mix(ridge.g,ridge.r,sun.x*.5+.5)*.64;
		float occ=(1.-smoothstep(sun.y*.75-.017,sun.y*.75+.084,side))*.34*sun.z;
		float rock=clamp(length(grad)*2.7,0.,1.);
		float gain=1.;
		float daylight_gain=1.;
		if(fine){
			float light=clamp(dot(grad,sun_axis()),-.60,.65);
			gain=clamp(1.+light*.48*(1.-weather.x*.65)-dot(grad,vec2(.56,.32))*.23,.67,1.32);
			daylight_gain=(.69+.31*irradiance.b)*(1.-occ*(1.-weather.x*.72));
		}
		vec3 lit=c*gain*daylight_gain;
		bool river=(lit.b>lit.r*1.57&&lit.b>lit.g*1.12&&lit.b>.24);
		bool shore=surface_state.w<.5 && offset<.46 && lit.g>lit.r*1.43 && lit.b>=lit.r*.91 && lit.b>.154 && lit.g>lit.b;
		vec2 cover=ground_mask(uv,reflecting?1.:near_ground);
		bool mapped=cover_ready && (reflecting || near_ground>.001);
		bool wet=mapped ? cover.y<0. : river||shore;
		if(wet)water_depth=mapped?-cover.y:3.;
		if(!wet && near_ground>.001){
			lit=ground_close(c,cell/world_scale,cover,pixels,rock,kind,offset/(world_scale*1.28))*gain*daylight_gain;
		}
		c=lit;
		vec2 st=mix(plane,(floor(plane*5.)+.5)/5.,brush*(1.-near_ground));
		if((wet||((river||shore) && near_ground<1.)) && fine){
			// Authored water was painted top-down. Suppress diagonal baked
			// reflections and lay short wind ripples across the camera plane.
			vec2 w=st*vec2(.006,.038);
			float k=texture(sky_noise,w-vec2(.022,.057)*seconds).g;
			float l=texture(sky_noise,w*vec2(.38,.67)+vec2(.041,.036)*seconds).g;
			float shine=smoothstep(1.31,1.60,l+k);
			float grain=texture(sky_noise,w*vec2(4.,1.73)+vec2(seconds*.09)).b;
			float rings=rain_ripples(plane,stamp_view.z);
			float crest=floor((shine+.64*step(.80,k)*step(.58,grain))*4.)*.25;
			if(river) c=mix(c,vec3(.054,.234,.413)*(.9+.24*l),.69);
			else c=mix(c,vec3(.088,.34,.37)*(.79+.31*l),.78);
			c+=vec3(.48,.77,.87)*((k-.46)*.134+crest*.45+rings*.32+(grain-.5)*.071);
			if(wet)c=wavelets(c,cell/world_scale,plane,pixels,stamp_view.z,-cover.y);
			else c=mix(c,lit,near_ground);
		}else if(!wet && surface_state.x+surface_state.y>.002){
			vec3 grain=texture(sky_noise,st*vec2(.0021,.0033)).rgb;
			float road=kind==1.||kind==6.?1.:0.;
			float puddle=smoothstep(.57,.71,grain.g+(grain.r-.5)*.48)*(1.-rock)*surface_state.x;
			sheen=puddle*(.34+.54*road);
			c*=vec3(1.)-surface_state.x*vec3(.2,.17,.11);
			c=mix(c,vec3(.31,.39,.45)+vec3(.17,.19,.15)*grain.r,puddle*(.42+road*.13));
			if(puddle>.05) c+=vec3(.18,.22,.24)*puddle*rain_ripples(plane,stamp_view.z);
			float ice=surface_state.y*(1.-surface_state.w*.78);
			float white=smoothstep(.71,1.03,ice+grain.r*.42+grain.g*.33-rock*.21-road*.23);
			c=mix(c,vec3(.76,.84,.88)*(.93+.13*grain.g),white*.94);
		}
	}
	vec2 a=floor(cell/period+.5),b=floor(cell/period)+.5;
	vec2 d=cell-a*period,e=cell-b*period;
	vec2 h=dot(d,d)<=dot(e,e)?a:b;
	vec2 addr=(vec2(floor(h.x),h.y*2.)+.5)/vec2(textureSize(fog,0));
	float seen=texture(fog,addr).r;
	// The atlas keeps its fine terrain detail beneath the shared light ramp.
	float far_view=pixel_profile.y;
	// Soften terrain noise only, maintaining easy separation of live units.
	c=mix(c,vec3(tone(c)),.085*far_view);
	c=stepped_paint(c,mix(30.,42.,pixel_profile.z)+(urban?30.*smoothstep(.58,1.9,pixels):0.),.5+(checker(floor(plane*5.))-.5)*(.30-.22*far_view)*brush*(1.-near_ground));
	if(crater_pitch>0. && (!baked || round(texture(horizons,uv).b*7.96875)!=5.))c=scar_color(c,cell);
	c=daylight(c,cloud(plane));
	if(fine && reflecting){
		if(water_depth>=0.){
			c=water_light(c,plane,offset,water_depth,stamp_view.z,weather.x);
		}else if(sheen>.01){
			vec3 wet=water_light(c,plane,offset,2.,stamp_view.z,weather.x);
			c=mix(c,wet,sheen*(1.-surface_state.y)*.77);
		}
	}
	vec2 stamp_at=plane*stamp_view.z+stamp_view.xy;
	// Reconstruct a world-ground UV before the camera's height offset.
	vec2 print_at=vec2(stamp_at.x,(stamp_at.y+offset*stamp_view.z)*stamp_view.w);
	vec4 print_mark=texture(decals,print_at/vec2(textureSize(decals,0)));
	c=mix(c,print_mark.rgb,print_mark.a);
	c=chart_fog(local_light(c,stamp_at),seen,far_view);
	if(control && seen>.6){
		float side=round(texture(ownership,addr).r*255.);
		if(side>0.)c=mix(c,side<1.5?vec3(.09,.61,.88):vec3(.94,.22,.13),.32);
	}
	vec3 n=normalize(vec3(-grad.x*.84,1.,-grad.y*.84));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	vec3 rgb=max(c,vec3(.0));
	ALBEDO=OUTPUT_IS_SRGB?rgb:pow(rgb,vec3(2.2));
	vec3 bounce=fine?vec3(.80,.925,1.09):vec3(1.);
	EMISSION=ALBEDO*(.52+.27*(1.-sun.z)+.15*weather.x)*bounce;
}
void light(){
	float nd=clamp(dot(NORMAL,LIGHT),0.,1.);
	if(!LIGHT_IS_DIRECTIONAL){
		DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*nd*1.38;
	}else{
		float ample=.49-.27*(1.-sun.z)-.15*weather.x;
		float contrast=(nd-clamp(sun.y,.26,.98))*.38;
		vec3 direct=fine?mix(vec3(1.35,1.16,1.01),vec3(1.78,.95,.58),sun.w):vec3(1.);
		DIFFUSE_LIGHT+=direct*max(.04,ample+contrast)*mix(fine?.14:.33,1.,ATTENUATION);
	}
}
