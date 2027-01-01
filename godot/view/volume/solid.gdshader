shader_type spatial;
render_mode cull_disabled,ambient_light_disabled,specular_disabled,fog_disabled;
#include "res://view/weather.gdshaderinc"
#include "res://view/volume/pixel.gdshaderinc"
#include "res://view/volume/pose.gdshaderinc"
#include "res://view/ground_brush.gdshaderinc"
// Independent variation on the three axes avoids repeating diagonals on
// flat roof spans. The cells are attached to the building, not the camera.
float masonry_noise(vec3 cell){
	vec3 p=fract(cell*vec3(.1137,.0937,.1289));
	p+=dot(p,p.yzx+19.17);
	return fract((p.x+p.z)*p.y);
}
float street_window(float at,float footprint){
	float ratio=paint_band(cycle(at-.5,1.),.32,min(.45,footprint*.5));
	return mix(ratio,.64,smoothstep(.4,.96,footprint));
}
uniform float view_sign=1.;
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
	vec2 projected=view_sign*vec2(flat_xy.x-flat_xy.y,(flat_xy.x+flat_xy.y)*.5)-vec2(0.,world.y*.8660254);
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
		}else if(kind==152.){
			c*=.63+.56*local.y;
			mask=.65;
		}else if(kind==151. && marks.z==1.){
			float dx=max(fwidth(UV.x),.001);
			float window=street_window(UV.x,dx);
			float pane=fract(floor(UV.x)*.618+salt*33.+floor(local.y*19.)*.27);
			vec3 glass=mix(vec3(.168,.221,.267),vec3(.274,.364,.429),pane);
			float glow=marks.w*(1.-sun.z)*smoothstep(1.6,3.8,zoom)*step(.878,pane);
			c=mix(c,mix(glass,vec3(.95,.69,.36),glow),window);
		}else if(kind>=129. && kind<=150. && marks.z==1.){
			float row=local.y*(kind-128.)/(marks.y>1.5?.60:.92);
			float col=(local.x+local.z)*10.;
			float dy=max(fwidth(row),.0001);
			float dx=max(fwidth(col),.0001);
			float pane=paint_band(cycle(row-.53,1.),.239,min(.46,.50*dy));
			float bay=paint_band(cycle(col,1.),.32,min(.46,.50*dx));
			bay=mix(bay,.64,smoothstep(.38,.88,dx));
			pane=mix(pane,.48,smoothstep(.45,1.,dy));
			c=mix(c,vec3(.195,.26,.31),pane*bay*.86);
		}else if(kind==34.){
			vec2 st=vec2(local.x*26.,local.z*22.);
			float seam=step(.875,fract(st.x+.5*floor(st.y)))+step(.84,fract(st.y));
			c*=1.035+brush*.11-.115*seam*coverage;
			mask=up.y;
		}else if(kind==35.){
			float tint=marks.z==1.?mix(.5,masonry_noise(floor(world*2.37)),coverage):brush;
			c*=.927+.147*tint;
		}else if(kind==36.){
			c=mix(c,c*vec3(1.22,1.54,1.57)+.065,step(.36,local.y));
		}else if(kind==37.) c*=.95+brush*.118;
		else if(kind==38.){
			float rib=fract(local.x*23.);
			c*=.97+.063*brush+coverage*(.134*step(.86,rib)-.156*step(rib,.13));
			mask=up.y;
		}else if(kind==39.){
			float row=local.y*27.;
			float joint=fract((local.x+local.z)*11.+floor(row)*.5);
			c*=.945+.128*brush;
			c+=vec3(.103,.092,.078)*coverage*max(step(joint,.072),step(fract(row),.129));
		}else if(kind==40.){
			float board=fract(local.y*19.);
			c*=.93+.148*brush+coverage*(.115*step(.87,board)-.18*step(board,.106));
		}else if(kind==41.){
			float seam=step(.91,fract(local.z*9.));
			c*=.91+.168*brush-.115*seam*coverage;
			mask=up.y;
		}else if(kind==42.){
			// Recognition patches stay small and subdued on the ground.
			c=marks.y>.5?vec3(.77,.265,.118):vec3(.14,.535,.65);
		}else if(kind==43.||kind==44.){
			bool pants=kind==44.;
			if(marks.y==1.)c*=vec3(1.12,.874,.761);
			if(marks.y==2.)c*=pants?vec3(.53,.61,.92):vec3(.618,.827,1.49);
			if(marks.y==3.)c*=pants?vec3(.78,.697,.897):vec3(1.319,.647,.615);
			if(marks.y==4.)c*=pants?vec3(.492,.581,.81):vec3(1.29,1.127,1.146);
			c*=.928+brush*.122;
		}else c*=.95+brush*.102;
		if(marks.z==2. && local.y>=.059 && local.y<=.078 && up.y>.7){
			float pixels=zoom*pixel_profile.w*world_scale;
			float amount=ground_fade(pixels);
			if(amount>.001){
				// X-oriented bridge. Measure from the actual instance transform
				// so a long span does not stretch tyre tracks or paint.
				vec2 deck=(flat_xy-base)*2.;
				float half_width=length(MODEL_MATRIX[2].xz)*1.41421356*.39;
				float lanes=clamp(round((half_width-.64)/3.48),1.,8.);
				float lane=max(2.,(half_width-.64)/lanes);
				float d=abs(deck.y);
				float a=1.35/pixels;
				vec2 pos=flat_xy/world_scale;
				vec3 grit=brush_sample(pos,1.,31.,pixels);
				// Solid faces receive an upward tint and skylight after this
				// step. Counter that lift so the approach joins the asphalt.
				vec3 tar=asphalt(pos,vec3(.209,.217,.227),grit,pixels);
				tar-=rolling_wear(cycle(d-lane*.5,lane),lane,a,grit);
				float run=street_band(cycle(deck.x,9.),1.5,a);
				float center=lanes>1.?street_band(d-.139,.057,a):street_band(d,.063,a)*run;
				float sep=street_band(cycle(d,lane),.065,a)*step(.5,d)*step(d,half_width-1.1);
				float edge=street_band(d-half_width+.64,.068,a);
				float wear=clamp(.83+grit.r*1.5,.36,1.);
				tar=mix(tar,vec3(.868,.839,.747),max(edge,sep*run)*wear);
				tar=mix(tar,vec3(.929,.762,.422),center*wear);
				float joint=cycle(deck.x+9.,18.);
				tar-=.165*street_band(joint,.051,a)+.072*street_band(d-half_width+.20,.131,a);
				tar+=.078*street_band(joint-.082,.027,a);
				c=mix(c,tar,amount);
			}
			vec2 print_at=vec2(stamp_at.x,(stamp_at.y+world.y*.8660254*stamp_view.z)*stamp_view.w);
			vec4 wear=texture(decals,print_at/vec2(textureSize(decals,0)));
			c=mix(c,wear.rgb,wear.a);
		}
		float pack=max(surface_state.y,.68*surface_state.w);
		if(pack>.02){
			float white=smoothstep(.6,1.06,pack*.49+max(mask,up.y*.9)*.54+brush*.37);
			c=mix(c,vec3(.78,.85,.89),white*.94);
		}
		if(marks.z==1. && marks.y>.5){
			// Fixed streaks under broken windows, chipped plaster and roof
			// ash. Anchor damage to the mesh so it survives a camera pan.
			vec3 p=world+salt*31.;
			float vein=masonry_noise(floor(p*vec3(.51,.18,.51)));
			float chip=masonry_noise(floor(p*2.56));
			float fleck=masonry_noise(floor(p*5.03));
			float open_shell=step(1.5,marks.y);
			vec2 centre=(fract(vec2(salt*71.13,salt*19.37))-.5)*.63;
			vec2 offset=local.xz-centre;
			float d=min(length(offset),length(local.xz+centre.yx)*1.36+.095);
			float wear=mix(.5,.41*vein+.37*chip+.22*fleck,coverage);
			float radius=.29+.285*open_shell;
			float burn=1.-smoothstep(.015,radius,d+.19*(.5-wear));
			float blister=smoothstep(.41,.78,wear+.083*max(up.y,0.));
			float soot=mix(.034+.154*open_shell,.75,burn)*blister+.57*burn;
			float ash=step(.926,fleck)*coverage*open_shell*(.32+.68*burn);
			c=mix(c,c*vec3(.26,.205,.14),min(1.,soot));
			c+=vec3(.097,.084,.071)*ash;
		}
		if(marks.z==5.){
			// Burn damage, pitting and surviving islands of faded paint.
			float fire=sin(local.x*1.63+salt*9.)*.37+local.z*.08+.49*brush+.127*local.y;
			float flake=step(.81,brush)*coverage;
			vec3 scorched=mix(vec3(.14,.124,.113),vec3(.426,.244,.128),flake);
			c=mix(c,scorched,.774*smoothstep(.465,.772,fire));
		}
		if(marks.z!=6.)c*=1.-clamp((.115-local.y)*1.42,0.,.22);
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
	if(fine){
		// Broad diffuse canopy light, tighter glints on paint, glass and wet tin.
		float leaf=scenery && kind==32.?1.:0.;
		float glass=(scenery && kind==36.)||(!scenery && kind==4.)?1.:0.;
		float metal=scenery?(kind==38.||kind==41.?.63:.09):.52;
		float gloss=mix(max(glass,metal),.92,surface_state.x*.62)*(1.-leaf);
		float grazing=pow(1.-clamp(dot(n,VIEW),0.,1.),3.);
		vec3 reflected=reflect(-VIEW,n);
		float facing=(mat3(INV_VIEW_MATRIX)*reflected).y;
		float sky=smoothstep(-.21,.43,facing);
		c+=vec3(.148,.24,.32)*sky*gloss*(.21+grazing*.99);
		vec3 source=normalize(vec3(-.69-sun.x,max(.32,.39+sun.y*1.22),-.69+sun.x));
		float through=clamp(dot(up,source)*.5+.5,0.,1.);
		c+=vec3(.102,.103,.028)*leaf*through*through*(.5+.5*brush)*sun.z;
		c+=vec3(.12,.138,.16)*grazing*through*(.37+.69*gloss)*sun.z;
		ROUGHNESS=1.-gloss;
	}else ROUGHNESS=1.;
	c*=1.-surface_state.x*.093;
	c=clamp(c,vec3(.025),vec3(1.));
	c=stepped_paint(c,mix(16.,25.,close_view),.5+(checker(grain)-.5)*.42*coverage);
	c=local_light(daylight(c,cloud(projected)),stamp_at);
	if(fine && scenery && marks.z==1. && kind>=64. && kind<128. && marks.w>.5 && sun.z<.999){
		// Only intact, last-observed residences carry power. The room ID
		// selects whole panes, independent of screen coordinates and time.
		float room=fract((kind-64.)*.61803399+salt*11.);
		float light_mask=(1.-sun.z)*smoothstep(2.1,4.7,zoom);
		vec3 warm=mix(vec3(.90,.54,.24),vec3(.98,.81,.52),room*5.);
		c=mix(c,warm,step(room,.155)*light_mask*.87);
	}else if(fine && scenery && kind==36. && marks.w>.5 && sun.z<.999){
		// The authored glass tones distinguish neighbouring panes; the
		// selection remains stable as the camera moves or the wind changes.
		float active_pane=max(step(COLOR.b,COLOR.r),1.-smoothstep(.145,.18,COLOR.r));
		float glow=(1.-sun.z)*(1.-far_view)*active_pane;
		vec3 tungsten=mix(vec3(1.,.59,.22),vec3(1.,.87,.58),fract(salt*23.));
		c=mix(c,tungsten,glow*.98);
	}
	if(scenery && marks.z==7. && kind>=45. && kind<=47.){
		vec3 lens=kind==45.?vec3(1.,.105,.04):(kind==46.?vec3(1.,.66,.07):vec3(.08,1.,.48));
		// Opposing lanes share green. Cross traffic waits through amber
		// and a short all-red interval. Pausing also freezes the signal.
		float phase=mod(seconds+marks.w,54.);
		float active_lens=phase<23.?47.:(phase<26.?46.:45.);
		c=kind==active_lens?lens:c*.31;
	}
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
	EMISSION=ALBEDO*ambient*(fine?vec3(.83,.96,1.14):vec3(1.));
}
void light(){
	if(!LIGHT_IS_DIRECTIONAL){
		DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.16+.84*max(0.,dot(NORMAL,LIGHT)));
	}else{
		float diffuse=floor(clamp(dot(NORMAL,LIGHT),0.,1.)*4.+.5)*.25;
		float ambient=.42+.18*weather.x+.16*(1.-sun.z);
		float lighting=(.32+diffuse*.93)*mix(.18,1.,ATTENUATION);
		vec3 warm=fine?mix(vec3(1.22,1.116,.997),vec3(1.52,1.02,.76),sun.w):vec3(1.);
		DIFFUSE_LIGHT+=warm*max(.015,lighting*(1.4-ambient));
		if(fine){
			float gloss=1.-ROUGHNESS;
			float highlight=pow(max(0.,dot(NORMAL,normalize(LIGHT+VIEW))),mix(14.,70.,gloss));
			SPECULAR_LIGHT+=warm*highlight*gloss*ATTENUATION*sun.z*(1.-.83*weather.x)*.18;
		}
	}
}
