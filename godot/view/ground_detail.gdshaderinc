#include "res://view/ground_brush.gdshaderinc"
// World-space close materials for both orthographic renderers. Distances here
// are in source units, not screen pixels or simulation hexes.
uniform sampler2D chart : filter_nearest,repeat_disable;
uniform int chart_side=0;
uniform sampler2D soil_map : filter_linear,repeat_disable;
uniform bool cover_ready=false;
uniform bool urban=false;
uniform vec2 lot_scale=vec2(3.,2.2);

// Urban lane/kerb geometry is resolvable before individual grains of soil.
// Keep water, snow and non-urban terrain on the original close-detail ramp.
float surface_fade(float pixels){
	if(urban && grain_ready)return smoothstep(.53,1.82,pixels);
	return ground_fade(pixels);
}
// Coverage of a narrow stripe inside the footprint of a screen pixel.
// As a dash shrinks its total energy also shrinks, instead of turning grey.
float street_band(float d,float half_width,float aa){
	float k=paint_band(d,half_width,aa);
	float span=clamp((half_width+aa-abs(d))/(2.*aa),0.,min(1.,half_width/aa));
	return mix(span,k,smoothstep(.42,1.25,half_width/aa));
}
vec2 ground_mask(vec2 uv,float influence){
	if(!cover_ready || influence<.001)return vec2(.5,12.);
	vec2 layer=textureLod(soil_map,uv,0.).rg;
	return vec2(layer.x,(layer.y*255.-128.)/12.);
}
vec4 chart_read(int address){
	return texelFetch(chart,ivec2(address%1024,address/1024),0);
}
vec4 chart_at(vec2 p){
	if(chart_side<1) return vec4(0.);
	ivec2 v=clamp(ivec2(floor(p/8.)),ivec2(0),ivec2(chart_side-1));
	return chart_read(v.x+v.y*chart_side);
}
float road_half(float type){
	return type==3.?1.60:1.85+type*.935;
}
// x = distance, y = length along the line, z = type, w = side.
// Use the nearest paved surface. Round the outside of a turn
// without adding false stretches of road past the endpoints.
vec4 nearest_path(vec2 p,vec4 list,out float apron,out float measured,out float junction,out vec3 stripe){
	stripe=vec3(90.,0.,0.);
	apron=-10.;
	measured=0.;
	junction=-10.;
	vec4 best=vec4(90.,0.,-1.,1.);
	float front=-20.;
	vec2 best_axis=vec2(0.);
	vec2 cross_axis=vec2(0.);
	float best_gap=-10.;
	float cross_gap=-10.;
	for(int i=0;i<min(int(list.y),32);i++){
		int key=int(list.x)+2*i;
		vec4 ends=chart_read(key);
		vec4 flow=chart_read(key+1);
		vec2 axis=(ends.zw-ends.xy)/flow.z;
		if(flow.x==4.){
			// Local +X runs away from the junction and +Y across the street.
			vec2 v=p-(ends.xy+ends.zw)*.5;
			float along=dot(v,vec2(axis.y,-axis.x));
			float across=dot(v,axis);
			if(abs(across)<flow.z*.5+3.9 && abs(along)<abs(stripe.x))
				stripe=vec3(along,across,flow.z*.5);
			continue;
		}
		float station=dot(p-ends.xy,axis);
		float span=clamp(station,0.,flow.z);
		vec2 across=p-ends.xy-axis*span;
		float d=length(across);
		float gap=(flow.w>0.?flow.w:road_half(flow.x))-d;
		if(gap<-(urban && flow.x!=3. && flow.w>0.?4.12:.42))continue;
		if(flow.x!=3.)apron=max(apron,gap);
		float rank=min(gap,1.)+min(0.,gap)*4.+(flow.x==3.?0.:flow.x*1.2+1.);
		rank-=d*.045;
		// Retain the closest transverse carriageway while selecting the road.
		// The chart stores segments without street IDs. Direction and overlap
		// exclude collinear segments, though sharp bends can also match.
		bool street=urban && flow.w>0. && flow.x!=3.;
		if(rank>front){
			if(street){
				if(abs(dot(axis,best_axis))<.55 && measured>0. && best.z!=3.){
					if(abs(dot(axis,cross_axis))>=.55 || best_gap>cross_gap){
						cross_axis=best_axis;
						cross_gap=best_gap;
					}
				}else if(abs(dot(axis,cross_axis))>=.55){
					cross_gap=-10.;
				}
				best_axis=axis;
				best_gap=gap;
			}
			front=rank;
			measured=flow.w;
			float side=sign(dot(across,vec2(-axis.y,axis.x)));
			// End caps may carry asphalt, never lane paint bending around a cul-de-sac.
			if(urban && station!=span)side=0.;
			best=vec4(d,span+flow.y,flow.x,side);
		}else if(street && measured>0. && best.z!=3. && abs(dot(axis,best_axis))<.55 && gap>cross_gap){
			cross_axis=axis;
			cross_gap=gap;
		}
	}
	if(urban && measured>0. && best.z!=3.)junction=cross_gap;
	return best;
}
// z contains the crop number. Offsets match the original planter and
// preserve the direction of neighbouring parcels through camera movement.
vec4 crop_at(vec2 p,vec4 list,out vec2 axis){
	axis=vec2(1.,0.);
	for(int i=0;i<min(int(list.w),32);i++){
		int key=int(list.z)+2*i;
		vec4 base=chart_read(key);
		vec3 size=chart_read(key+1).xyz;
		vec2 d=p-base.xy;
		vec2 field=vec2(dot(d,base.zw),dot(d,vec2(-base.w,base.z)));
		vec2 edge=size.xy-abs(field);
		if(min(edge.x,edge.y)>.0){
			axis=base.zw;
			return vec4(field+size.xy,size.z,min(edge.x,edge.y));
		}
	}
	return vec4(0.,0.,-1.,0.);
}
vec3 railway(vec3 c,vec2 p,vec4 line,float pixels,float aa){
	vec3 gravel=brush_sample(p,2.,27.,pixels);
	vec3 wear=brush_sample(p,1.,17.,pixels);
	float d=line.x;
	float side=line.w;
	float s=line.y;
	float dark=paint_band(d,1.47+gravel.b*.095,aa*1.46);
	vec3 bed=vec3(.27,.246,.218)+pigment(gravel,1.27);
	bed+=vec3(.074,.065,.054)*paint_band(d,1.36,aa*1.8);
	float tie=cycle(s-.17,.84);
	float rib=paint_band(d,1.32+wear.b*.024,aa)*paint_band(tie,.168,aa);
	bed*=1.-.37*paint_band(tie-.035,.218,aa)*paint_band(d,1.38,aa);
	vec3 wood=vec3(.304,.228,.172)+pigment(wear,.83)+wear.b*.063;
	wood+=.073*paint_band(tie-.132,.025,aa)+.051*paint_band(d-1.248,.04,aa);
	bed=mix(bed,wood,rib);
	// Twin rails. Dark foot, bolt, rusty web and thin polished head.
	float bolt=paint_band(d-.773,.238,aa)*paint_band(tie,.128,aa);
	bed=mix(bed,vec3(.13,.117,.104),bolt*.93);
	bed+=vec3(.232,.226,.194)*paint_band(abs(d-.773)-.174,.043,aa)*paint_band(tie,.049,aa);
	bed=mix(bed,vec3(.114,.094,.083),paint_band(d-.77,.153,aa)*.93);
	bed=mix(bed,vec3(.406,.297,.218),paint_band(d-.779,.098,aa));
	bed=mix(bed,vec3(.762,.75,.70)+wear.r*.5,paint_band(d-.751+.024*side,.054,aa));
	return mix(c,bed,max(dark,paint_band(d,1.60,aa)*.82));
}

