shader_type canvas_item;
render_mode unshaded;
#include "res://view/volume/pixel.gdshaderinc"

// Resolve in source texels before reconstruction. The two grids are always
// integer-aligned to the same world origin. Only their coverage varies.
uniform bool fine=true;
uniform vec4 pixel_profile=vec4(0.,0.,0.,1.);
uniform vec2 phase;
uniform vec4 day_sun;

// Bright pass in scene colour only. The tactical overlays are drawn later.
vec3 glow_sample(sampler2D source,vec2 uv,float threshold){
	vec3 light=textureLod(source,uv,0.).rgb;
	float energy=mix(tone(light),max(light.r,max(light.g,light.b)),.48);
	return light*smoothstep(threshold,threshold+.28,energy);
}

void fragment(){
	vec2 px=TEXTURE_PIXEL_SIZE;
	vec2 cell=floor(UV/px);
	vec2 at=(cell+.5)*px;
	vec3 center=textureLod(TEXTURE,at,0.).rgb;
	float detail=pixel_profile.z;
	float overview=pixel_profile.y;
	float grid=pixel_profile.x;
	vec2 pair=floor((cell-phase)*.5);
	vec2 mid=(pair*2.+phase+1.)*px;
	vec3 block=textureLod(TEXTURE,mid,0.).rgb;
	// Compute the contour, the highlight and the dither on the same grid.
	// Recover a little native contrast only on very thin, high contrast cuts.
	float thin=smoothstep(.07,.28,abs(tone(center)-tone(block)));
	vec3 c=mix(center,block,grid*(1.-.28*thin));
	float l=tone(mix(center,block,grid));
	at=mix(at,mid,grid);
	vec2 step_uv=px*(1.+grid);
	float ink=0.;
	float bevel=0.;
	float spread=0.;
	float relief=0.;
	if(fine){
		float right=tone(textureLod(TEXTURE,at+vec2(step_uv.x,0.),0.).rgb);
		float down=tone(textureLod(TEXTURE,at+vec2(0.,step_uv.y),0.).rgb);
		float left=tone(textureLod(TEXTURE,at-vec2(step_uv.x,0.),0.).rgb);
		float up=tone(textureLod(TEXTURE,at-vec2(0.,step_uv.y),0.).rgb);
		float bright=max(max(right,left),max(up,down));
		float dark=min(min(right,left),min(up,down));
		spread=max(bright,l)-min(dark,l);
		// Bounded local contrast, so frost, muzzle flashes and black ink
		// retain their colours without ringing around high-contrast cuts.
		float edge=smoothstep(.045,.24,spread);
		relief=clamp(l-.25*(right+left+up+down),-.064,.064);
		relief*=mix(.30,.74,detail)*(1.-.54*edge);
		ink=smoothstep(.112,.37,bright-l)*(.72+overview*.21);
		bevel=smoothstep(.15,.43,l-max(up,left));
	}
	c+=relief;
	c=mix(c,c*vec3(.43,.51,.59),ink);
	c+=vec3(.049,.047,.038)*bevel;
	if(fine){
		c=(c-.30)*(1.047+.048*overview)+.30;
		if(overview<.99){
			vec2 ray=vec2(1.,0.);
			mat2 turn=mat2(vec2(-.73737,.67549),vec2(-.67549,-.73737));
			float cutoff=mix(.43,.64,day_sun.z);
			vec3 glow=vec3(0.);
			for(int i=0;i<18;i++){
				float r=float(i)/17.;
				vec2 dv=ray*px*(1.5+14.*r*r)*pixel_profile.w;
				glow+=glow_sample(TEXTURE,at+dv,cutoff)*(1.-.52*r);
				ray=turn*ray;
			}
			c+=glow*(1.-overview)*(.031-.011*day_sun.z)*(1.-clamp(c,0.,1.));
		}
	}
	float pattern=mix(checker(cell-phase),checker(pair),grid);
	float threshold=.5+(pattern-.5)*mix(.10,.25,detail);
	COLOR=vec4(stepped_paint(c,mix(26.,38.,detail),threshold),1.);
}
