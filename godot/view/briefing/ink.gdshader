shader_type canvas_item;
render_mode unshaded;
#include "res://view/volume/pixel.gdshaderinc"

// One texel per fragment. Keep the indents and edge ink, skip the field glow.
void fragment(){
	vec2 cell=floor(UV/TEXTURE_PIXEL_SIZE);
	vec2 p=(cell+.5)*TEXTURE_PIXEL_SIZE;
	vec3 c=textureLod(TEXTURE,p,0.).rgb;
	float l=tone(c);
	float side=tone(textureLod(TEXTURE,p-vec2(TEXTURE_PIXEL_SIZE.x,0.),0.).rgb);
	float up=tone(textureLod(TEXTURE,p-vec2(0.,TEXTURE_PIXEL_SIZE.y),0.).rgb);
	c*=1.-.21*step(.18,max(side,up)-l);
	COLOR=vec4(stepped_paint(c,31.,.36+checker(cell)*.28),1.);
}