vec3 highway(vec3 c,vec2 p,vec4 line,float pixels,float aa,float apron){
	float m=line.z;
	bool path=m==0.;
	bool heavy=m==2.;
	float width=road_half(m);
	float d=line.x;
	float s=line.y;
	float side=line.w;
	vec3 stone=brush_sample(p,2.,24.,pixels);
	vec3 chips=brush_sample(p,path?2.:1.,31.,pixels);
	vec3 track=brush_sample(vec2(s,d*side),1.,19.,pixels);
	float rough=stone.b*.058;
	// At a junction the kerb follows the union of the carriageways.
	float rim=width-apron+rough;
	float stain=track.r+.27*track.g;
	float track_width=path?.49:(heavy?1.29:.92);
	float lane=abs(d-track_width+stain*.048);
	vec3 verge=vec3(.365,.309,.246)+pigment(stone,1.03);
	if(lot_scale.x>4.)verge=vec3(.31,.325,.335)+pigment(stone,1.08);
	vec3 lay;
	if(path){
		lay=vec3(.727,.542,.317)+pigment(chips,.95);
		lay-=vec3(.182,.143,.086)*paint_band(lane,.163+stone.b*.094,.058);
		lay+=.062*paint_band(lane-.167,.046,aa);
		lay-=.096*paint_band(d-.913,.122,aa);
		lay+=.052*track.r;
		lay=mix(lay,verge,smoothstep(.94,1.61,rim+stone.b*.25));
	}else{
		vec3 warm_road=heavy?vec3(.351,.367,.388):vec3(.369,.38,.406);
		if(heavy && lot_scale.x>4.)warm_road=vec3(.32,.338,.367);
		lay=warm_road+pigment(chips,.91)+pigment(track,.28);
		float wheel=paint_band(lane,.265+chips.b*.048,.144);
		lay-=wheel*(.032+.02*track.b);
		lay-=.057*paint_band(lane,.07+chips.b*.032,.061);
		lay+=.012*paint_band(lane-.12,.04,aa);
		float border=width-.756;
		lay-=.081*paint_band(rim-border+.216,.219,aa*1.7);
		lay-=.124*paint_band(rim-border,.072+rough,aa);
		// Segmented kerb on the same line as the original painted shoulder.
		vec3 curb=(lot_scale.x>4.?vec3(.64,.618,.566):vec3(.74,.668,.536))+pigment(stone,.88);
		if(surface_state.w>.5)curb=vec3(.733,.776,.80)+pigment(stone,.84);
		curb-=.211*paint_band(cycle(s+side*.62,1.92),.034,aa);
		curb+=.097*paint_band(rim-border-.112,.044,aa);
		curb-=.127*paint_band(rim-border-.324,.077,aa);
		lay=mix(lay,curb,smoothstep(border+.018-aa,border+.018+aa,rim));
		lay=mix(lay,verge,smoothstep(border+.328-aa,border+.333+aa,rim));
		// Recessed cast-iron grates near the gutter. Mirror alternate sides.
		vec2 grate=vec2(cycle(s-13.6+side*6.8,29.4),rim-border+.273);
		float deck=paint_band(grate.x,.403,aa)*paint_band(grate.y,.181,aa);
		float bar=paint_band(grate.x,.347,aa)*paint_band(grate.y,.114,aa);
		float slot=paint_band(cycle(grate.x,.119),.034,aa);
		vec3 iron=vec3(.423,.397,.349)+pigment(chips,.59);
		iron-=.297*bar*(.18+.82*slot);
		iron+=.154*paint_band(grate.y+.14,.026,aa);
		lay=mix(lay,iron,deck*smoothstep(8.,16.,pixels));
		if(heavy){
			float dashed=length(vec2(max(0.,cycle(s-1.25,4.85)-1.25),d));
			float stripe=paint_band(dashed,.156+chips.b*.047,aa);
			float edge=paint_band(d-1.865,.064+rough*.3,aa);
			float broken=1.-smoothstep(.16,.57,chips.b+track.r*.5);
			lay-=edge*.112;
			lay=mix(lay,vec3(.976,.815,.384)+pigment(chips,1.12),stripe*(.27+.73*broken));
		}
	}
	float snow=surface_state.w*paint_band(d-width+.192,.18,.24);
	lay=mix(lay,vec3(.705,.761,.811)+pigment(stone,.84),snow*.78);
	return mix(c,lay,paint_band(rim,width-.047,aa*1.9+.042));
}
vec3 concrete(vec3 c,vec2 p,float pixels,float aa,float cold){
	vec3 fleck=brush_sample(p,0.,23.,pixels);
	vec3 grit=brush_sample(p,2.,33.,pixels);
	float variance=brush_sample(p,0.,6.7,pixels).r;
	vec2 q=mod(p,lot_scale);
	vec2 panel=floor(p/lot_scale);
	// Unequal pours, slightly different curing colour and chipped edges.
	vec3 tint=texelFetch(brushes,ivec3(ivec2(mod(panel*vec2(71.,43.),1024.)),0),0).rgb-.5;
	vec2 joint=mod(p+lot_scale*.5,lot_scale)-lot_scale*.5;
	float edge=min(abs(joint.x),abs(joint.y));
	float fracture=abs(fleck.b)*.029;
	float chip=smoothstep(.27,.67,grit.b+variance*.8);
	float recess=paint_band(edge,.025+fracture+chip*.042,aa);
	float bevel=paint_band(min(abs(joint.x-.076),abs(joint.y-.076)),.026+fracture,aa);
	vec3 local=c+pigment(fleck,1.05)+grit.r*.234+variance*.158;
	local+=tint.g*.15+tint.b*vec3(.052,.045,.033);
	local-=vec3(.112,.117,.109)*recess;
	local+=.068*bevel*(1.-chip);
	local-=paint_band(edge,.118,.126)*(.025+.066*chip);
	// White bay marks on industrial hardstands follow the original paint.
	if(lot_scale.x>4.){
		float y=mod(p.y,28.);
		float paint=max(paint_band(y-.23,.217,aa),paint_band(q.x-1.20,.084,aa)*step(y,5.));
		float worn=smoothstep(-.30,.12,.19-grit.b-variance*.63);
		local=mix(local,vec3(.778,.773,.692)+fleck.r*.9,paint*worn*.65*(1.-recess*.58));
	}
	return mix(local,c,cold);
}

