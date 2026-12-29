shader_type canvas_item;
render_mode unshaded,blend_disabled;
// NVIDIA Image Scaling 1.0.3, NVScaler, SDR. Copyright (c) 2022 NVIDIA
// CORPORATION & AFFILIATES. MIT, see LICENSE.txt. This CanvasItem port
// uses a flat 6x6 neighbourhood instead of a compute workgroup tile.
uniform sampler2D coefficients : filter_nearest,repeat_disable;
const vec3 LUMA=vec3(.2126,.7152,.0722);

vec4 direction(float p[36],int at){
	float nw=p[at-7],n=p[at-6],ne=p[at-5];
	float w=p[at-1],e=p[at+1];
	float sw=p[at+5],s=p[at+6],se=p[at+7];
	vec4 g=abs(vec4(nw+n+ne-sw-s-se,nw+w+sw-ne-e-se,
		w+nw+n-s-se-e,w+sw+s-n-ne-e));
	vec2 high=max(g.xz,g.yw),low=min(g.xz,g.yw);
	vec2 threshold=max(max(low*(2254./1024.),vec2(.0625)),low.yx);
	float axis=high.x>threshold.x?1.:0.;
	float diag=high.y>threshold.y?1.:0.;
	if(axis*diag>0.){
		axis=high.x/(high.x+high.y);
		diag=1.-axis;
	}
	return vec4(g.x>=g.y?axis:0.,g.x<g.y?axis:0.,g.z>=g.w?diag:0.,g.z<g.w?diag:0.);
}

float span3(float a,float b,float c){
	return max(a,max(b,c))-min(a,min(b,c));
}

float directional_filter(float v[6],int phase){
	vec2 result=vec2(0.);
	for(int i=0;i<6;i++){
		result+=texelFetch(coefficients,ivec2(i,phase),0).rg*v[i];
	}
	// SDR settings from NVScalerUpdateConfig with sharpness = 0.5.
	float y=result.x;
	float slope=1.-clamp((y-.45)/.45,0.,1.);
	float amplitude=mix(.4,1.6,slope);
	float limit=mix(.14,.5,slope)*y;
	float sharpen=min(limit,max(-limit,result.y*amplitude));
	float a=span3(v[1],v[2],phase<=32?v[0]:v[3]);
	float b=span3(v[3],v[4],phase<=32?v[2]:v[5]);
	float ratio=max(a,b)/(min(a,b)+1./255.);
	return y+sharpen*(1.-clamp((ratio-2.)*.125,0.,1.));
}

// Mirroring the rows shares one diagonal stencil between +45 and -45.
float diagonal(float p[36],vec2 t,bool flip){
	int origin=flip?30:0;
	int stride=flip?-6:6;
	float fy=flip?1.-t.y:t.y;
	float bias=(t.x-fy)*.5;
	int side=bias>=0.?1-stride:stride-1;
	float line[7];
	for(int j=0;j<4;j++){
		int m=origin+(j+1)*(stride+1);
		line[j*2]=mix(p[m],p[m+side],abs(bias));
		if(j<3) line[2*j+1]=mix(p[m+stride],p[m+1],bias+.5);
	}
	float phase=t.x+fy;
	int start=phase>=1.?1:0;
	float v[6];
	for(int j=0;j<6;j++) v[j]=line[start+j];
	return directional_filter(v,clamp(int((phase-float(start))*64.),0,63));
}

void fragment(){
	ivec2 dimensions=textureSize(TEXTURE,0);
	vec2 q=UV*vec2(dimensions)-.5;
	ivec2 origin=ivec2(floor(q))-ivec2(2);
	vec2 t=fract(q);
	ivec2 phase=clamp(ivec2(t*64.),ivec2(0),ivec2(63));
	float p[36];
	float base=0.;
	for(int x=0;x<6;x++){
		float vertical=0.;
		for(int y=0;y<6;y++){
			ivec2 xy=clamp(origin+ivec2(x,y),ivec2(0),dimensions-ivec2(1));
			float v=dot(texelFetch(TEXTURE,xy,0).rgb,LUMA);
			p[y*6+x]=v;
			vertical+=v*texelFetch(coefficients,ivec2(y,phase.y),0).r;
		}
		base+=vertical*texelFetch(coefficients,ivec2(x,phase.x),0).r;
	}
	vec4 w=mix(mix(direction(p,14),direction(p,15),t.x),mix(direction(p,20),direction(p,21),t.x),t.y);
	float filtered=base*(1.-dot(w,vec4(1.)));
	float axis[6];
	if(w.x>0.){
		for(int i=0;i<6;i++) axis[i]=mix(p[6*i+2],p[6*i+3],t.x);
		filtered+=directional_filter(axis,phase.y)*w.x;
	}
	if(w.y>0.){
		for(int j=0;j<6;j++) axis[j]=mix(p[12+j],p[18+j],t.y);
		filtered+=directional_filter(axis,phase.x)*w.y;
	}
	if(w.z>0.) filtered+=diagonal(p,t,false)*w.z;
	if(w.w>0.) filtered+=diagonal(p,t,true)*w.w;
	vec3 raw=textureLod(TEXTURE,UV,0.).rgb;
	COLOR=vec4(clamp(raw+(filtered-dot(raw,LUMA)),0.,1.),1.);
}
