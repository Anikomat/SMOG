shader_type canvas_item;
#include "res://view/weather.gdshaderinc"
#include "res://view/motion_clock.gdshaderinc"
#include "res://view/crater.gdshaderinc"
uniform bool wreck_pass = false;
uniform bool between=false;
uniform sampler2D endpoints : filter_nearest,repeat_disable;
uniform sampler2D elevation_map : filter_linear,repeat_disable;
uniform vec2 phase_pair;
uniform vec2 pan_delta;
uniform bool use_canopy = false;
uniform sampler2D canopy : filter_nearest,repeat_disable;
uniform vec2 canvas;

// One instance per soldier or vehicle. Compute all atlas addresses at the
// vertices. Coordinates inside the billboard are projected model metres.
uniform sampler2D depthmap : filter_nearest,repeat_disable;
uniform sampler2D marchers : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D mounts : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D generations : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D defence : source_color,filter_nearest_mipmap,repeat_disable;
uniform float sweep;
uniform vec4 pivots[18];
uniform vec2 origin;
uniform float zoom;
uniform float extent;
uniform float world_scale = 1.0;
varying flat float variant;
varying flat vec4 info;
varying flat vec3 base;   // texel origin and ground plane
varying flat vec4 head;   // turret texel origin and projected pivot
varying flat vec2 aft;
varying vec2 world_pixel;