// Individual tips, leaf groups, frost and grit have pixel silhouettes at
// the same scale as actors. Sample a premultiplied tile with a clear gutter.
// Integer lattice choices keep them in place through pan, resize and replay.
vec3 speck_seed(vec2 id,float family){
	vec3 state=fract((id.xyx+family)*vec3(.1573,.1371,.1933));
	state+=dot(state,state.yzx+vec3(31.27,41.13,19.45));
	return fract((state.xxy+state.yzz)*state.zyx);
}
vec3 speck_tile(vec3 c,vec2 r,float pixels,float family,vec3 seed,float alpha,float size){
	if(any(lessThan(r,vec2(.035)))||any(greaterThan(r,vec2(.965))))return c;
	float pick=floor(seed.x*128.);
	vec2 tile=vec2(mod(pick,32.),floor(pick/32.)+family*4.);
	float lod=clamp(log2(32./(pixels*size)),0.,2.);
	vec4 dab=textureLod(brushes,vec3((tile+r)/32.,8.),lod);
	float fade=smoothstep(9.,18.,pixels)*alpha;
	return c+(dab.rgb*(.855+.21*seed.y)-c*dab.a)*fade;
}
vec3 ground_specks(vec3 c,vec2 p,float pixels,float family,float count,float alpha,float size){
	if(pixels<9. || count<.001)return c;
	vec2 plane=vec2(p.x-p.y,(p.x+p.y)*.5);
	vec2 grid=plane/size;
	grid+=vec2(.277,.51)*family;
	grid.x+=fract(floor(grid.y)*.617);
	vec3 seed=speck_seed(floor(grid),family);
	if(seed.z>=count)return c;
	float shrink=1.16+.49*seed.y;
	vec2 r=(fract(grid)-.5)*shrink+.5;
	r+=vec2(fract(seed.x*11.)-.5,fract(seed.z*19.2)-.5)*.369;
	return speck_tile(c,r,pixels,family,seed,alpha,size/shrink);
}

