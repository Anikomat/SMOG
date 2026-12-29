shader_type spatial;
render_mode cull_disabled,unshaded,fog_disabled,shadows_disabled;
#include "res://view/weather.gdshaderinc"
#define UNIT_EDGE
#include "res://view/volume/pose.gdshaderinc"

void fragment(){
	// Low-saturation ink at the outline only. Never mark a wreck.
	bool hostile=mod(marks.x,2.)>.5;
	vec3 ink=hostile?vec3(.175,.073,.055):vec3(.034,.085,.106);
	vec3 glint=hostile?vec3(.94,.43,.23):vec3(.33,.78,.85);
	// Small crests catch light on the upper edge, a dark keyline remains
	// along the underside whether the ground is snow or a shadowed street.
	float crest=mix(.12+.21*(1.-sun.z),.61,pixel_profile.y);
	ink=mix(ink,glint,rim*crest*(1.-.46*sun.z));
	ink*=.83+.17*sun.z;
	ALBEDO=OUTPUT_IS_SRGB?ink:pow(ink,vec3(2.2));
}