vec2 forward_axis(float column){
	float a=(column+4.)*.19634954085;
	return vec2(cos(a),sin(a)*.5);
}
float altitude(vec2 pos){
	vec2 uv=(pos/world_scale+.5)/vec2(textureSize(elevation_map,0));
	return dot(textureLod(elevation_map,uv,0.).rg,vec2(65280.,255.))*(world_scale/64.)+crater_lift(pos,world_scale);
}
void vertex(){
	info=INSTANCE_CUSTOM;
	vec2 delta=vec2(0.);
	if(between){
		ivec2 address=ivec2(INSTANCE_ID%256,INSTANCE_ID/256);
		vec4 pair=texelFetch(endpoints,address,0);
		float wait_time=texelFetch(endpoints,address+ivec2(0,textureSize(endpoints,0).y/2),0).z;
		vec2 at=motion_phases(phase_pair,wait_time);
		vec2 src=mix(pair.xy,pair.zw,at.x);
		vec2 dst=mix(pair.xy,pair.zw,at.y);
		vec2 d=dst-src;
		float advance=(d.x+d.y)*.5;
		delta=vec2(d.x-d.y,advance+altitude(src)-altitude(dst))*zoom+pan_delta;
		VERTEX+=delta/vec2(MODEL_MATRIX[0].x,MODEL_MATRIX[1].y);
		info.w+=advance;
	}
	variant=0.;
	world_pixel=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
	float col=mod(info.x,32.);
	float phase=floor(info.x/32.);
	float id=mod(info.y,18.);
	float extra=floor(info.y/36.);
	bool soldier=id==0.||id==6.||id==7.;
	aft=-forward_axis(col);
	head=vec4(-1.);
	if(soldier){
		float tile=(extra*32.+phase)*32.+col;
		base.xy=vec2(mod(tile,64.),floor(tile/64.))*vec2(56.,48.);
		base.z=(MODEL_MATRIX[3].y+delta.y-origin.y+MODEL_MATRIX[1].y*(.88/4.8))/zoom;
	}else{
		float model=id-(id<=5.?1.:3.);
		float roll=mod(phase,4.);
		float tile=(model*4.+roll)*32.+col;
		base.xy=vec2(mod(tile,40.),floor(tile/40.))*vec2(100.,72.);
		vec4 pivot=pivots[int(id)];
		base.z=(MODEL_MATRIX[3].y+delta.y-origin.y+MODEL_MATRIX[1].y*(1.5/18.4))/zoom;
		if(phase>=32.){
			float model_aa=floor((phase-32.)*.25);
			float chassis=model_aa==0.?0.:(model_aa==3.?2.:1.);
			float dish=mod(sweep+mod(col,3.),4.);
			base.xy=vec2(col,chassis*4.+roll)*vec2(112.,80.);
			head.xy=vec2(extra,(3.+model_aa)*4.+dish)*vec2(112.,80.);
			head.zw=vec2(0.);
		}else if(pivot.w>=0.){
			float pose=floor(phase/4.);
			float turret_row=pivot.w*3.+pose;
			if(pose>=3.){
				turret_row=36.+(id==4.?0.:(id==14.?4.:8.))+pose-3.;
			}
			float compression=roll==1.?.010:(roll==2.?.018:(roll==3.?.008:0.));
			float gen=floor(info.z*.25);
			if(gen>0.){
				// Atlas order matches work/air/vehicles.cjs.
				float group=id==1.?0.:(id==2.?1.:(id==8.?2.:(id==9.?3.:(id==10.?4.:(id==11.?5.:(id==12.?6.:-1.))))));
				if(group>=0.){
					turret_row=(gen-1.)*21.+group*3.+pose;
					variant=1.;
				}else if(id==4.&&gen==2.){
					turret_row=42.+pose;
					variant=1.;
				}
			}
			head.xy=vec2(extra,turret_row)*vec2(120.,80.);
			head.zw=-aft*pivot.x+forward_axis(extra)*pivot.z-vec2(0.,(pivot.y-compression)*.8660254);
		}
	}
}
bool inside(vec2 p,vec2 box){
	return p.x>=0.&&p.y>=0.&&p.x<box.x&&p.y<box.y;
}
void fragment(){
	// QuadMesh has its UV origin on the bottom edge in this CanvasItem.
	vec2 uv=vec2(UV.x,1.-UV.y);
	float row=mod(info.y,36.);
	float id=mod(row,18.);
	bool soldier=id==0.||id==6.||id==7.;
	float span=soldier?4.8:18.4;
	float shift=soldier?.88:1.5;
	vec2 p=(uv-.5)*span-vec2(0.,shift);
	float width=1./max(fwidth(uv.x),.0001);
	float scale=width/span;
	// All tile origins and sizes are multiples of four. Restrict the mip
	// chain to these aligned levels so even fine barrels keep coverage.
	float rate=scale/(soldier?16.:8.);
	float lod=rate<.35?2.:(rate<.74?1.:0.);
	vec4 color=vec4(0.);
	if(soldier){
		vec2 texel=floor(p*16.)+vec2(28.,34.);
		if(inside(texel,vec2(56.,48.)))
			color=textureLod(marchers,(base.xy+texel+.5)/vec2(3584.,3840.),lod);
	}else if(info.x>=1024.){
		vec2 texel=floor(p*8.)+vec2(56.,51.);
		if(inside(texel,vec2(112.,80.))){
			color=textureLod(defence,(base.xy+texel+.5)/vec2(3584.,2240.),lod);
			vec4 turret=textureLod(defence,(head.xy+texel+.5)/vec2(3584.,2240.),lod);
			if(lod>0.) turret.a=smoothstep(.04,.52,turret.a);
			color.rgb=mix(color.rgb,turret.rgb,turret.a);
			color.a=max(color.a,turret.a);
		}
	}else{
		vec2 texel=floor(p*8.)+vec2(50.,44.);
		if(inside(texel,vec2(100.,72.)))
			color=textureLod(TEXTURE,(base.xy+texel+.5)/vec2(4000.,3456.),lod);
		texel=floor((p-head.zw)*8.)+vec2(60.,52.);
		if(head.x>=0.&&inside(texel,vec2(120.,80.))){
			vec4 top;
			if(variant>.5) top=textureLod(generations,(head.xy+texel+.5)/vec2(3840.,3920.),lod);
			else top=textureLod(mounts,(head.xy+texel+.5)/vec2(3840.,3840.),lod);
			if(lod>0.) top.a=smoothstep(.045,.53,top.a);
			color.rgb=mix(color.rgb,top.rgb,top.a);
			color.a=max(color.a,top.a);
		}
	}
	if(lod>0.) color.a=min(1.,color.a*(soldier?1.48:1.12));
	if(color.b-color.r<.48 && color.a>.45){
		float generation=floor(info.z*.25);
		if(generation==1.) color.rgb*=vec3(1.16,1.015,.84);
		if(generation==2.) color.rgb*=vec3(.84,.97,1.12);
	}
	// The painter reserves saturated cyan for recognition markings.
	if(row>=18.){
		if(color.b-color.r>.60&&color.b>.8) color.rgb=vec3(1.,.24,.13);
		else color.rgb*=vec3(1.09,.96,.87);
	}
	color.rgb=color.rgb*vec3(1.03,1.01,.97)+vec3(.018,.014,.01);
	if(mod(info.z,4.)>1.5&&zoom>1.6&&color.a<.05){
		float phase=mod(floor(info.x/32.),4.);
		vec2 q=floor(6.*(p-aft*((soldier?.46:3.5)+phase*.22)));
		q.y+=phase*.6;
		float grain=fract(dot(q,vec2(.37,.71))+.43*phase);
		float strength=1.-dot(q,q)/(soldier?7.:53.+phase*9.);
		color=vec4(.82,.71,.5,max(0.,strength)*(.18+grain*.29)*(soldier?.36:1.));
	}
	if(color.a>.01){
		vec2 xy=(world_pixel-origin)/zoom;
		if(wreck_pass){
			float ash=fract(sin(dot(floor(p*8.),vec2(19.19,45.12)))*16343.);
			float grade=dot(color.rgb,vec3(.33,.55,.12));
			float rust=smoothstep(.49,.87,ash)*.55;
			color.rgb=mix(vec3(.068,.066,.060)+grade*vec3(.38,.34,.29),vec3(.41,.241,.13)*(.53+grade),rust);
			if(ash<.08&&p.y<-.3)color.rgb*=.33;
			if(p.y<-.55)color.rgb=mix(color.rgb,vec3(.68,.75,.82),surface_state.y*.48*step(.65,ash));
		}
		color.rgb=local_light(daylight(color.rgb,cloud(xy)),world_pixel);
		if(!wreck_pass&&use_canopy){
			vec2 z=round(texture(canopy,world_pixel/canvas).rg*255.);
			float obstacle=(dot(z,vec2(256.,1.))-1.)/12.;
			if(obstacle>info.w+1.2){
				float screen=mod(floor(p.x*8.)+floor(p.y*8.),2.);
				color.a*=.25+.30*screen;
				color.rgb=mix(color.rgb,row<18.?vec3(.38,.84,.92):vec3(1.,.45,.26),.29);
			}
		}
		vec2 dp=round(texture(depthmap,xy/vec2(2.*extent,extent)+vec2(.5,0.)).rg*255.);
		float depth=dot(dp,vec2(256.,1.));
		bool object=depth>=32768.;
		bool hidden=object ? ((depth-32768.)/6.-512.)*world_scale>info.w+1.35 :
			depth*world_scale/64.>max(info.w-base.z+1.15,info.w-xy.y+1.1);
		if(hidden){
			float stipple=mod(floor(p.x*8.)+floor(p.y*8.),2.);
			color.rgb=mix(color.rgb,row<18.?vec3(.38,.84,.92):vec3(1.,.45,.26),.31);
			color.a*=.30+.34*stipple;
		}
	}
	COLOR=color;
}