// Place whole clusters in the planter's reference frame, then orient *each*
// silhouette towards the isometric camera. No screen-horizontal plant rows.
vec3 seeded_rows(vec3 c,vec3 plot,vec2 axis,float pixels,float family,float alpha,float density){
	if(pixels<9.)return c;
	vec2 cell_size=vec2(.5/(.4+plot.z*.038),.67);
	vec2 grid=(plot.xy+vec2(.044,0.))/cell_size;
	vec3 seed=speck_seed(floor(grid),family);
	if(seed.z>=density)return c;
	vec2 jitter=vec2(fract(seed.x*7.),fract(seed.z*31.))-.5;
	vec2 delta=(fract(grid)-.5+jitter*vec2(.186,.274))*cell_size;
	vec2 d=axis*delta.x+vec2(-axis.y,axis.x)*delta.y;
	float size=.61+.22*seed.y;
	vec2 r=vec2(d.x-d.y,(d.x+d.y)*.5)/size+.5;
	return speck_tile(c,r,pixels,family,seed,alpha,size);
}

// A depth ramp for each water body replaces the broad baked specular
// streaks in a close view. The shoal is *under* the moving surface.
vec3 wavelets(vec3 c,vec2 p,vec2 plane,float pixels,float zoom_level,float depth){
	float amount=ground_fade(pixels);
	if(amount<.001)return c;
	vec2 spot=plane*vec2(.81,1.57);
	vec3 wave=brush_sample(spot-vec2(seconds*.28,seconds*.44),7.,19.,pixels);
	vec3 tide=brush_sample(spot*.72+vec2(seconds*.38,seconds*.29),7.,12.,pixels);
	float glint=smoothstep(.30,.74,wave.b+1.12*tide.b);
	float ripple=.72*wave.r+.43*tide.r+.063*wave.b+.27*glint;
	vec3 shine=vec3(.594,.787,.903)*ripple;
	if(!cover_ready)return max(vec3(.02),c+amount*shine);
	vec3 shoal=brush_sample(p,2.,15.,pixels);
	vec3 wash=textureLod(sky_noise,plane*vec2(.0047,.0088)-vec2(.001,.003)*seconds,0.).rgb;
	float coastal=clamp(1.-depth*.096+shoal.r*.22,0.,1.);
	vec3 deep=mix(vec3(.049,.218,.388),vec3(.065,.291,.333),step(4.,lot_scale.x));
	vec3 shallow=mix(vec3(.21,.568,.56),vec3(.366,.589,.59),step(4.,lot_scale.x));
	if(surface_state.w>.5){
		deep=vec3(.082,.253,.416);
		shallow=vec3(.265,.485,.565);
	}
	vec3 local=mix(deep,shallow,pow(coastal,1.67));
	local*=.884+.212*wash.g+.107*wash.r;
	local+=shine*(.78+wash.r*.54)+vec3(.37,.58,.67)*rain_ripples(plane,zoom_level);
	float lip=depth-.12-.08*wave.b-.05*tide.g;
	float foam=paint_band(lip,.082+.055*shoal.b,.082);
	foam*=.35+.73*smoothstep(-.24,.29,shoal.b+wave.b*.67);
	float drift=paint_band(depth-1.46-.39*wash.r-.38*tide.r,.068,.065);
	local+=.29*vec3(.86,.92,.84)*(foam+drift*smoothstep(-.1,.38,wave.b)*.35);
	local+=smoothstep(.3,.98,coastal)*pigment(shoal,.52);
	return mix(c,max(vec3(.02),local),amount);
}

