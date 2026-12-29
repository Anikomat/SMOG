shader_type canvas_item;
render_mode unshaded;
#include "res://view/volume/pixel.gdshaderinc"

// Resolve in source texels before reconstruction. The two grids are always
// integer-aligned to the same world origin. Only their coverage varies.
uniform bool fine=true;
uniform vec4 pixel_profile=vec4(0.,0.,0.,1.);
uniform vec2 phase;

void fragment(){
	vec2 px=TEXTURE_PIXEL_SIZE;
	vec2 cell=floor(UV/px);
	vec2 at=(cell+.5)*px;
	vec3 center=textureLod(TEXTURE,at,0.).rgb;
	float l=tone(center);
	float detail=pixel_profile.z;
	float overview=pixel_profile.y;
	float ink=0.;
	float bevel=0.;
	float spread=0.;
	float relief=0.;
	if(fine){
		float right=tone(textureLod(TEXTURE,at+vec2(px.x,0.),0.).rgb);
		float down=tone(textureLod(TEXTURE,at+vec2(0.,px.y),0.).rgb);
		float left=tone(textureLod(TEXTURE,at-vec2(px.x,0.),0.).rgb);
		float up=tone(textureLod(TEXTURE,at-vec2(0.,px.y),0.).rgb);
		float bright=max(max(right,left),max(up,down));
		float dark=min(min(right,left),min(up,down));
		spread=max(bright,l)-min(dark,l);
		// Bounded local contrast, so frost, muzzle flashes and black ink
		// retain their colours without ringing around high-contrast cuts.
		float edge=smoothstep(.045,.24,spread);
		relief=clamp(l-.25*(right+left+up+down),-.064,.064);
		relief*=mix(.30,.55,detail)*(1.-.68*edge);
		ink=smoothstep(.112,.37,bright-l)*(.72+overview*.21);
		bevel=smoothstep(.15,.43,l-max(up,left));
	}
	vec3 c=center;
	// A 2x2 box is one linear texture read. Thin barrels, window frames
	// and the gaps between legs retain native samples on both sides.
	if(pixel_profile.x>.001){
		vec2 pair=floor((cell-phase)*.5);
		vec2 mid=(pair*2.+phase+1.)*px;
		vec3 block=textureLod(TEXTURE,mid,0.).rgb;
		float contrast=max(spread,abs(l-tone(block))*1.8);
		float keep=smoothstep(.042,.20,contrast);
		float weight=pixel_profile.x*(1.-keep*(.74+.2*detail));
		c=mix(center,block,weight);
	}
	c+=relief;
	c=mix(c,c*vec3(.43,.51,.59),ink);
	c+=vec3(.049,.047,.038)*bevel;
	if(fine) c=(c-.30)*(1.047+.048*overview)+.30;
	float threshold=.5+(checker(cell-phase)-.5)*mix(.10,.24,detail);
	COLOR=vec4(stepped_paint(c,mix(26.,41.,detail),threshold),1.);
}
