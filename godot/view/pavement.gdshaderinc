// The chart uses 2.5 m source coordinates in every map. Work in metres
// inside the material, including the subpixel footprint of signs and joints.
const float GROUND_M=2.5;
uniform bool industrial=false;

float paving_hash(vec2 index){
	vec3 q=fract(vec3(index.xyx)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

// One longitudinal pour seam, scored panel joints and a bright lip on
// one side only. The narrow mortar disappears before the panel colour.
vec3 stonework(vec3 tone,vec2 point,vec2 interval,float half_joint,bool stagger,vec3 fines,vec3 wear,float aa){
	float row=floor(point.y/interval.y);
	if(stagger)point.x+=mod(row,2.)*interval.x*.5;
	vec2 tile=floor(point/interval);
	float variation=paving_hash(tile);
	vec2 seam=mod(point+interval*.5,interval)-interval*.5;
	float dist=abs(seam.x)<abs(seam.y)?seam.x:seam.y;
	float size=min(interval.x,interval.y)/aa;
	float clear=smoothstep(3.1,7.6,size);
	float chip=smoothstep(.12,.38,wear.b+.5*fines.r);
	float cut=street_band(dist,half_joint*(1.+chip*.75),aa);
	float lip=street_band(dist-.033,.014,aa);
	float collar=street_band(dist,.052,max(.075,aa));
	tone+=pigment(fines,.77)+pigment(wear,.42);
	tone+=clear*((variation-.5)*(stagger?.061:.044)-.199*cut+.064*lip*(1.-chip)-collar*(.013+.031*chip));
	return tone;
}

vec3 concrete(vec3 base,vec2 p,float pixels,float aa){
	vec3 aggregate=brush_sample(p,0.,33.,pixels);
	vec3 grit=brush_sample(p+vec2(13.,1.),2.,16.,pixels);
	vec3 stain=brush_sample(p,0.,6.7,pixels);
	vec2 m=p*GROUND_M;
	float a=aa*GROUND_M;
	// An unmarked apron has no parking paint. Explicit parking parcels
	// have a separate material, shared by both render paths.
	vec2 interval=urban?vec2(1.25,1.):(industrial?vec2(4.5,3.):vec2(3.,2.5));
	vec3 slab=industrial?vec3(.481,.482,.469):vec3(.586,.548,.469);
	vec3 local=mix(slab,base,urban?.20:.34)+pigment(stain,.43);
	local=stonework(local,m,interval,urban?.010:.017,false,aggregate,grit,a);
	if(urban){
		vec2 joint=mod(m+2.*interval,4.*interval)-2.*interval;
		local-=.066*street_band(min(abs(joint.x),abs(joint.y)),.019,a);
	}
	return local;
}

vec3 gutter(vec3 base,float s,float across,float side,float pixels,float a,vec3 grit){
	float channel=street_band(across-.225,.155,a);
	base-=.067*channel+.092*street_band(across-.055,.035,a);
	base+=.054*street_band(across-.402,.026,a);
	float plate=cycle(s+side*6.5,32.);
	if(plate<.5 && across<.57){
		float frame=street_band(plate,.335,a)*street_band(across-.229,.166,a);
		float slots=street_band(cycle(plate,.083),.021,a)*street_band(across-.229,.117,a);
		vec3 iron=vec3(.242,.232,.206)+grit.r*.32-.149*slots+.12*street_band(across-.372,.018,a);
		base=mix(base,iron,frame*smoothstep(6.,15.,pixels));
	}
	return base;
}

vec3 railway(vec3 c,vec2 p,vec4 line,float pixels,float aa){
	vec3 gravel=brush_sample(p,2.,34.,pixels);
	vec3 wear=brush_sample(p,1.,23.,pixels);
	float d=line.x*GROUND_M;
	float s=line.y*GROUND_M;
	float a=aa*GROUND_M;
	float ballast=1.-smoothstep(1.68-a,2.42+a,d+gravel.b*.21);
	vec3 bed=vec3(.353,.325,.299)+pigment(gravel,1.30)+pigment(wear,.41);
	bed-=.098*street_band(d,1.32,max(.2,a));
	float tie=cycle(s-.17,.66);
	float tie_detail=smoothstep(3.,9.,pixels);
	float rib=street_band(d,1.365+wear.b*.035,a)*mix(.34,street_band(tie,.117,a),tie_detail);
	vec3 wood=vec3(.388,.318,.248)+pigment(wear,.83)+wear.b*.063;
	wood+=.077*street_band(tie-.091,.023,a)*tie_detail;
	bed=mix(bed,wood,rib);
	// 1.52 m inside gauge, 70 mm heads. The vehicle wheel centres in
	// rail_models.gd use the same 0.795 m lateral offset.
	float rail=d-.795;
	float bolt=street_band(rail,.181,a)*street_band(tie,.091,a);
	bed=mix(bed,vec3(.154,.139,.119),bolt*.83*tie_detail);
	bed+=.214*street_band(abs(rail)-.117,.028,a)*street_band(tie,.039,a)*tie_detail;
	bed=mix(bed,vec3(.164,.112,.090),street_band(rail,.112,a)*.94);
	bed=mix(bed,vec3(.512,.397,.285),street_band(rail,.067,a)*.88);
	bed=mix(bed,vec3(.853,.827,.754)+wear.r*.44,street_band(rail,.035,a));
	return mix(c,bed,ballast);
}

vec3 highway(vec3 c,vec2 p,vec4 line,float pixels,float aa,float apron,float junction){
	bool path=line.z==0.;
	bool heavy=line.z==2.;
	float width=road_half(line.z)*GROUND_M;
	float d=line.x*GROUND_M;
	float s=line.y*GROUND_M;
	float a=aa*GROUND_M;
	vec3 stone=brush_sample(p,2.,25.,pixels);
	vec3 chips=brush_sample(p,path?2.:1.,33.,pixels);
	float rim=width-apron*GROUND_M+stone.b*.074;
	vec3 verge=(industrial?vec3(.389,.381,.35):vec3(.453,.376,.275))+pigment(stone,.95);
	vec3 lay;
	if(path){
		float track=abs(d-.89+stone.r*.30);
		lay=vec3(.685,.534,.334)+pigment(chips,1.04)+pigment(stone,.38);
		lay-=vec3(.172,.139,.085)*street_band(track,.203+stone.b*.065,max(.115,a));
		lay+=.054*street_band(track-.224,.046,a);
		lay-=.078*street_band(d,.38,max(a,.24));
		lay=mix(lay,verge,smoothstep(1.65,3.12,rim+stone.b*.55));
	}else{
		float edge=width-(heavy?1.46:1.87);
		float lane=heavy?(edge-.55)*.5:min(3.72,edge-.45);
		float wear=clamp(.82+chips.r*1.34-.38*stone.b,.32,1.);
		float center=cycle(d-.16-lane*.5,lane);
		float run=street_band(cycle(s,9.),1.5,a);
		float border=street_band(d-.16-lane,.069,a);
		float sides=street_band(d-edge+.61,.066,a);
		float stripe=heavy?street_band(d-.139,.057,a):street_band(d,.063,a)*run;
		float paint=(1.-smoothstep(edge-.48,edge+.01,rim))*smoothstep(-.54,.12,-junction);
		if(line.w==0. && d>.01)paint=0.;
		lay=asphalt(p,heavy?vec3(.337,.347,.361):vec3(.384,.388,.397),chips,pixels);
		lay-=rolling_wear(center,lane,a,stone)*paint;
		lay=mix(lay,vec3(.878,.848,.742),max(sides,heavy?border*run:0.)*wear*paint);
		lay=mix(lay,vec3(.935,.778,.424),stripe*wear*paint);
		lay=gutter(lay,s,edge-rim,line.w,pixels,a,stone);
		float curb=street_band(rim-edge-.1,.10,a);
		vec3 concrete_tone=vec3(.645,.612,.556)+pigment(stone,.80);
		concrete_tone-=.184*street_band(cycle(s+line.w*.51,1.),.014,a);
		lay=mix(lay,verge,smoothstep(edge+.12-a,edge+.25+a,rim));
		lay=mix(lay,concrete_tone,curb);
	}
	float snow=surface_state.w*street_band(rim-width+.65,.57,max(a,.62));
	lay=mix(lay,vec3(.705,.761,.811)+pigment(stone,.84),snow*.78);
	return mix(c,lay,1.-smoothstep(width-.95-a,width+a,rim));
}

// Parcels (plazas, paths, courtyards, parking) carry their own local axes.
// The parking generator places each car at x = .61 + n * 1.22 source units.
vec3 city_paving(vec3 base,vec2 p,vec2 uv,float mat,float edge,float pixels,float aa){
	vec2 m=uv*GROUND_M;
	float border=edge*GROUND_M;
	float a=aa*GROUND_M;
	vec3 fines=brush_sample(p,0.,28.,pixels);
	vec3 dust=brush_sample(p+vec2(17.,6.),2.,14.,pixels);
	if(mat==4.){
		vec3 grass=vec3(.414,.49,.283)+pigment(dust,.88)+pigment(fines,.55);
		return mix(grass,vec3(.708,.69,.608),street_band(border-.095,.095,a));
	}
	if(mat>=3.){
		vec3 grit=brush_sample(p,1.,30.,pixels);
		vec3 tar=asphalt(p,vec3(.39,.395,.394),grit,pixels);
		if(mat==5.){
			float slot=cycle(m.x-1.525,3.05);
			float lane=street_band(cycle(m.x,3.05),.057,a)*street_band(m.y-3.06,2.89,a);
			float line=max(lane,street_band(m.y-.19,.059,a));
			float chock=street_band(m.y-1.03,.092,a)*street_band(slot,.86,a);
			float wear=clamp(.86+dust.g-1.14*grit.r,.36,1.);
			tar-=.036*street_band(slot-.74,.22,max(.18,a))*street_band(m.y-3.8,2.31,a);
			tar=mix(tar,vec3(.841,.812,.714),line*wear);
			tar=mix(tar,vec3(.804,.615,.288),chock*wear);
			tar-=.088*street_band(m.y-1.16,.041,a)*street_band(slot,.86,a);
		}
		return tar;
	}
	bool brick=mat==2.;
	vec2 interval=brick?vec2(.24,.12):(mat==1.?vec2(.8,.48):vec2(1.6,1.2));
	vec3 tone=brick?vec3(.616,.463,.382):(mat==1.?vec3(.671,.651,.595):vec3(.599,.585,.552));
	if(mat==0.)tone=mix(tone,base,.19);
	return stonework(tone,m,interval,brick?.006:(mat==1.?.008:.012),mat>0.,fines,dust,a);
}

vec3 city_walk(vec3 base,vec2 p,vec4 road,float width,float apron,vec3 stripe,float pixels,float aa){
	// Match the planted bays and trees in the chart before converting to metres.
	float across=-apron;
	float outer=width>=5.5?3.8:2.6;
	float along=cycle(road.y-4.,11.2);
	float bed=width>=3.45?min(min(across-.43,1.63-across),3.8-along):-1.;
	bed=min(bed,abs(stripe.x)-1.78);
	float rim=min(across,outer-across);
	vec3 walk=city_paving(base,p,vec2(road.y,across),1.,rim,pixels,aa);
	float s=road.y*GROUND_M;
	float d=across*GROUND_M;
	float a=aa*GROUND_M;
	float inner=(outer-across)*GROUND_M;
	vec3 kerb=vec3(.752,.729,.669)-.21*street_band(cycle(s,1.),.016,a);
	walk=mix(walk,kerb,street_band(d-.111,.111,a));
	walk-=.102*street_band(d-.244,.029,a);
	walk-=.087*street_band(inner-.13,.046,a);
	float guide=street_band(inner-1.26,.15,a);
	walk=mix(walk,vec3(.793,.65,.364)-.092*street_band(cycle(s,.30),.014,a),.57*guide);
	float ramp=street_band(stripe.x*GROUND_M,1.97,a)*street_band(d-.601,.293,a);
	walk=mix(walk,vec3(.80,.66,.395),.74*ramp);
	if(bed>-.27){
		vec3 turf=vec3(.374,.464,.264)+pigment(brush_sample(p,3.,19.,pixels),1.11);
		walk=mix(walk,turf,smoothstep(-aa,aa,bed));
		walk+=.152*street_band(bed*GROUND_M,.067,a);
	}
	return mix(base,walk,smoothstep(-a,a,inner));
}

vec3 boulevard(vec2 p,vec4 road,float half_width,float apron,float junction,vec3 stripe,float pixels,float aa){
	vec3 grit=brush_sample(p,1.,32.,pixels);
	float s=road.y*GROUND_M;
	float d=road.x*GROUND_M;
	float a=aa*GROUND_M;
	float width=half_width*GROUND_M;
	float median=half_width>=9.5?2.1:0.;
	float lanes=clamp(round((width-.95-median)/3.45),1.,9.);
	float lane=(width-.95-median)/lanes;
	float center=cycle(d-median-lane*.5,lane);
	float sep=cycle(d-median,lane);
	float dash=street_band(cycle(s,9.),1.5,a);
	float white=street_band(sep,.063,a)*dash*step(median+.45,d)*step(d,width-1.42);
	float shoulder=street_band(d-width+.95,.072,a);
	float pair=street_band(abs(d-median)-.139,.061,a);
	float double_line=mix(street_band(d-median,.122,a),pair,smoothstep(4.,11.,pixels));
	float wear=clamp(.84+grit.r*1.88-grit.b*.66,.32,1.);
	// Use the union of adjacent roads for drains. End longitudinal paint
	// before the nearest transverse carriageway or pedestrian crossing.
	float paint=smoothstep(.14,1.31,-junction*GROUND_M);
	vec3 zebra=stripe*GROUND_M;
	if(zebra.z>0. && abs(zebra.y)<zebra.z-.24)
		paint*=smoothstep(2.18,2.48,abs(zebra.x));
	if(road.w==0. && d>.01)paint=0.;
	vec3 tar=asphalt(p,vec3(.362,.369,.377),grit,pixels);
	tar-=rolling_wear(center,lane,a,grit)*paint*step(d,width-.84);
	tar=mix(tar,vec3(.861,.839,.757),wear*max(shoulder,white)*paint);
	tar=mix(tar,vec3(.938,.836,.562),double_line*wear*paint);
	if(median>0.){
		vec3 island=vec3(.442,.463,.346)+pigment(grit,.79);
		island+=.176*street_band(d-median+.48,.1,a);
		tar=mix(tar,island,(1.-smoothstep(median-.44-a,median-.44+a,d))*paint);
	}
	tar=gutter(tar,s,apron*GROUND_M,road.w,pixels,a,grit);
	if(abs(zebra.x)<4.94 && abs(zebra.y)<zebra.z){
		float bars=street_band(cycle(zebra.y-.5,1.),.25,a);
		float crossing=street_band(zebra.x,2.,a)*mix(.43,bars,smoothstep(3.2,7.5,pixels));
		float stop=street_band(zebra.x-4.03,.16,a)*step(.39,-zebra.y);
		float margin=smoothstep(.37,.68,zebra.z-abs(zebra.y));
		tar=mix(tar,vec3(.893,.872,.779),max(stop,crossing)*margin*wear);
	}
	return tar;
}
