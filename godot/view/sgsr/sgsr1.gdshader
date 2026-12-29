shader_type canvas_item;
render_mode unshaded,blend_disabled;
// Snapdragon Game Super Resolution 1, RGBA, directional filter.
// Copyright (c) 2025, Qualcomm Innovation Center, Inc. All rights reserved.
// SPDX-License-Identifier: BSD-3-Clause. See LICENSE.txt in this directory.
// Godot does not expose textureGather on GL. Sample the same twelve taps
// explicitly, using a bilinear base and green as the brightness proxy.
uniform float sharpness:hint_range(1.,2.)=1.75;
float sample_y(sampler2D tex,ivec2 q,ivec2 bound){
	return texelFetch(tex,clamp(q,ivec2(0),bound),0).g;
}
vec2 contribution(vec2 d,float c,vec2 dir,float variance){
	float across=dot(d,dir.yx);
	float r2=dot(d,d)+across*across*(.7*clamp(c*c*variance,0.,1.)-1.);
	float k=r2-4.;
	float weight=k*k*k*(r2-1.);
	return vec2(weight,c*weight);
}
void fragment(){
	ivec2 size=textureSize(TEXTURE,0);
	vec2 uv=UV*vec2(size)-.5;
	ivec2 at=ivec2(floor(uv)),end=size-ivec2(1);
	vec2 t=fract(uv);
	vec3 source=textureLod(TEXTURE,UV,0.).rgb;
	float f=sample_y(TEXTURE,at,end);
	float j=sample_y(TEXTURE,at+ivec2(0,1),end);
	float edge=abs(f-j)+abs(source.g-f)+abs(source.g-j);
	if(edge>8./255.){
		float g=sample_y(TEXTURE,at+ivec2(1,0),end);
		float k=sample_y(TEXTURE,at+ivec2(1,1),end);
		float mean=.25*(f+g+j+k);
		vec4 core=vec4(f,g,j,k)-mean;
		vec4 rows=vec4(sample_y(TEXTURE,at+ivec2(0,-1),end),sample_y(TEXTURE,at+ivec2(1,-1),end),
			sample_y(TEXTURE,at+ivec2(0,2),end),sample_y(TEXTURE,at+ivec2(1,2),end))-mean;
		vec4 sides=vec4(sample_y(TEXTURE,at+ivec2(-1,0),end),sample_y(TEXTURE,at+ivec2(2,0),end),
			sample_y(TEXTURE,at+ivec2(-1,1),end),sample_y(TEXTURE,at+ivec2(2,1),end))-mean;
		float s=10.14185/max(.00001,dot(abs(core)+abs(sides)+abs(rows),vec4(1.)));
		float variance=s*s;
		vec2 dir=vec2((k-f)+(g-j),(k-f)-(g-j));
		dir*=inversesqrt(dot(dir,dir)+.0000307574);
		vec2 sum=contribution(t-vec2(0.,-1.),rows.x,dir,variance);
		sum+=contribution(t-vec2(1.,-1.),rows.y,dir,variance);
		sum+=contribution(t-vec2(0.,2.),rows.z,dir,variance);
		sum+=contribution(t-vec2(1.,2.),rows.w,dir,variance);
		sum+=contribution(t-vec2(-1.,0.),sides.x,dir,variance);
		sum+=contribution(t-vec2(2.,0.),sides.y,dir,variance);
		sum+=contribution(t-vec2(-1.,1.),sides.z,dir,variance);
		sum+=contribution(t-vec2(2.,1.),sides.w,dir,variance);
		sum+=contribution(t,core.x,dir,variance);
		sum+=contribution(t-vec2(1.,0.),core.y,dir,variance);
		sum+=contribution(t-vec2(0.,1.),core.z,dir,variance);
		sum+=contribution(t-vec2(1.),core.w,dir,variance);
		float lo=min(min(f,g),min(j,k)),hi=max(max(f,g),max(j,k));
		float detail=abs(sum.x)>.00001?sum.y/sum.x:0.;
		float y=clamp(mean+sharpness*detail,lo,hi);
		source=clamp(source+clamp(y-source.g,-23./255.,23./255.),0.,1.);
	}
	COLOR=vec4(source,1.);
}
