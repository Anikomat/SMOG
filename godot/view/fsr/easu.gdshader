shader_type canvas_item;
render_mode unshaded,blend_disabled;
// AMD FidelityFX FSR1 (20210629), FP32 EASU port for Godot 4.x.
// Copyright (c) 2021 Advanced Micro Devices, Inc. See LICENSE.txt.
// Twelve clamped texel reads replace the four-channel gather instructions.
// Exact divisions replace reciprocal estimates. Input is display-referred RGB.
float luma(vec3 c){return dot(c,vec3(.5,1.,.5));}

void edge(inout vec2 axis,inout float coherence,float weight,float up,float left,float middle,float right,float down){
	vec2 grad=vec2(right-left,down-up);
	vec2 limits=max(abs(vec2(left,up)-middle),abs(vec2(right,down)-middle));
	vec2 slope=min(abs(grad)/max(limits,vec2(.000001)),vec2(1.));
	coherence+=dot(slope,slope)*weight;
	axis+=weight*grad;
}

void tap(inout vec4 sum,vec2 delta,vec3 c,vec2 axis,vec2 stretch,float lobe){
	vec2 d=vec2(dot(delta,axis),dot(delta,vec2(-axis.y,axis.x)))*stretch;
	float r2=min(dot(d,d),1./lobe);
	float a=lobe*r2-1., b=.4*r2-1.;
	float w=(1.5625*b*b-.5625)*a*a;
	sum+=vec4(c,1.)*w;
}

vec3 read_rgb(sampler2D tex,ivec2 p,ivec2 bound){
	return texelFetch(tex,clamp(p,ivec2(0),bound),0).rgb;
}

void fragment(){
	ivec2 extent=textureSize(TEXTURE,0);
	vec2 pos=UV*vec2(extent)-.5;
	ivec2 o=ivec2(floor(pos));
	vec2 w=fract(pos);
	ivec2 hi=extent-ivec2(1);
	vec3 b=read_rgb(TEXTURE,o+ivec2(0,-1),hi);
	vec3 c=read_rgb(TEXTURE,o+ivec2(1,-1),hi);
	vec3 e=read_rgb(TEXTURE,o+ivec2(-1,0),hi);
	vec3 f=read_rgb(TEXTURE,o,hi);
	vec3 g=read_rgb(TEXTURE,o+ivec2(1,0),hi);
	vec3 h=read_rgb(TEXTURE,o+ivec2(2,0),hi);
	vec3 i=read_rgb(TEXTURE,o+ivec2(-1,1),hi);
	vec3 j=read_rgb(TEXTURE,o+ivec2(0,1),hi);
	vec3 k=read_rgb(TEXTURE,o+ivec2(1,1),hi);
	vec3 l=read_rgb(TEXTURE,o+ivec2(2,1),hi);
	vec3 n=read_rgb(TEXTURE,o+ivec2(0,2),hi);
	vec3 r=read_rgb(TEXTURE,o+ivec2(1,2),hi);
	vec2 direction=vec2(.0);
	float coherence=.0;
	edge(direction,coherence,(1.-w.x)*(1.-w.y),luma(b),luma(e),luma(f),luma(g),luma(j));
	edge(direction,coherence,w.x*(1.-w.y),luma(c),luma(f),luma(g),luma(h),luma(k));
	edge(direction,coherence,(1.-w.x)*w.y,luma(f),luma(i),luma(j),luma(k),luma(n));
	edge(direction,coherence,w.x*w.y,luma(g),luma(j),luma(k),luma(l),luma(r));
	float magnitude=dot(direction,direction);
	direction=(magnitude<1./32768.)?vec2(1.,0.):direction*inversesqrt(magnitude);
	coherence*=coherence*.25;
	float width=1./max(abs(direction.x),abs(direction.y));
	vec2 stretch=mix(vec2(1.),vec2(width,.5),coherence);
	float lobe=.5-.29*coherence;
	vec4 sum=vec4(0.);
	tap(sum,vec2(0.,-1.)-w,b,direction,stretch,lobe);
	tap(sum,vec2(1.,-1.)-w,c,direction,stretch,lobe);
	tap(sum,vec2(-1.,0.)-w,e,direction,stretch,lobe);
	tap(sum,-w,f,direction,stretch,lobe);
	tap(sum,vec2(1.,0.)-w,g,direction,stretch,lobe);
	tap(sum,vec2(2.,0.)-w,h,direction,stretch,lobe);
	tap(sum,vec2(-1.,1.)-w,i,direction,stretch,lobe);
	tap(sum,vec2(0.,1.)-w,j,direction,stretch,lobe);
	tap(sum,vec2(1.,1.)-w,k,direction,stretch,lobe);
	tap(sum,vec2(2.,1.)-w,l,direction,stretch,lobe);
	tap(sum,vec2(0.,2.)-w,n,direction,stretch,lobe);
	tap(sum,vec2(1.,2.)-w,r,direction,stretch,lobe);
	vec3 lo4=min(min(f,g),min(j,k));
	vec3 hi4=max(max(f,g),max(j,k));
	COLOR=vec4(clamp(sum.rgb/max(.000001,sum.a),lo4,hi4),1.);
}