// Each quad has a fixed source profile. Blue-grey wisps, a fuel pool,
// oily smoke and a venting ammunition rack burn down at different rates.
vec4 plume(vec2 uv_raw,vec4 source){
	vec2 p=floor(vec2(uv_raw.x-.5,uv_raw.y-.11)*144.)/144.;
	float elapsed=max(.0,seconds-.2*source.x);
	float duration=max(.2,.2*(source.y-source.x));
	float age=clamp(elapsed/duration,0.,1.);
	float mode=mod(source.w,4.);
	float key=floor(source.w*.25);
	float jitter=fract(key*.61803399);
	float t=floor(seconds*18.)/18.+key*.317;
	float burn=clamp((.2*source.y-seconds)*1.35,0.,1.);
	float decay=clamp((.2*source.z-seconds)*.23,0.,1.);
	float residual=smoothstep(.0,.18,(elapsed-duration)*.09);
	float h=p.y;
	float height=mode==3.?.49:(mode==0.?.62:.86);
	float wind=clamp((breeze.x-breeze.y)*.043,-.48,.48);
	float sway=(.058*sin(t*1.38-h*10.)+.077*(jitter-.5))*max(0.,h);
	float x=p.x-wind*max(.0,h)*(.54+h*.72)-sway;
	float lift_rate=mode==3.?.116:(mode==2.?.285:.19);
	vec2 st=vec2(x,h-t*lift_rate);
	vec3 a=texture(sky_noise,st*vec2(1.27,.89)+vec2(t*.015,key*.12)).rgb;
	vec3 b=texture(sky_noise,st*vec2(.64,.75)-vec2(t*.014,t*.045)).rgb;
	float drift=(b.r-.5)*(.115+h*.48);
	float spread=mode==1.?1.37:(mode==3.?.72:1.);
	float width=(.047+.207*max(.0,h))*spread*(.83+jitter*.36);
	float coverage=1.-abs(x-drift)/max(.024,width);
	float fingers=(a.g*.44+b.g*.56-.45)*1.99;
	float top=min(height,.09+elapsed*lift_rate);
	float smoke=smoothstep(.0,.45,coverage+fingers)*smoothstep(.0,.096,h-residual*.21)*(1.-smoothstep(top*.57,top,h));
	// A crosswind can carry the plume beyond the billboard. Dissolve
	// that edge before the quad boundary becomes a vertical cut.
	smoke*=1.-smoothstep(.345+.043*fingers,.498,abs(p.x));
	smoke*=decay*(.94-.43*h)*(mode==3.?.67:(mode==0.?.77:1.));
	float rim=clamp(.24+.69*h-x*.97+fingers*.39,0.,1.);
	vec3 soot=mix(vec3(.105,.096,.096),vec3(.398,.389,.384),rim);
	if(mode==1.) soot=soot*.69+vec3(.014,.021,.023);
	if(mode==3.) soot=soot*1.11+vec3(.105,.136,.16);
	soot=daylight(soot,0.);

	// Split low flames over a spill, a narrow intermittent jet for a
	// cook-off, and small glowing coals under smoke after the first flash.
	float root=h+.022+(b.r-.5)*.031;
	float feed=1.-smoothstep(.32,.98,age)*.65;
	float pulse=pow(max(.0,sin(t*3.14+key*.72)),6.);
	float lift=mode==0.?.76:(mode==1.?.59:(mode==2.?1.29+.43*pulse:.32));
	float reach=mode==0.?1.57:(mode==2.?.81:1.02);
	float flow=x-drift*.33-(a.r-.5)*h*.63;
	float tongues=.5+.50*sin(flow*126.+b.g*9.+sin(t*4.8)*2.1);
	float line_height=(.077+.13*tongues+.145*fingers)*lift*feed;
	float taper=max(.84,.91+h*1.75);
	float body=abs(flow)*taper*9.42/reach;
	if(mode==0.) body=abs(abs(flow)-.058)*taper*9.7;
	float fire=1.-body+fingers*.33-abs((root-.047)/max(.034,line_height))*.83;
	fire+=(a.b-.5)*.31+sin(t*1.73)*.094;
	fire*=smoothstep(-.028,.027,root+(a.g-.5)*.064);
	if(mode==3.) fire*=.32+.28*pulse;
	fire=clamp(fire,0.,1.)*burn;
	float glow=smoothstep(.071,.27,fire);
	vec3 flame=fire<.27?vec3(.681,.142,.04):fire<.45?vec3(.95,.248,.043):fire<.65?vec3(1.,.513,.068):fire<.81?vec3(1.,.785,.23):vec3(1.,.94,.626);
	float spark=step(mode==2.?.916:.975,a.b)*step(.53,a.g)*step(.018,h)*step(h,.4*feed)*step(.15,coverage)*burn;
	vec4 col=vec4(mix(soot,flame,glow),max(smoke,glow));
	return mix(col,vec4(1.,.67,.13,.88),spark);
}

vec4 fallout(vec2 uv_raw,vec4 info){
	float t=clamp((seconds-info.y*.2)*.72,0.,1.);
	vec2 uv=floor((vec2(uv_raw.x,1.-uv_raw.y)-vec2(.5,.75))*105.)/105.;
	vec2 q=uv-vec2((breeze.x-breeze.y)*t*.015,-t*.31);
	q/=max(.08,.23+t*.88);
	vec3 grain=texture(sky_noise,q*.56+vec2(info.z*.17,t*.07)).rgb;
	float r=length(q*vec2(.98,1.67));
	float f=(1.-smoothstep(.12,.5,r+.31*(grain.g-.5)))*(1.-smoothstep(.21,1.,t));
	vec3 color=info.x<.5?vec3(.43,.45,.248):vec3(.63,.555,.46);
	float fragments=step(.88,grain.b)*step(r,.56)*step(t,.51);
	return vec4(daylight(color*(.87+.28*grain.r-.44*fragments),0.),min(.8,.65*f+fragments*.75));
}