vec3 planted_soil(vec3 c,vec3 plot,vec2 axis,vec2 p,float pixels,float aa){
	vec3 leaves=brush_sample(p,3.,25.,pixels);
	vec3 tilth=brush_sample(plot.xy,2.,22.,pixels);
	vec3 colour=brush_sample(plot.xy*vec2(1.28,.31),3.,9.,pixels);
	// Coarse painted rows, fine drill lines and the tractor's twin wheel
	// tracks follow one and the same field origin, even across tile seams.
	float row=(plot.x+.041+.033*colour.r)*(.4+plot.z*.038);
	float gap=cycle(row-.5,1.);
	float wheel=paint_band(cycle(row-1.,4.),.124+tilth.b*.026,.039);
	float furrow=paint_band(gap,.093+leaves.b*.023,aa*.61);
	float edge=paint_band(gap-.15,.058,aa*.58);
	float drill=cycle(row*3.+.032*colour.r,1.);
	float ridge=paint_band(drill,.096+leaves.b*.065,aa*1.44);
	float stem=paint_band(drill-.24,.098+tilth.b*.061,.084);
	vec3 straw=vec3(.691,.549,.224);
	if(plot.z==1.||plot.z==4.)straw=vec3(.476,.608,.204);
	if(plot.z==2.)straw=vec3(.814,.674,.332);
	if(plot.z==3.)straw=vec3(.548,.46,.191);
	if(plot.z==5.)straw=vec3(.605,.41,.204);
	float value=dot(c,vec3(.25,.65,.10));
	vec3 warm=vec3(1.,.926,.678);
	vec3 local=mix(c,straw+(.84*value-.84*dot(straw,vec3(.25,.65,.10)))*warm,.68);
	float track=.045*edge-.065*furrow-.062*wheel;
	float grain=.032*stem-.037*ridge+.04*colour.b+.043*leaves.b;
	local+=warm*(track+grain)+.81*pigment(leaves,1.)+.33*pigment(tilth,.79);
	if(plot.z==1.||plot.z==4.){
		float block=cycle(plot.y-.83,1.65);
		local+=vec3(.048,.058,.015)*paint_band(block,.48,.05)*(1.-furrow);
	}
	float family=plot.z==1.||plot.z==4.?2.:(plot.z==5.?7.:1.);
	float crop_alpha=clamp(.77+.19*stem-.32*wheel-.25*furrow+.19*tilth.b,.12,.94);
	local=seeded_rows(local,plot,axis,pixels,family,crop_alpha,.824+.16*colour.b-.10*wheel);
	return ground_specks(local,p+vec2(12.5,-25.4),pixels,family,.226,crop_alpha*.581,.952);
}

