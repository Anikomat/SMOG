shader_type canvas_item;
render_mode unshaded,blend_disabled;
// AMD FidelityFX FSR1 (20210629), FP32 RCAS, with noise attenuation.
// Copyright (c) 2021 Advanced Micro Devices, Inc. See LICENSE.txt.
uniform float sharpness_stops:hint_range(0.,2.)=.57;

float lightness(vec3 c){return dot(c,vec3(.5,1.,.5));}
vec3 rgb(sampler2D im,ivec2 p,ivec2 max_xy){
	return texelFetch(im,clamp(p,ivec2(0),max_xy),0).rgb;
}
void fragment(){
	ivec2 extent=textureSize(TEXTURE,0);
	ivec2 o=ivec2(UV*vec2(extent));
	ivec2 hi=extent-ivec2(1);
	vec3 n=rgb(TEXTURE,o+ivec2(0,-1),hi);
	vec3 s=rgb(TEXTURE,o+ivec2(0,1),hi);
	vec3 w=rgb(TEXTURE,o+ivec2(-1,0),hi);
	vec3 e=rgb(TEXTURE,o+ivec2(1,0),hi);
	vec3 c=rgb(TEXTURE,o,hi);
	vec3 low=min(min(n,s),min(w,e));
	vec3 high=max(max(n,s),max(w,e));
	vec3 a=-min(low,c)/max(vec3(.000001),high*4.);
	vec3 b=(max(c,high)-1.)/max(vec3(.000001),4.-low*4.);
	vec3 limit=max(a,b);
	float lobe=clamp(max(limit.r,max(limit.g,limit.b)),-.1875,0.)*exp2(-sharpness_stops);
	vec3 cross_sum=n+s+w+e;
	float top=max(max(lightness(n),lightness(s)),max(lightness(w),lightness(e)));
	float bot=min(min(lightness(n),lightness(s)),min(lightness(w),lightness(e)));
	float l=lightness(c);
	float range_luma=max(top,l)-min(l,bot);
	lobe*=1.-.5*min(1.,abs(lightness(cross_sum)*.25-l)/max(range_luma,.000001));
	COLOR=vec4((c+lobe*cross_sum)/(1.+4.*lobe),1.);
}