shader_type canvas_item;
render_mode unshaded;
#include "res://view/motion_clock.gdshaderinc"

// The ground decal viewport is the only consumer of this batch.
// Each transform is anchored at the unit's ground contact point.
uniform vec2 footprint[21];
uniform float metre;
uniform float view_sign=1.;
uniform bool between=false;
uniform sampler2D endpoints : filter_nearest,repeat_disable;
uniform float zoom=1.;
uniform vec2 phase_pair;
uniform vec2 pan_delta;
varying flat float role;

void vertex(){
	role=INSTANCE_CUSTOM.x;
	float yaw=INSTANCE_CUSTOM.y;
	vec2 delta=vec2(0.,INSTANCE_CUSTOM.w);
	if(between){
		ivec2 address=ivec2(INSTANCE_ID%256,INSTANCE_ID/256);
		vec4 pair=texelFetch(endpoints,address,0);
		vec3 data=texelFetch(endpoints,address+ivec2(0,textureSize(endpoints,0).y/2),0).xyz;
		vec2 at=motion_phases(phase_pair,data.z);
		yaw+=data.x*(at.y-at.x);
		vec2 src=mix(pair.xy,pair.zw,at.x);
		vec2 dst=mix(pair.xy,pair.zw,at.y);
		vec2 a=vec2(src.x-src.y,(src.x+src.y)*.5)*zoom;
		vec2 b=vec2(dst.x-dst.y,(dst.x+dst.y)*.5)*zoom;
		delta+=floor(b*view_sign+.5)-floor(a*view_sign+.5)+pan_delta;
	}
	vec2 ext=footprint[int(clamp(role,0.,20.))];
	vec2 uv=VERTEX*ext*2.62*zoom*metre;
	vec2 p=vec2(cos(yaw)*uv.x-sin(yaw)*uv.y,sin(yaw)*uv.x+cos(yaw)*uv.y);
	VERTEX=p*vec2(1.,.5)+delta;
}
void fragment(){
	vec2 a=abs(UV*2.-1.);
	float d=role<.5?dot(a,a):dot(a*a,a*a);
	float cover=1.-smoothstep(.16,.94,d);
	COLOR=vec4(.018,.025,.026,cover*(role<.5?.39:.41)*smoothstep(2.,3.2,zoom));
}