// Materials use local parcel/kerb coordinates in 2.5 m source units.
// Large slab joints, coursed granite and running-bond brick have distinct
// scales and edges, independent of the zoom or page resolution.
vec3 city_paving(vec3 base,vec2 p,vec2 uv,float mat,float edge,float px,float aa){
	vec3 fines=brush_sample(p,0.,23.,px);
	vec3 dust=brush_sample(p+vec2(17.,6.),2.,9.,px);
	if(mat==4.){
		vec3 grass=vec3(.422,.503,.293)+pigment(dust,.88)+pigment(fines,.55);
		float edging=1.-smoothstep(.095-aa,.095+aa,edge);
		return mix(grass,vec3(.737,.72,.635),edging);
	}
	if(mat>=3.){
		vec3 tar=vec3(.39,.398,.396)+pigment(brush_sample(p,1.,26.,px),.80)+pigment(dust,.62);
		if(mat==5.){
			float stripe=max(street_band(cycle(uv.x,1.22),.031,aa),street_band(uv.y-.09,.045,aa));
			float stop=street_band(uv.y-.44,.062,aa)*street_band(cycle(uv.x-.61,1.22),.38,aa);
			tar=mix(tar,vec3(.81,.79,.691),stripe*clamp(.8+dust.g,.38,1.));
			tar=mix(tar,vec3(.82,.64,.28),stop*.8);
		}
		return tar;
	}
	bool brick=mat==2.;
	vec2 interval=brick?vec2(.24,.125):(mat==1.?vec2(.64,.38):vec2(2.35,1.78));
	float row=floor(uv.y/interval.y);
	if(mat>0.)uv.x+=mod(row,2.)*interval.x*.5;
	vec2 tile=floor(uv/interval);
	float variation=fract(dot(fract(tile*vec2(.1031,.0973)),vec2(37.28,91.93)));
	vec2 dist=abs(mod(uv+interval*.5,interval)-interval*.5);
	float seam=min(dist.x,dist.y);
	float joint=street_band(seam,brick?.009:.016,aa*.78);
	float clear=smoothstep(1.7,4.,interval.y*px);
	vec3 tone=brick?vec3(.643,.476,.393):(mat==1.?vec3(.738,.71,.649):vec3(.589,.581,.551));
	if(mat==0.)tone=mix(tone,base,.34);
	tone+=pigment(fines,.69)+pigment(dust,.40);
	tone+=((variation-.5)*(brick?.11:.064)-joint*.165+.043*street_band(seam-.043,.018,aa*.65))*clear;
	return tone;
}

vec3 city_walk(vec3 base,vec2 p,vec4 road,float width,float apron,vec3 stripe,float pixels,float aa){
	float across=-apron;
	float outer=width>=5.5?3.8:2.6;
	float s=road.y;
	float along=cycle(s-4.,11.2);
	float bed=width>=3.45?min(min(across-.43,1.63-across),3.8-along):-1.;
	float rim=min(across,outer-across);
	bed=min(bed,abs(stripe.x)-1.78);
	vec3 walk=city_paving(base,p,vec2(s,across),1.,rim,pixels,aa);
	// Granite kerbs, pale tactile strip and staggered planted bays.
	float kerb=street_band(across-.16,.14,aa);
	walk=mix(walk,vec3(.798,.781,.718)-.16*street_band(cycle(s,.96),.017,aa),kerb);
	walk-=.096*street_band(across-.34,.029,aa);
	walk-=.069*street_band(across-outer+.09,.058,aa);
	float guide=street_band(across-outer+.52,.103,aa);
	walk=mix(walk,vec3(.812,.671,.372)-.092*street_band(cycle(s,.13),.026,aa),.62*guide);
	// Detectable warning paving at the two curb ramps.
	float ramp=street_band(stripe.x,.95,aa)*street_band(across-.45,.18,aa);
	walk=mix(walk,vec3(.80,.66,.395),.77*ramp);
	if(bed>-.1){
		vec3 turf=vec3(.374,.464,.264)+pigment(brush_sample(p,3.,19.,pixels),1.11);
		walk=mix(walk,turf,smoothstep(-aa,aa,bed));
		walk+=.135*street_band(bed,.074,aa);
	}
	return mix(base,walk,smoothstep(-.10,.07,rim));
}

