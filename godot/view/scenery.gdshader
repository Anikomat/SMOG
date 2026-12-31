shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"

uniform sampler2D bridge : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D surface_map : filter_nearest, repeat_disable;
uniform sampler2D fog : filter_nearest, repeat_disable;
uniform sampler2D lots : filter_nearest,repeat_disable;
varying flat vec3 lot;
varying flat vec2 axis;
uniform vec2 period;
uniform vec2 origin;
uniform float zoom;
// 0 albedo, 1 cast shadow, 2 contact, 3 depth-only in a small offscreen buffer.
uniform int pass_id;
varying flat vec4 obj;
varying flat vec2 floor_pos;
varying flat vec2 actual;
varying flat vec2 uv0;
varying flat vec2 span;
varying flat float species;
varying flat float stage;
varying vec2 loc;
const vec2 cells=vec2(16.,17.);
const float foot=.734375;

void vertex(){
	obj=INSTANCE_CUSTOM;
	float idx=abs(obj.x);
	lot=vec3(0.);
	axis=vec2(1.,0.);
	if(obj.x<0.){
		int id=int(obj.z);
		vec4 profile=texelFetch(lots,ivec2(id%256,id/256),0);
		lot=profile.xyz;
		axis=vec2(cos(profile.w),sin(profile.w));
	}
	species=mod(idx,68.);
	stage=floor(idx/68.);
	span=vec2(MODEL_MATRIX[0].x,MODEL_MATRIX[1].y)/zoom;
	floor_pos=(MODEL_MATRIX[3].xy-origin)/zoom+vec2(0.,span.y*.234375);
	actual=vec2(obj.y+floor_pos.x*.5,obj.y-floor_pos.x*.5);
	uv0=vec2(mod(idx,16.),floor(idx/16.));
	loc=vec2(obj.z<0.?1.-UV.x:UV.x,1.-UV.y);
	bool tree=species<28.;
	if(tree&&stage<2.&&fine&&pass_id!=2){
		float phase=seconds*1.35+dot(drift_at_display(),vec2(.29,.48))+actual.x*.62+actual.y*.13;
		VERTEX.x+=(foot-loc.y)*(.009*sin(phase)+.0021*breeze.x*sin(phase*1.69));
	}
	if(pass_id==1){
		// Sun-projected silhouette. Keep the roots fixed while the sun moves.
		float length_factor=min(1.84,.50/(.24+sun.y));
		float h=max(-.18,foot-loc.y);
		VERTEX.x+=h*length_factor*sun.x*span.y/span.x;
		VERTEX.y=.234375+h*length_factor*(.42+.19*abs(sun.x));
	}
}
// Orthographic ray through one yawed lot. Pixel, contact shadow and the
// unit occlusion buffer all share this intersection. q is height in map units.
vec4 apartment(vec2 plane, out float depth, out vec3 surface){
	vec2 p=plane.y+vec2(.5,-.5)*plane.x;
	vec2 v=vec2(axis.x+axis.y,axis.x-axis.y);
	vec2 origin_local=vec2(dot(p,axis),dot(p,vec2(-axis.y,axis.x)));
	vec2 half_size=lot.xy*.5;
	vec2 inv=vec2(1.)/(mix(vec2(-1.),vec2(1.),step(vec2(0.),v))*max(abs(v),vec2(.000001)));
	vec2 a=(-half_size-origin_local)*inv;
	vec2 b=(half_size-origin_local)*inv;
	vec2 far_side=min(a,b), near_side=max(a,b);
	float roof=lot.z*(stage==3.?.09:(stage==2.?.73:1.));
	float q=min(roof,min(near_side.x,near_side.y));
	depth=plane.y+q;
	surface=vec3(.5,.5,.44);
	if(max(0.,max(far_side.x,far_side.y))>q)return vec4(0.);
	vec2 local=origin_local+v*q;
	float family=species-28.;
	bool industrial=family>=18.;
	float variant=fract(obj.z*.381966);
	vec3 wall=mix(vec3(.69,.64,.54),vec3(.55,.61,.62),variant);
	if(family==9.)wall=mix(wall,vec3(.72,.39,.26),.55);
	if(industrial)wall=mix(wall,vec3(.52,.56,.59),.53);
	if(q>=roof){
		vec2 gap=half_size-abs(local);
		wall=mix(wall,industrial?vec3(.37,.48,.51):vec3(.56,.57,.54),.78);
		if(family<8.)wall=mix(wall,vec3(.63,.30,.20),.7);
		wall*=.87+.1*step(.07,fract((local.x+local.y*.08)*.52));
		if(min(gap.x,gap.y)<.29)wall*=1.48;
		if(abs(local.y)<.8&&fract(local.x*.16+variant)<.27)wall*=1.3;
		surface.b=.78;
	}else{
		bool xside=near_side.x<near_side.y;
		float width=xside?lot.y:lot.x;
		float along=(xside?local.y:local.x)+.5*width;
		vec2 normal=xside?axis*sign(v.x):vec2(-axis.y,axis.x)*sign(v.y);
		surface.rg=.5+normal*.36;
		float floors=max(1.,round(lot.z/(industrial?4.:2.1)));
		float bay=along/width*max(1.,round(width/(industrial?3.6:1.85)));
		vec2 pane=vec2(bay,q/lot.z*floors);
		vec2 window=abs(fract(pane)-.5);
		wall*=.82+normal.y*.14;
		if(window.y>.461||window.x>.46)wall*=.77;
		if(window.y<.268&&window.x<.31){
			wall=mix(vec3(.10,.16,.18),vec3(.23,.30,.34),fract(floor(bay)*.35+variant));
			if(stage==0.&&fract(dot(floor(pane),vec2(.128,.743))+variant)>.841)surface.b=.98;
		}
		if(mod(floor(bay),5.)==1.&&window.y>.32)wall*=1.18;
		if(q<.55)wall*=.53;
	}
	if(stage>0.){
		float chips=fract(dot(floor(local*1.3),vec2(.73,.29))+floor(q)*.326);
		if(stage==3.)wall=mix(vec3(.19,.18,.17),vec3(.49,.42,.33),chips);
		else if(chips<stage*.23)wall*=.39;
	}
	return vec4(wall,1.);
}

