#include "res://view/ground_brush.gdshaderinc"
// World-space close materials for both orthographic renderers. Distances here
// are in source units, not screen pixels or simulation hexes.
uniform sampler2D chart : filter_nearest,repeat_disable;
uniform int chart_side=0;
uniform sampler2D soil_map : filter_linear,repeat_disable;
uniform bool cover_ready=false;
uniform bool urban=false;

// Urban lane/kerb geometry is resolvable before individual grains of soil.
// Keep water, snow and non-urban terrain on the original close-detail ramp.
float surface_fade(float pixels){
	if(urban && grain_ready)return smoothstep(.53,1.82,pixels);
	return ground_fade(pixels);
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
		bool street=flow.x!=3.;
		if(rank>front){
			if(street){
				if(abs(dot(axis,best_axis))<.83 && best.z>=0. && best.z!=3.){
					if(abs(dot(axis,cross_axis))>=.83 || best_gap>cross_gap){
						cross_axis=best_axis;
						cross_gap=best_gap;
					}
				}else if(abs(dot(axis,cross_axis))>=.83){
					cross_gap=-10.;
				}
				best_axis=axis;
				best_gap=gap;
			}
			front=rank;
			measured=flow.w;
			float side=sign(dot(across,vec2(-axis.y,axis.x)));
			// End caps may carry asphalt, never lane paint bending around a cul-de-sac.
			if(station!=span)side=0.;
			best=vec4(d,span+flow.y,flow.x,side);
		}else if(street && best.z>=0. && best.z!=3. && abs(dot(axis,best_axis))<.83 && gap>cross_gap){
			cross_axis=axis;
			cross_gap=gap;
		}
	}
	if(best.z>=0. && best.z!=3.)junction=cross_gap;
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
#include "res://view/pavement.gdshaderinc"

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
	vec3 deep=mix(vec3(.049,.218,.388),vec3(.065,.291,.333),(industrial?1.:0.));
	vec3 shallow=mix(vec3(.21,.568,.56),vec3(.366,.589,.59),(industrial?1.:0.));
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
	// 160/255 marks the broad road corridor. Its unpaved margins need
	// their own soil grain, even when the baked colour is almost uniform.
	bool slab=cover_ready?terrain.x>.68 && dirt>2.:kind==3. && chroma<.16;
	float farm=0.;
	if(!urban && plot.z>=0. && cold<.5 && !slab && !grove && dirt>2.45){
		farm=(1.-smoothstep(10.6,15.,height))*smoothstep(.0,.414,plot.w);
	}
	bool meadow=grove||((c.g-c.r>.007 || c.g-c.b>.15) && c.g-c.b>.055);
	if(urban && meadow && (!cover_ready || terrain.x<.73))slab=false;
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
		float fill=cover_ready?smoothstep(.67,.91,terrain.x):1.;
		vec3 margin=c;
		if(fill<1.)margin+=pigment(brush_sample(p,meadow?3.:2.,26.,pixels),1.-fill);
		local=mix(margin,concrete(c,p,pixels,aa),fill);
		local=ground_specks(local,p,pixels,5.,.045,.55*fill,1.1);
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
			if(industrial)grain=vec3(.496,.448,.377);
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
				if(apron>-aa)local=mix(local,boulevard(p,path,measured,apron,junction,stripe,pixels,aa),smoothstep(-aa,aa,apron));
			}
			else local=highway(local,p,path,pixels,aa,apron,junction);
		}
	}
	return mix(c,max(vec3(.018),local),amount);
}