// Moscow uses true carriageway widths. Keep the baked crossings and stop
// bars while resolving tar, lane paint, gutter seams and kerbs in metres.
vec3 boulevard(vec3 c,vec2 p,vec4 road,float half_width,float apron,float junction,vec3 stripe,float pixels,float aa){
	vec3 grit=brush_sample(p,1.,29.,pixels);
	float along=road.y;
	float d=road.x;
	float lanes=clamp(round((half_width-.7)/1.65),1.,5.);
	float median=half_width>=9.5?.92:0.;
	float lane=(half_width-.55-median)/lanes;
	float center=cycle(d-median-lane*.5,lane);
	float tyre=street_band(center-lane*.23,.075,max(.085,aa));
	vec3 tar=vec3(.373,.379,.377)+pigment(grit,.64);
	tar+=.026*grit.b-.039*tyre;
	float sep=cycle(d-median,lane);
	float white=street_band(sep,.048,aa)*smoothstep(1.08,2.35,pixels)*step(median+.1,d)*step(d,half_width-.7);
	white*=street_band(cycle(along,5.2),1.44,aa);
	float shoulder=street_band(d-half_width+.42,.063,aa);
	float pair=street_band(abs(d-median)-.104,.044,aa);
	float double_line=mix(street_band(d-median,.104,aa),pair,smoothstep(3.,7.,pixels));
	float wear=clamp(.87+grit.r*1.3,.36,1.);
	// Distance to the crossing carriageway at this point. Paint the
	// stripes on the lane surface, never on the perpendicular pavement.
	float approach=-junction;
	float paint=smoothstep(.05,.7,approach);
	// End both the centre island and the longitudinal markings before
	// pedestrians enter the traffic lanes. Leave the far curb continuous.
	if(stripe.z>0. && abs(stripe.y)<stripe.z-.25)
		paint*=smoothstep(1.1,1.4,abs(stripe.x));
	if(road.w==0. && d>.01)paint=0.;
	tar=mix(tar,vec3(.84,.824,.747),wear*max(shoulder,white)*paint);
	tar=mix(tar,vec3(.913,.828,.587),double_line*wear*paint);
	if(median>0.)tar=mix(tar,vec3(.456,.461,.358)+pigment(grit,.79),(1.-smoothstep(median-.19,median-.07,d))*paint);
	float drain=street_band(apron-.19,.145,aa);
	float curb=street_band(apron+.06,.115,aa);
	tar-=.086*drain;
	tar+=curb*(.235-.14*street_band(cycle(along,1.3),.034,aa));
	if(abs(stripe.x)<2.1 && abs(stripe.y)<stripe.z){
		float bars=street_band(cycle(abs(stripe.y)-.4,.86),.222,aa);
		float crossing=street_band(stripe.x,.92,aa)*mix(.39,bars,smoothstep(1.45,3.4,pixels));
		float stop=street_band(stripe.x-1.68,.1,aa)*step(.28,-stripe.y);
		float margin=smoothstep(.26,.45,stripe.z-abs(stripe.y));
		tar=mix(tar,vec3(.902,.877,.766),max(stop,crossing)*margin*wear*.94);
	}
	return mix(c,tar,smoothstep(-.34,-.07,apron));
}