void fragment(){
	vec2 st=(uv0+clamp(loc,vec2(.005),vec2(.995)))/cells;
	float lod=zoom<.62?3.:(zoom<1.23?2.:(zoom<3.6?1.:0.));
	vec3 oblique_mat=vec3(.5);
	float wall_depth=0.;
	vec4 pix;
	if(obj.x<0.)pix=apartment((loc-vec2(.5,foot))*span,wall_depth,oblique_mat);
	else pix=textureLod(TEXTURE,st,lod);
	if(species==55.){
		if(pass_id!=0)discard;
		vec2 deck_uv=vec2(loc.x,(loc.y+stage)*.25);
		pix=textureLod(bridge,deck_uv,zoom<1.1?3.:(zoom<2.5?2.:(zoom<5.?1.:0.)));
	}
	if(pix.a<.012)discard;
	if(pass_id==3){
		if(pix.a<.48||stage==3.||species==55.)discard;
		// Encode the front edge of the visible wall, not the back corner.
		float wall=species>=28.&&species<55.?max(0.,.15-abs(loc.x-.548)*.48)*span.x:.0;
		if(obj.x<0.)wall=wall_depth;
		float z=floor(clamp((obj.y+wall)*12.+1.,1.,65534.));
		COLOR=vec4(floor(z/256.),mod(z,256.),0.,255.)/255.;
	}else if(pass_id==1||pass_id==2){
		float ambient=pass_id==2?.39:.37*(.12+.88*sun.z)*(1.-.8*weather.x);
		if(pass_id==1&&species==55.)discard;
		COLOR=vec4(.046,.068,.090,pix.a*ambient);
	}else{
		vec3 mat=obj.x<0.?oblique_mat:(species==55.?vec3(.51,.55,.39):texture(surface_map,st).rgb);
		float light=visibility_at(fog,actual,period);
		vec3 c=pix.rgb;
		if(fine){
			vec2 slope=(mat.rg*255.-128.)*.0082;
			if(obj.z<0.)slope=slope.yx;
			float facing=dot(slope,sun_axis());
			float wet=surface_state.x;
			float frost=surface_state.y;
			bool lamp=mat.b>.95;
			float snow=lamp?0.:smoothstep(.45,.78,mat.b+frost*.58-.14)*min(1.,frost*2.);
			float scatter=texture(sky_noise,st*vec2(7.,11.)).g;
			snow*=.85+.15*scatter;
			vec3 ice=mix(vec3(.61,.718,.782),vec3(.948,.96,.915),mat.b);
			c=mix(c,ice,snow);
			if(species<28.){
				c*=vec3(.928,.92,.9);
				if(surface_state.w>.5) c=mix(c,c*vec3(.81,.98,1.23),.83);
			}
			c*=1.+clamp(facing*.39+.135,-.28,.22)*(1.-weather.x*.77);
			c*=1.-wet*.13;
			c+=max(0.,mat.b-.68)*wet*.21;
			if(lamp){
				float glow=(1.-sun.z)*.93*light;
				c=mix(c,vec3(1.76,1.19,.48),glow);
			}
		}
		c=local_light(daylight(c,cloud(floor_pos)),(floor_pos+(loc-vec2(.5,foot))*span)*zoom+origin);
		c=ground_fog(c,light);
		COLOR=vec4(c,min(1.,pix.a*(lod>0.?1.12:1.)));
	}
}
