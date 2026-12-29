shader_type spatial;
render_mode cull_disabled,ambient_light_disabled,specular_disabled,fog_disabled;
#include "res://view/weather.gdshaderinc"
#include "res://view/volume/pixel.gdshaderinc"
#include "res://view/volume/pose.gdshaderinc"
void fragment(){
	// Build the face normal at raster time. Even neighbouring materials keep
	// a crisp crease, independent of the original model's polygon winding.
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(n,VIEW)<0.)n=-n;
	NORMAL=n;
	vec3 up=normalize((INV_VIEW_MATRIX*vec4(n,0.)).xyz);
	vec3 c=COLOR.rgb;
	float salt=marks.x;
	vec2 flat_xy=world.xz*.70710678;
	vec2 projected=vec2(flat_xy.x-flat_xy.y,(flat_xy.x+flat_xy.y)*.5-world.y*.8660254);
	vec2 stamp_at=projected*stamp_view.z+stamp_view.xy;
	// Model-space pigment travels with a turning turret or swaying tree.
	float density=scenery?33.:5.;
	float far_view=pixel_profile.y;
	float close_view=pixel_profile.z;
	// Filter sub-pixel noise in material space before it can shimmer.
	float coverage=1.-smoothstep(.58,1.85,length(fwidth(local))*density);
	vec2 grain=floor((local.xz+local.y*vec2(.36,.93))*density);
	float brush=fract(dot(fract(grain*vec2(.1031,.11369)+.017),vec2(45.32,28.17)));
	brush=mix(.5,brush,.15+.85*coverage);
	float mask=0.;
	if(scenery){
		// Stable grain follows the painted surface and never the screen.
		c*=.927+.131*salt;
		if(kind==32.){
			// Cluster highlights and shadow pockets on the same leaf grid.
			// Small breaks in the outer tier also affect the real shadow map.
			vec3 voxel=floor(local*vec3(39.,62.,39.)+salt*283.);
			vec3 group_id=floor(voxel/3.);
			vec2 tiles=voxel.xy+voxel.z*vec2(13.,7.);
			vec2 patch_id=group_id.xy+group_id.z*vec2(17.,5.);
			vec3 clump=textureLod(sky_noise,(patch_id*7.+.5)/172.,0.).rgb;
			float leaf=fract(dot(fract(tiles*vec2(.1031,.0973)+.013),vec2(41.38,23.73)));
			float cluster=clump.r*.51+clump.g*.49;
			float level=floor(clamp(cluster+.43*(leaf-.5)*coverage,0.,1.)*4.+.5)*.25;
			level=mix(.48,level,.44+.56*coverage);
			float layer=clamp(local.y*.84+up.y*.18,0.,1.);
			if(fine&&leaf<.16*smoothstep(3.5,7.5,zoom)&&cluster<.45)discard;
			c*=.40+level*.79+layer*.31;
			c+=vec3(.14,.115,.028)*step(.74,level)*layer;
			c-=vec3(.032,.027,.008)*step(level,.26);
			mask=.56+.34*up.y+level*.28;
		}else if(kind==34.){
			vec2 st=vec2(local.x*26.,local.z*22.);
			float seam=step(.875,fract(st.x+.5*floor(st.y)))+step(.84,fract(st.y));
			c*=1.035+brush*.11-.115*seam*coverage;
			mask=up.y;
		}else if(kind==35.){
			float row=floor(local.y*33.);
			float joint=fract((local.x+local.z)*13.+row*.5);
			c*=.885+.15*brush+.07*step(.075,joint);
		}else if(kind==36.){
			c=mix(c,c*vec3(1.22,1.54,1.57)+.065,step(.36,local.y));
			if(c.r>c.b)c+=vec3(.53,.31,.05)*(1.-sun.z);
		}else if(kind==37.) c*=.95+brush*.118;
		else c*=.95+brush*.102;
		if(marks.z==2. && local.y>=.059 && local.y<=.072 && up.y>.7){
			vec2 print_at=vec2(stamp_at.x,(stamp_at.y+world.y*.8660254*stamp_view.z)*stamp_view.w);
			vec4 wear=texture(decals,print_at/vec2(1260.,900.));
			c=mix(c,wear.rgb,wear.a);
		}
		float pack=max(surface_state.y,.68*surface_state.w);
		if(pack>.02){
			float white=smoothstep(.6,1.06,pack*.49+max(mask,up.y*.9)*.54+brush*.37);
			c=mix(c,vec3(.78,.85,.89),white*.94);
		}
		c*=1.-clamp((.115-local.y)*1.42,0.,.22);
	}else{
		float gen=mod(floor(marks.x*.5),4.);
		bool enemy=mod(marks.x,2.)>.5;
		bool wreck=marks.x>=8.;
		if(kind==2.){
			c=enemy?vec3(1.,.24,.12):vec3(.075,.799,.987);
		}else{
			if(kind==1.||kind==5.){
				float fleck=sin(local.x*2.4+local.z*.7+2.)+.7*sin(local.z*4.3+local.y*5.5+sin(local.x*5.))+sin(local.y*2.3-local.x*.6);
				c*=fleck>1.18?.81:(fleck<-.85?1.136:1.);
				c*=.956+.085*brush;
				if(gen==1.)c*=vec3(1.12,1.017,.86);
				if(gen==2.)c*=vec3(.88,.96,1.08);
			}
			if(enemy)c*=vec3(1.1,.96,.86);
			if(kind==4.)c+=vec3(.055,.107,.13);
			if(kind==0.&&local.y<.68)c*=.87+.23*step(.37,fract(local.x*3.4-marks.z*2.));
		}
		if(wreck){
			float variant=floor(marks.x*.125)-1.;
			float scorch=sin(local.x*1.74+variant+local.y*2.)*.22+brush*.62;
			vec3 steel=vec3(.099,.108,.12);
			vec3 rust=vec3(.247,.144,.087);
			vec3 patina=mix(steel,rust,step(.45,scorch));
			if(variant==1.)patina*=.52;
			if(variant==2.)patina=mix(steel*.61,rust,step(.33,scorch));
			if(variant==3.)patina=mix(steel,c*.64,.52);
			if(kind==2.) c=steel; // the recognition paint has burnt away
			c=mix(patina,c*.47,variant==0.?.42:.17);
			c+=vec3(.176,.145,.112)*step(.913,brush)*(.55+.42*abs(up.y));
			c=mix(c,vec3(.57,.636,.68),step(.74,brush)*max(.0,up.y)*surface_state.y*.39);
		}
	}
	float strength=scenery?.051:.094;
	c+=strength*step(.914,up.y)*vec3(.98,.95,.8);
	c*=1.-surface_state.x*.093;
	c=clamp(c,vec3(.025),vec3(1.));
	c=stepped_paint(c,mix(16.,25.,close_view),.5+(checker(grain)-.5)*.42*coverage);
	c=local_light(daylight(c,cloud(projected)),stamp_at);
	if(scenery||marks.x>=8.) c=chart_fog(c,visibility_at(fog,base,period),far_view);
	else{
		bool foe=mod(marks.x,2.)>.5;
		if(kind==2.) c=max(c,foe?vec3(.94,.23,.092):vec3(.052,.71,.94));
		float lightness=tone(c);
		// In low light keep just the lit facets of the vehicle readable.
		float twilight=(1.-sun.z)*(1.-.58*far_view);
		float support=max(.0,.32-lightness)*(.29+.46*far_view+.23*twilight);
		c+=support*vec3(.89,.97,1.);
		c+=far_view*(foe?vec3(.086,.021,.008):vec3(.007,.056,.087));
		c+=max(0.,up.y)*(.026+.073*far_view+.038*twilight);
	}
	ALBEDO=OUTPUT_IS_SRGB?c:pow(max(c,vec3(0.)),vec3(2.2));
	float ambient=.42+.18*weather.x+.16*(1.-sun.z);
	EMISSION=ALBEDO*ambient;
}
void light(){
	float diffuse=floor(clamp(dot(NORMAL,LIGHT),0.,1.)*4.+.5)*.25;
	float ambient=.42+.18*weather.x+.16*(1.-sun.z);
	float lighting=(.32+diffuse*.93)*mix(.18,1.,ATTENUATION);
	DIFFUSE_LIGHT+=vec3(max(.015,lighting*(1.4-ambient)));
}
