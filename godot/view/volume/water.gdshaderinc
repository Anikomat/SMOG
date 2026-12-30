// The reflected camera sees the same visible models from below the river.
// No screen copy, so a low bridge can show both the deck and its underside.
uniform sampler2D reflection_map : filter_linear, repeat_disable;
uniform bool reflecting=false;

vec3 water_light(vec3 base,vec2 plane,float height_px,float depth,float zoom_level,float storm){
	vec2 wind=normalize(vec2(1.,.24)+breeze*.045);
	vec2 flow=vec2(dot(plane,wind),dot(plane,vec2(-wind.y,wind.x)));
	float t=seconds*(.55+.033*length(breeze));
	vec3 a=textureLod(sky_noise,flow*vec2(.0048,.026)-t*vec2(.011,.032),0.).rgb;
	vec3 b=textureLod(sky_noise,plane*vec2(.016,.071)+t*vec2(.027,-.052),0.).rgb;
	vec3 e=textureLod(sky_noise,plane*vec2(.038,.23)-t*vec2(.072,.104),0.).rgb;
	vec2 slope=(a.gb-.5)*.86+(b.gr-.5)*.41+(e.gr-.5)*.16;
	float swell=sin(flow.y*2.73+2.3*a.r+flow.x*.31-t*2.67);
	slope.y+=swell*.105;
	vec2 distort=vec2(.56,1.)*slope*(.52+.48*storm)*zoom_level;
	vec2 field_size=vec2(textureSize(decals,0));
	vec2 uv=((plane+vec2(0.,height_px*2.))*zoom_level+stamp_view.xy+distort)/field_size;
	uv.y=1.-uv.y;
	vec2 blur=vec2(.046,.098)*zoom_level/field_size;
	vec4 mirror=textureLod(reflection_map,uv,0.)*.54+
		(textureLod(reflection_map,uv-blur,0.)+textureLod(reflection_map,uv+blur,0.))*.23;
	vec2 border=min(uv,1.-uv)*field_size;
	float visible=smoothstep(0.,6.,min(border.x,border.y));
	float shore=smoothstep(.0,1.35,depth);
	float slope_y=clamp(.50+slope.y*.48,.13,.88);
	float fresnel=.10+.88*pow(1.-slope_y,4.);
	vec3 horizon=mix(vec3(.46,.716,.868),vec3(1.,.51,.24),sun.w);
	horizon=mix(vec3(.075,.147,.245),horizon,sun.z);
	float sky_lobe=textureLod(sky_noise,plane*.0019+cloud_offset*.001,0.).r;
	horizon*=mix(.68,1.12,sky_lobe)*(1.-storm*.32);
	vec3 water=mix(base,horizon,fresnel*(.34+.66*shore));
	// Transparent viewport RGB is premultiplied at the silhouette.
	vec3 reflected=mirror.rgb*vec3(.76,.91,.96)+base*mirror.a*.12;
	float weight=visible*(.59+.39*fresnel)*(.67+.33*shore);
	water=water*(1.-weight*mirror.a)+reflected*weight;
	// Broken highlights move with the simulated wind and freeze on pause.
	float crest=slope.y-.22*abs(slope.x+sun.x*.39)+e.b*.18;
	float flash=smoothstep(.35,.59,crest)*(.28+.72*smoothstep(.36,.68,b.b));
	vec3 light=mix(vec3(.82,.94,1.),vec3(1.,.72,.34),sun.w);
	water+=light*flash*(.13+sun.z*.8)*(1.-storm*.82)*(1.-mirror.a*.8);
	return mix(base,water,smoothstep(1.25,3.9,zoom_level));
}