vec3 ground_close(vec3 c,vec2 p,vec2 terrain,float pixels,float rock,float kind,float height){
	float amount=surface_fade(pixels);
	if(amount<.001)return c;
	float aa=(urban?.54:.64)/pixels;
	float cold=surface_state.w;
	vec4 index=chart_at(p);
	float apron;
	float measured;
	float junction;
	vec3 stripe;
	vec4 path=nearest_path(p,index,apron,measured,junction,stripe);
	vec2 crop_axis;
	vec4 plot=crop_at(p,index,crop_axis);
	float value=dot(c,vec3(.25,.65,.10));
	float chroma=max(max(c.r,c.g),c.b)-min(min(c.r,c.g),c.b);
	float dirt=terrain.y;
	bool grove=cover_ready?terrain.x>.111 && terrain.x<.348:kind==2.;
	bool slab=cover_ready?terrain.x>.733 && dirt>2.:kind==3. && chroma<.16;
	float farm=0.;
	if(!urban && plot.z>=0. && cold<.5 && !slab && !grove && dirt>2.45){
		farm=(1.-smoothstep(10.6,15.,height))*smoothstep(.0,.414,plot.w);
	}
	bool meadow=grove||((c.g-c.r>.007 || c.g-c.b>.15) && c.g-c.b>.055);
	if(urban && meadow)slab=false;
	vec3 local=c;
	if(urban && (!fine || pixels<1.15)){
		// At district scale the map already carries the broad land colours.
		local=c;
	}else if(cold>.5){
		vec3 flake=brush_sample(p,6.,26.,pixels);
		vec3 powder=brush_sample(p+vec2(6.,3.),6.,10.,pixels);
		local+=pigment(flake,1.58)+pigment(powder,.61);
		if(rock>.18||value<.479){
			vec3 slate=brush_sample(p,5.,21.,pixels);
			local+=pigment(slate,1.17)*smoothstep(.13,.84,max(rock,1.-value));
		}
		local=ground_specks(local,p,pixels,6.,.068+rock*.18,.75,1.38);
	}else if(slab){
		vec3 hard=lot_scale.x>4.?vec3(.446,.451,.463):vec3(.587,.536,.429);
		vec3 panel=mix(c,hard+vec3(.64*(value-dot(hard,vec3(.25,.65,.1)))),.52);
		local=concrete(panel,p,pixels,aa,0.);
		local=ground_specks(local,p,pixels,5.,.082,.76,1.48);
	}else if(farm<.999){
		float layer=meadow?3.:2.;
		if(grove)layer=4.;
		float cliff=grove?0.:smoothstep(.24,.83,urban?rock:max(rock,(height-8.)*.093));
		if(dirt<2.9)layer=2.;
		vec3 relief_grain=brush_sample(p,layer,26.,pixels);
		vec3 patina=brush_sample(p+vec2(16.3,-9.5),layer,11.2,pixels);
		if(cliff>0.){
			relief_grain=mix(relief_grain,brush_sample(p,5.,26.,pixels),cliff);
			patina=mix(patina,brush_sample(p+vec2(16.3,-9.5),5.,11.2,pixels),cliff);
		}
		float gain=layer==3.?1.08:1.;
		local+=pigment(relief_grain,gain)+pigment(patina,.31);
		if(dirt<1.65){
			float sand=1.-smoothstep(.07,1.64,dirt+.16*patina.r);
			vec3 grain=vec3(.73,.651,.488);
			if(lot_scale.x>4.)grain=vec3(.496,.448,.377);
			grain*=.87-.16*paint_band(dirt-.48,.31,.21);
			local=mix(local,grain+pigment(relief_grain,1.),sand*.75);
		}
		if(layer==3.||layer==4.){
			local=ground_specks(local,p,pixels,layer==3.?0.:4.,.55+patina.r,.77*(1.-.79*cliff),1.27);
		}else{
			float density=clamp(.128+rock*.27+(dirt<2.?.203:0.)+.17*patina.r,.014,.55);
			local=ground_specks(local,p,pixels,3.,density,.82,1.286);
			if(dirt>1.6 && rock<.72){
				float edge=.26*paint_band(apron+.58,.357,.79);
				local=ground_specks(local,p,pixels,0.,.053+edge,.77,1.38);
			}
		}
	}
	if(urban)local=mix(c,local,fine?smoothstep(1.15,3.05,pixels):0.);
	if(urban && cold<.5 && plot.z>=0.)local=city_paving(c,p,plot.xy,plot.z,plot.w,pixels,aa);
	if(farm>0.){
		vec3 field=planted_soil(c,plot.xyz,crop_axis,p,pixels,aa);
		local=mix(local,field,farm);
	}
	// The deck is a destructible model. Its cut-out must still expose water
	// and the banks beneath it after a collapse.
	if(terrain.x>.1 && dirt>.04){
		if(path.z==3.) local=mix(local,railway(local,p,path,pixels,aa),urban?smoothstep(1.7,4.2,pixels):1.);
		else if(path.z>=0.){
			if(urban && measured>0.){
				if(apron<0. && cold<.5)local=city_walk(local,p,path,measured,apron,stripe,pixels,aa);
				if(apron>-.3)local=mix(local,boulevard(c,p,path,measured,apron,junction,stripe,pixels,aa),smoothstep(-.3,-.03,apron));
			}
			else local=highway(local,p,path,pixels,aa,apron);
		}
	}
	return mix(c,max(vec3(.018),local),amount);
}
