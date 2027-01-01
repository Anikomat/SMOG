#include "res://view/motion_clock.gdshaderinc"
#include "res://view/crater.gdshaderinc"

uniform bool scenery=false;
uniform vec4 stamp_view;
uniform sampler2D decals : filter_nearest,repeat_disable;
uniform sampler2D fog : filter_nearest,repeat_disable;
uniform vec2 period;
uniform sampler2D endpoints : filter_nearest,repeat_disable;
uniform sampler2D heights : filter_linear,repeat_disable;
uniform float world_scale=1.;
uniform bool between=false;
uniform vec2 phase_pair;
uniform float zoom=1.;
uniform vec4 pixel_profile=vec4(0.,0.,0.,1.);
#ifdef UNIT_EDGE
varying float rim;
#endif
varying vec3 world;
varying vec3 local;
varying flat vec2 base;
varying flat vec4 marks;
varying flat float kind;

float alt(vec2 p){
	vec2 st=(p/world_scale+.5)/vec2(textureSize(heights,0));
	return dot(textureLod(heights,st,0.).rg,vec2(65280.,255.))*world_scale*.018042196+crater_lift(p,world_scale)*1.154700538;
}
mat2 rot2(float a){
	return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
}
void vertex(){
	marks=INSTANCE_CUSTOM;
#ifdef UNIT_EDGE
	vec3 center=MODEL_MATRIX[3].xyz;
	if(marks.w>0.) center+=MODEL_MATRIX[1].xyz*.85;
#endif
	base=MODEL_MATRIX[3].xz*.70710678;
	local=VERTEX;
	float material=round(COLOR.a*255.);
	kind=material;
	if(scenery){
		if(material==32.&&fine){
			// Rotate the wind into each tree's local axes. Otherwise a row
			// of randomly oriented trees bends in random directions.
			float speed=length(breeze);
			vec2 dir=breeze/max(.001,speed);
			float gust=sin(dot(MODEL_MATRIX[3].xz,dir)*.19-seconds*(1.85+smoothstep(0.,12.,speed)*1.5));
			float flutter=sin(seconds*3.17+marks.x*71.+local.y*3.4);
			float pull=(.46+.4*gust+.14*flutter)*.055*min(1.7,speed*.115);
			vec2 along=vec2(dot(normalize(MODEL_MATRIX[0].xz),dir),dot(normalize(MODEL_MATRIX[2].xz),dir));
			VERTEX.xz+=along*pull*smoothstep(.12,1.,VERTEX.y);
		}
	}else{
		kind=mod(material,8.);
		if(material>=88.){
			// UV holds the hub, UV2.x the inverse tyre radius. The signed
			// distance is accumulated by the simulation, not the camera.
			VERTEX.xy=rot2(-marks.z*UV2.x)*(VERTEX.xy-UV)+UV;
		}else if(material>=64.){
			// M109 family, light carriage and the open 203 mm carriage.
			// Keep the breech on its trunnion through elevation and recoil.
			vec2 bearing=material>=80.?vec2(-.076,1.016):(material>=72.?vec2(1.129,.49):vec2(1.446,.586));
			VERTEX.x-=marks.y;
			VERTEX.xy=rot2(marks.z)*(VERTEX.xy-bearing)+bearing;
		}else if(material>=56.){
			// Gepard barrels use recoil while marks.z drives the radar.
			VERTEX.x-=marks.y;
		}else if(material>=32.){
			float pivot=material>=48.?-1.57:(material>=40.?0.:-1.27);
			VERTEX.xz=rot2(marks.z)*(VERTEX.xz-vec2(pivot,0.))+vec2(pivot,0.);
		}else if(material>=24.){
			VERTEX.xy=rot2(marks.x>=8.?0.:seconds*30.)*(VERTEX.xy-vec2(-10.19,3.12))+vec2(-10.19,3.12);
		}else if(material>=16.){
			VERTEX.xz=rot2(marks.z)*VERTEX.xz;
		}else if(material>=8.){
			VERTEX.x-=marks.y;
			VERTEX.xy=rot2(marks.z)*VERTEX.xy;
		}
		if(between && abs(marks.w)>=.5){
			// The sign distinguishes a moving turret from its own hull.
			int id=int(abs(marks.w)-.5);
			ivec2 address=ivec2(id%256,id/256);
			vec4 pair=texelFetch(endpoints,address,0);
			vec3 turn=texelFetch(endpoints,address+ivec2(0,textureSize(endpoints,0).y/2),0).xyz;
			vec2 at=motion_phases(phase_pair,turn.z);
			vec2 yaw=turn.xy*(at.y-at.x);
			vec2 from=mix(pair.xy,pair.zw,at.x);
			vec2 to=mix(pair.xy,pair.zw,at.y);
			vec2 step3=(to-from)*1.41421356;
			if(marks.w<0.){
				// The pivot follows the hull; the barrel rotates independently.
				vec2 pivot=(base-from)*1.41421356;
				step3+=rot2(yaw.x)*pivot-pivot;
				VERTEX.xz=rot2(yaw.y)*VERTEX.xz;
			}else{
				VERTEX.xz=rot2(yaw.x)*VERTEX.xz;
			}
			vec3 d=vec3(step3.x,alt(to)-alt(from),step3.y);
#ifdef UNIT_EDGE
			center+=d;
#endif
			mat3 R=mat3(MODEL_MATRIX);
			VERTEX+=transpose(R)*d/max(vec3(.00001),vec3(dot(R[0],R[0]),dot(R[1],R[1]),dot(R[2],R[2])));
		}
	}
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
#ifdef UNIT_EDGE
	// Grow the silhouette in camera space, not in metres. The shell sits
	// behind the original surface and still obeys the scene depth test.
	vec4 eye=VIEW_MATRIX*vec4(world,1.);
	vec2 radial=(mat3(VIEW_MATRIX)*(world-center)).xy;
	float width=(.84+.18*pixel_profile.y+.36*pixel_profile.z)/clamp(pixel_profile.w,.72,1.08);
	rim=smoothstep(.36,.92,dot(normalize(radial+vec2(.0001)),vec2(-.48,.878)));
	eye.xy+=radial*inversesqrt(dot(radial,radial)+.012)*(width/zoom);
	eye.z-=.82*length(MODEL_MATRIX[1].xyz)+.68/zoom;
	POSITION=marks.x>=8.?vec4(-2.,-2.,0.,1.):PROJECTION_MATRIX*eye;
#endif
}
