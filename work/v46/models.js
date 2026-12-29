// Local right-handed meshes, projected on the same ground plane as the map.
let battleView=null,watchIndex=-1;
function closeZoom(res){return Math.max(1,res/Math.min(w/(N*(ortho?1:2)+30),h/(N+48)))}
function leaveBattle(restore=true){
 if(!battleView)return;
 let old=battleView;battleView=null;
 $('map').classList.remove('battle');$('battle').querySelector('span').textContent='近观';
 if(restore)centerCamera(old.p,old.zoom*(ortho===old.ortho?1:ortho?.77:1/.77));
 dirty=true
}
function watchBattle(next=false){
 let shots=sim.shots.filter(q=>sim.t-q.t<3.4&&q.visible);
 let sites=[];
 for(let i=0;i<objectives.length;i++){
 let a=shots.filter(q=>q.lane===i);
 if(a.length){
 let hits=a.flatMap(q=>q.k===4?[q.b]:[q.a,q.b]);
 sites.push({id:i,p:center(hits,a[0].b),weight:a.reduce((v,q)=>v+(q.k===4?4:q.k===2?3:1),0)})
 }}
 if(!sites.length)sites=allied().filter(g=>g.units.length).map(g=>({id:g.id,p:g,weight:g===focus()?2:1}));
 if(!sites.length)return;
 battleView.waiting=!shots.length&&!next;let index=next?(sites.findIndex(o=>o.id===watchIndex)+1)%sites.length:sites.indexOf(sites.reduce((a,b)=>a.weight>=b.weight?a:b));
 let site=sites[index];watchIndex=site.id;
 centerCamera(site.p,closeZoom(clamp(Math.min(w/165,h/102),4,8)));
 $('hover').hidden=true
}
function toggleBattle(){
 if(battleView){leaveBattle();return}
 if(show.clean)$('clean').click();selectTool('move');
 battleView={p:world(P(w/2,h/2)),zoom,ortho};watchIndex=-1;
 $('map').classList.add('battle');$('battle').querySelector('span').textContent='返回指挥';
 watchBattle()
}
$('battle').onclick=toggleBattle;$('nextBattle').onclick=()=>watchBattle(true);
function orient(u){
 let dx=u.x-u.prev.x,dy=u.y-u.prev.y;u.motion=Math.hypot(dx,dy);
 if(u.motion>.01){
 let theta=Math.atan2(dy,dx)-u.yaw;u.yaw+=clamp(Math.atan2(sin(theta),cos(theta)),-.61,.61);
 u.travel+=u.motion;if(sim.t-u.fired>1.3)u.aim=u.yaw
 }
 advanceVisualOffset(u);
 if(u.target)u.aim=Math.atan2(u.target.y-u.y,u.target.x-u.x)
}
const weaponData=[
 // count, spacing, flight time, horizontal muzzle offset and height
 [7,.108,.235,1.92,1.65],[5,.137,.24,5.55,2.95],[1,0,.34,8.12,3.32],
 [4,.115,.2,3.68,3.73],[1,0,1.52,7.25,8.15],[0,0,0,0,0]
];
const footmen=[[.7,-2.1],[1.65,.5],[-1.2,2.3],[-2.1,-.55]];
function fxTime(){return sim.t+Math.min(.1999,acc)}
function projectLocal(x,y,z=0){return ortho?[x,y]:[x-y,.5*(x+y)-1.26*z]}
function localPoint(theta,f,r,z=0){
 return projectLocal(cos(theta)*f-sin(theta)*r,sin(theta)*f+cos(theta)*r,z)
}
function oval(x,y,a,b,fill){
 c.beginPath();c.ellipse(x,y,a,b,0,0,TAU);c.fillStyle=fill;c.fill()
}
function line3(a,b,col,width){
 c.strokeStyle=col;c.lineWidth=width;c.beginPath();c.moveTo(...a);c.lineTo(...b);c.stroke()
}
function teamPaint(s){
 return s?['#a89869','#745b41','#422f29','#fa5139','#ffda90','#c4af77']:['#879977','#516551','#253932','#29cdff','#ceffff','#afbd94']
}
function vehicle(u,t){
 let {k,yaw,aim}=u,side=u.g.s,[top,mid,low,paint,hi,rim]=teamPaint(side);
 const m=u.m??k,[length,width,wheels,turret,barrel,tipHeight]=silhouettes[m];
 let tank=k===2,gun=k===4,truck=m===5||m===17,light=m===3,tracked=wheels>0;
 const scout=m===12,boat=m===13,heavy=m===15;
 if(m===11||m===16||m===9){top=side?'#88765a':'#748266';rim=side?'#b09774':'#9da88a'}
 if(m===10||boat){top=side?'#ba9e74':'#a9a071';mid=side?'#81513b':'#64664a'}
 let angle=yaw,cs=cos(angle),sn=sin(angle);
 function rotate(a){angle=a;cs=cos(a);sn=sin(a)}
 function at(x,y,z=0){return projectLocal(x*cs-y*sn,x*sn+y*cs,z)}
 function slab(x,y,z,L,W,H,cut,fill,sideColor=mid,shade=low,inset=0){
 let l=L*.5,b=W*.5,d=Math.min(cut,l*.92,b*.92);
 let coords=d?[[-l+d,-b],[l-d,-b],[l,-b+d],[l,b-d],[l-d,b],[-l+d,b],[-l,b-d],[-l,-b+d]]:[[-l,-b],[l,-b],[l,b],[-l,b]];
 let roof=[],base=[];
 for(let [a,b] of coords){base.push(at(x+a,y+b,z));roof.push(at(x+a*(1-inset),y+b*(1-inset),z+H))}
 if(!ortho)for(let i=0;i<coords.length;i++){
 let j=(i+1)%coords.length,A=base[i],B=base[j];
 if(B[0]-A[0]>.0001)continue;
 poly(c,[A,B,roof[j],roof[i]],B[1]>A[1]?shade:sideColor)
 }
 poly(c,roof,fill);
 if(sx>3&&fill!==paint&&fill!=='#23272a'){c.strokeStyle='#18222d6b';c.lineWidth=.105;c.stroke()}
 }
 let tread='#222823',metal='#50554a',tire='#202825';
 for(let sign of [-1,1]){
 let r=sign*width*.416;
 if(tracked){
 slab(0,r,.07,length-.4,1.18,1.25,.53,metal,tread,'#1e2221');
 let near=sign*(cs-sn)>0;
 if(!ortho&&near)for(let i=0;i<wheels;i++){
 let [x,y]=at((i/(wheels-1)-.5)*length*.76,r+sign*.59,.63);
 oval(x,y,.51,.53,'#181d1d');oval(x,y,.32,.34,'#666b5c');oval(x,y,.17,.18,low)
 }
 if(sx>2.1)for(let i=-4;i<=4;i++)line3(at(i,r-.5,1.35),at(i,r+.5,1.35),'#202221',.18)
 }else{
 if(light)for(let f of [-.56,.56])slab(f,r,.19,.86,.72,.81,.16,tire,tire,tire);
 let axles=truck?[-3.8,-2,3.65]:light?[-2.12,2.12]:[-3.1,-1.12,1.12,3.1];
 for(let f of axles){
 slab(f,r,0,1.42,.99,1.35,.21,tire,tire,tire);
 if(!ortho&&sign*(cs-sn)>0){
 let [x,y]=at(f,r+sign*.55,.76);oval(x,y,.7,.76,tire);oval(x,y,.4,.41,metal);oval(x,y,.21,.21,'#838572')
 }}
 }}
 slab(0,0,.92,length,width*.89,k===1?.7:1.22,.74,top,mid,low,.11);
 for(let s of [-1,1]){
 slab(.24,s*width*.426,1.38,length*.9,.56,.31,.13,mid,low,low);
 slab(-.1,s*width*.434,1.4,1.45,.59,.5,.04,paint,paint,paint);
 line3(at(length*.41,s*width*.29,1.91),at(length*.45,s*width*.26,1.8),'#ffedb0',.39)
 }
 if(m===16){
  slab(-.56,0,1.86,6.7,3.72,1,.44,top,mid,low,.1);
  slab(2.94,0,1.96,2.16,3.18,1,.26,rim,mid,low,.19);
  for(let s of [-1,1]){
   slab(3.84,s*.68,2.47,.25,1.08,.45,.04,'#20333a');
   slab(-1.65,s*.89,2.86,2.55,1.48,.6,.1,'#907f50','#57452c');
   for(let f of [-2.4,-.92])slab(f,s*.89,3.47,.21,1.46,.04,0,low)
  }
  slab(.59,0,2.87,.68,3.18,.05,0,paint);return
 }
 if(heavy){
  slab(4.35,0,1.96,3.65,4.14,1.47,.27,top,mid,low,.09);
  for(let s of [-1,1]){
   slab(6,s*.96,2.74,.22,1.65,.47,.02,'#19323a');
   slab(4.24,s*1.08,3.46,1.42,1.28,.09,.18,rim);
   slab(-2.2,s*1.76,2,4.82,.66,.52,.1,metal)
  }
  slab(-6.22,0,.32,.5,5.2,1.83,.08,metal,tread);
  for(let j=0;j<5;j++)slab(.3+j*.39,0,2.15,.2,3.2,.08,0,tread);
  slab(5.3,0,3.44,.41,3.6,.07,0,paint);
  rotate(aim);
  slab(-3.96,0,2.04,3.85,2.91,1.29,.26,mid);
  const a=at(-4.7,0,2.8),b=at(barrel-1.25*Math.max(0,1-(t-u.fired)*3.9),0,tipHeight);
  for(let s of [-1,1])line3(at(-1.7,s*.91,2.18),at(1.6,s*.56,5.5),rim,.5);
  line3(a,b,tread,1.15);line3(a,b,top,.78);
  line3(a,at(1.59,0,5.48),metal,1.55);line3(a,at(1.59,0,5.48),rim,.79);
  slab(-5.13,0,2.85,1.51,1.78,1.36,.2,top);return
 }
 if(truck||light){
 let x=truck?2.39:.55;
 slab(x,0,2.08,truck?2.18:3,3.11,1.28,.32,rim,mid,low,.09);
 for(let sign of [-1,1])line3(at(x-.54,sign*1.52,2.85),at(x+.93,sign*1.52,2.85),'#1b3037',.61);
 line3(at(x+(truck?1.1:1.54),-1.12,2.79),at(x+(truck?1.1:1.54),1.12,2.79),'#22383c',.65);
 slab(x,0,3.38,1.18,2.77,.07,.05,paint);
 }
 if(truck){
 if(m===17){
  slab(-2,0,1.96,6.04,3.91,.66,.06,'#62533c');
  for(let x of [-3.87,-2.05,-.23])for(let s of [-1,1]){
   slab(x,s*.89,2.6,1.7,1.68,1.05,.06,'#b08c51','#76512f','#51432f');
   for(let d of [-.47,.47])slab(x+d,s*.89,3.66,.16,1.65,.05,0,'#403e2b')
  }
  slab(4,0,2.05,1.6,2.65,.68,.18,mid);slab(4.88,0,1.68,.14,2.36,.96,0,tire);
  slab(-5.04,0,2.29,.18,3.75,.84,0,paint);return
 }
 slab(-1.86,0,1.98,6.6,3.78,1.92,.28,'#b9a374','#837650','#645536',.07);
 for(let i=-4;i<=1;i++)line3(at(i-.23,-1.72,3.96),at(i-.23,1.72,3.96),'#695d46',.16);
 slab(4.4,0,2.08,1.96,2.53,.53,.2,top);slab(5.37,0,1.29,.11,2.19,1.2,.03,tire);for(let j=-4;j<=4;j++)line3(at(5.45,j*.21,1.4),at(5.45,j*.21,2.37),metal,.095);
 slab(-2.6,0,4,.88,3.55,.04,0,paint); return
 }
 if(!light){
 for(let i=0;i<4;i++)line3(at(-length*.4+i*.39,-1.27,2.18),at(-length*.4+i*.39,1.27,2.18),'#2c3938',.21);
 slab(length*.29,0,2.17,1.32,2.55,.08,.11,paint);
 }
 if(m===8){
  slab(0,0,1.49,9.45,4.12,1.11,.97,top,mid,low,.25);
  for(let s of [-1,1]){
   slab(3.56,s*.72,2.55,1,1.17,.17,.13,'#1c333b');
   for(let j=-3;j<1;j++)slab(j,s*1.64,2.21,.49,.22,.21,.05,tire)
  }
  slab(-2.95,0,2.62,1.2,2.49,.11,.08,paint)
 }else if(k===1||scout){
 slab(-1.04,0,1.54,6.22,3.83,.61,.32,top,mid,low,.05);for(let i=0;i<5;i++)slab(2.2+i*.43,0,1.63-i*.13,.55,3.61-i*.11,.58,.1,top);
 slab(-1.95,0,2.18,1.24,2.8,.13,.16,mid)
 }
 if(boat){
  slab(2.72,0,1.79,3.9,4.23,.62,.87,top,mid,low,.16);
  slab(4.48,0,1.6,.22,3.48,1,.05,rim);
  for(let j=0;j<4;j++)slab(-3.8+j*.4,0,2.18,.18,3.22,.15,0,tread)
 }
 if(m===10)for(let s of [-1,1])slab(-4.86,s*1.38,1.65,1.1,1.67,1.12,.38,top);
 if(m===11)for(let s of [-1,1]){
  slab(3.61,s*1.28,2.19,2.07,2.22,.39,.24,rim);
  for(let j=0;j<3;j++)slab(3.05+.57*j,s*1.28,2.59,.11,1.86,.04,0,mid)
 }
 if(tank&&m!==10)for(let sign of [-1,1])for(let i=-3;i<=3;i++)slab(i*1.13,sign*2.53,1.61,1.02,.62,.62,.08,i===0?paint:top,i===0?paint:mid);
 rotate(aim);
 let z=light?3.36:m===8?2.64:boat?2.39:2.15,H=m===10?1.14:tank?1.47:m===14?1.43:gun?2.14:light?.42:m===8?.65:1.05;
  slab(gun?-1.13:-.17,0,z,turret,turret*.76,H,gun?.21:tank?1.65:.63,rim,mid,low,gun?.06:.21);
 if(gun)slab(-2.27,0,z+H,2,3.14,.14,.14,top);
 if(m===1){slab( 0,-.72,z+H,1.63,.48,.36,.08,low);slab(.78,-.72,z+H,.22,.52,.39,.08,metal)}
 if(scout){
  slab(-1,0,3.24,.61,.62,1.76,.08,metal);
  slab(-1,0,4.96,.6,3.01,1.38,.16,top,mid,low);
  line3(at(-1.45,.8,3.25),at(-1.45,.8,6.98),tire,.16)
 }
 if(m===10)for(let s of [-1,1])slab(1.28,s*1.03,2.31,1.68,1.45,1.05,.49,rim,mid,low,.23);
 if(m===11){
  for(let s of [-1,1])for(let j=0;j<3;j++)slab(2.14-j*.53,s*(.58+j*.57),2.78,1.31,.87,1.03,.18,j===1?rim:top,mid,low,.2);
  slab(-1.95,0,2.78,1.26,3.72,.81,.2,mid);
  line3(at(-.93,.86,4.02),at(1.66,.86,4.02),tire,.29)
 }
 if(m===2)for(let i=-2;i<=2;i++)slab(1.47-.29*abs(i),i*.61,z+H-.22,.68,.57,.41,.09,top);
 slab(-.36,0,z+H,Math.min(turret*.66,2.7),.67,.055,.11,paint);
 let [hx,hy]=at(-.68,.61,z+H+.14);
 if(!light){oval(hx,hy,.78,.49,low);oval(hx-.1,hy-.12,.59,.36,top)}
 if(sx>=2.15&&!ortho)line3(at(-turret*.33,-.58,z+H),at(-turret*.33,-.58,z+H+2.56),'#25271e',.097);
 let kick=Math.max(0,1-(t-u.fired)*3.9)*(tank||gun?1.18:.22);
 let tip=barrel-kick,tipZ=tipHeight-(gun?kick*.72:0),root=at(.6,0,z+H*.65),end=at(tip,0,tipZ);
 if(m===4){
 slab(1.58,0,3.36,1.74,2.18,1.16,.3,top);
 for(let sign of [-1,1]){
 let p=at(1.8,sign*.71,3.78),stop=at(tip*.53,sign*.55,lerp(z+H*.65,tipZ,.48));
 line3(p,stop,low,.5);line3(p,stop,rim,.23)
 }
 }
 let thick=m===14?.67:gun?.94:tank||m===9?.65:light||m===8?.26:.44;
 if(m===9)line3(at(.9,.76,2.97),at(tip-.51,.76,3.06),'#19241f',.34);
 line3(root,end,'#19241f',thick+.23);
 line3([root[0],root[1]-.13],[end[0],end[1]-.13],gun?'#788078':rim,thick*.66);
 line3(root,at(tip*.48,0,lerp(z+H*.65,tipZ,.44)),mid,thick*1.62);
 line3(at(tip-(gun?1.4:.89),0,tipZ-(gun?1.1:0)),end,'#242722',thick*1.25);
 if(m===4){
 let a=at(tip-1.45,0,tipZ-1.06),b=at(tip-1.32,0,tipZ-.98);
 line3(a,b,hi,1.12);
 line3(at(tip-.65,-.74,tipZ-.48),at(tip-.65,.74,tipZ-.48),'#252d2b',.84);
 }
 if(gun||tank)oval(end[0],end[1],thick*.39,thick*.42,'#0d1615')
}
function footSquad(u,time,wet){
 let [top,mid,low,paint,hi,rim]=teamPaint(u.g.s);
 let facing=u.aim,walking=u.motion>.01,phase=(u.travel-(u.motion||0)*(1-acc*5))*1.6;
 for(let i=0;i<(u.m===7?2:u.m===6?3:4);i++){
 let [f,r]=footmen[i],[x,y]=localPoint(u.yaw,f,r);
 let stride=walking?sin(phase+i*2):0,crouch=!walking&&u.g.contact?.44:0;
 c.save();c.translate(x,y);
 let pt=(a,b,z)=>localPoint(facing,a,b,z);
 let head=pt(.09,0,wet?.4:2.5-crouch+abs(stride)*.13);
 if(wet){
 oval(0,.18,1.2,.46,'#e1fffabc');oval(0,.1,.95,.35,'#358e94');
 for(let side of [-1,1])line3(pt(0,side*.28,.18),pt(sin(time*7+i+side)*.8,side*.85,.06),rim,.29)
 }else{
 oval(.62,.2,1.53,.65,'#13231d83');
 for(let s of [-1,1]){
 let hip=pt(0,.16*s,1.12-crouch),boot=pt(stride*s*.55-.14,.25*s,.12),knee=pt(.26+stride*s*.37,.23*s,.64-crouch*.5);
 line3(hip,knee,low,.46);line3(knee,boot,'#252921',.39)
 }
 line3(pt(-.2,0,1.12-crouch),pt(-.1,0,1.98-crouch),low,1.34);
 line3(pt(-.08,0,1.12-crouch),pt(0,0,1.98-crouch),mid,1.04);
 line3(pt(-.42,0,1.48-crouch),pt(-.51,0,1.85-crouch),paint,.88);
 line3(pt(-.64,0,1.22-crouch),pt(-.65,0,1.82-crouch),'#555532',.55);
 if(u.m===7&&i===1){
   line3(pt(-1.2,-.49,.94),pt(-.51,-.49,3.3),'#484d30',.72);
   line3(pt(-.61,-.49,3.03),pt(-.51,-.49,3.3),'#bd9a55',.82)
 }
 if(u.m===7&&i===0){
   for(let s of [-1,1])line3(pt(1.3,0,1.57),pt(1.96,s*.88,.06),low,.22);
   line3(pt(1.3,0,1.57),pt(.22,0,.1),low,.22);
   line3(pt(-.67,0,1.75),pt(2.86,0,1.75),'#636337',.85);
   line3(pt(-.5,0,1.96),pt(2.7,0,1.96),rim,.28);
   line3(pt(.52,0,2.26),pt(1.26,0,2.26),low,.54);
   line3(pt(1.2,0,2.3),pt(1.43,0,2.3),hi,.34);
   line3(pt(2.45,0,1.75),pt(2.95,0,1.75),'#101918',.95);

  }
 if(u.m===6&&i===0){
  line3(pt(.33,0,1.8),pt(3.05,0,1.97),low,.35);
  line3(pt(1.22,0,1.78),pt(1.37,0,1.04),'#473126',.5);
  for(let s of [-1,1])line3(pt(2.36,0,1.87),pt(2.61,s*.47,1.14),low,.16)
 }
 let end=pt(1.92,0,1.92-crouch);
 line3(pt(.04,.16,1.82-crouch),end,'#161b19',.26);
 line3(pt(.95,0,1.89-crouch),pt(1.39,0,1.91-crouch),'#b17944',.24);line3(pt(.8,0,1.77-crouch),pt(1,0,1.36-crouch),'#131918',.23);
 for(let s of [-1,1]){
 let elbow=pt(.38,s*.49,1.54-crouch);
 line3(pt(0,s*.35,1.96-crouch),elbow,top,.45);line3(elbow,pt(s<0?1:.61,0,1.88-crouch),'#494638',.32)
 }
 }
 oval(...head,.79,.73,'#17201e');oval(head[0]-.04,head[1]-.18,.66,.58,top);
 oval(head[0]-.18,head[1]-.28,.5,.32,paint);oval(head[0]-.34,head[1]-.43,.2,.1,hi);c.restore()
 }}
// Sample along distance travelled, never frame time or the gameplay RNG.
// Offsets belong only to the sprite, not the unit's cell or firing solution.
const swayWidth=[1.65,.92,.68,1.1,.65,.82];
function advanceVisualOffset(u){
 let r=u.sway;
 if(!r){
  if(u.motion<=.01)return;
  const key=(u.id*1741+u.g.id*9539+u.g.s*29081)&65535;
  r=u.sway={x:0,y:0,phase:noiseData[key]*TAU,bias:noiseData[(key+113)&65535]*2-1,
   pace:(.8+.4*noiseData[(key+157)&65535])*(u.k ? .069:.128)};
  // travel is the sprite's odometer, also used by the distant sprite cache.
  if(!u.k)u.travel+=noiseData[(key+227)&65535]*TAU/1.6
 }
 r.px=r.x;r.py=r.y;
 if(u.motion<=.01){
  r.x*=.66;r.y*=.66;
  if(abs(r.x)+abs(r.y)<.04)r.x=r.y=0;
  return
 }
 const t=u.travel*r.pace,amplitude=swayWidth[u.k]*(u.cell?.t===6 ? .18:u.cell?.wet ? .4:1);
 const side=amplitude*(.5*r.bias+.68*sin(t+r.phase)+.21*sin(.43*t-r.phase));
 const ahead=amplitude*.42*cos(.77*t+r.phase);
 const dx=cos(u.yaw),dy=sin(u.yaw),ease=u.k ? .24:.35;
 r.x+=ease*(dx*ahead-dy*side-r.x);
 r.y+=ease*(dy*ahead+dx*side-r.y);
 if(inRiver(u.x+r.x,u.y+r.y)!==inRiver(u.x,u.y)){
  r.x*=.3;r.y*=.3;
  if(inRiver(u.x+r.x,u.y+r.y)!==inRiver(u.x,u.y))r.x=r.y=0
 }
}
function displayPosition(u,alpha=clamp(acc*5)){
 const r=u.sway;
 const x=lerp(u.prev.x,u.x,alpha),y=lerp(u.prev.y,u.y,alpha);
 return r?P(x+lerp(r.px,r.x,alpha),y+lerp(r.py,r.y,alpha)):P(x,y)
}
const modelScale=[.53,.58,.63,.51,.60,.56];
function unitScale(k){return sx*(ortho?1.16:1)*modelScale[k]}
// Clip only the sprite footprint. Read the worker's cached depth samples;
// the main thread never has to read pixels back from the display canvas.
const occlusionMasks=new WeakMap();
function clipScenery(q,pos,size,gun,u){
 let view=depthView;if(!view)return;
 // Cache in screen space only for stationary models. Never retain tile buffers.
 const stationary=u&&u.prev.x===u.x&&u.prev.y===u.y;
 if(stationary){
  let last=occlusionMasks.get(u);
  if(last&&last.id===view.id&&last.x===pos.x&&last.y===pos.y){
   if(last.cut)c.clip(last.cut,'evenodd');
   return
  }
 }
 let ratio=pixelRatio,L=tileSize+4;
 let left=Math.max(0,floor((q.x-size*(gun?15:11))*ratio));
 let right=Math.min(combatLayer.width,Math.ceil((q.x+size*(gun?15:11))*ratio));
 let top=Math.max(0,floor((q.y-size*(gun?16:10))*ratio));
 let bottom=Math.min(combatLayer.height,Math.ceil((q.y+size*7)*ratio));
 let base=(pos.x+pos.y)*.5,z=base-(q.y-oy)/sx;
 let limit=32768+floor((base+512)*6),cut=null;
 const unit=1/(ratio*sx),step=unit*view.scale,origin=(.5/ratio-ox)/sx*view.scale;
 for(let row=top;row<bottom;row++){
  let y=(row+.5)*unit-oy/sx,ty=y*view.scale,j=floor(ty/tileSize);
  if(j<view.d||j>=view.d+view.rows)continue;
  let offset=(floor(ty)-j*tileSize+2)*L+2;
  let terrainLimit=ortho?Infinity:64*Math.max(z+.42,base-y+.6);
  let span=-1,x=left,tx=origin+left*step;
  while(x<right){
   let i=floor(tx/tileSize),stop=Math.min(right,x+Math.max(1,Math.ceil(((i+1)*tileSize-tx)/step)));
   let tile=i>=view.a&&i<view.a+view.columns&&view.data[(j-view.d)*view.columns+i-view.a];
   let at=offset-i*tileSize;
   for(;x<stop;x++,tx+=step){
    let value=tile&&tile[at+floor(tx)];
    let blocked=value>=32768?(ortho||value>limit):value>terrainLimit;
    if(blocked&&span<0)span=x;
    if(span>=0&&(!blocked||x===right-1)){
     if(!cut){cut=new Path2D();cut.rect(0,0,combatLayer.width/ratio,combatLayer.height/ratio)}
     cut.rect(span/ratio,row/ratio,(x-span+(blocked?1:0))/ratio,1/ratio);span=-1
    }
   }
  }
 }
 if(stationary)occlusionMasks.set(u,{id:view.id,x:pos.x,y:pos.y,cut});
 if(cut)c.clip(cut,'evenodd')
}
// Low projected size: keep shadows and body in one image. Every sprite
// still goes through the same depth, team, health and selection tests.
const distantUnits=new Map(),atlases=[];
function modelSlot(key){
 let slot;
 if(distantUnits.size===2048){
  const oldest=distantUnits.keys().next().value;
  slot=distantUnits.get(oldest);distantUnits.delete(oldest)
 }else{
  let index=distantUnits.size,page=index>>9;
  if(!atlases[page])atlases[page]=surface(2048,1024);
  slot={page:atlases[page],x:(index&31)*64,y:((index>>5)&15)*64}
 }
 distantUnits.set(key,slot);
 return slot
}
function distantModel(u,t,wet){
 const k=u.k,foot=!k,dir=foot?8:16;
 const yaw=round(u.yaw*dir/TAU)&(dir-1);
 const aim=k===5?0:round(u.aim*dir/TAU)&(dir-1);
 const phase=foot?(wet?floor(t*4)%4:u.motion>.01?(round(u.travel*1.6*4/TAU)&3):u.g.contact?4:5):round(clamp(1-(t-u.fired)*3.9)*2);
 const key=(((((((u.m??k)*2+u.g.s)*2+Number(ortho))*2+Number(!!wet))*16+yaw)*16+aim)*6+phase);
 let img=lookupSprite(distantUnits,key);
 if(!img){
  const save=c,old=sx;
  img=modelSlot(key);c=img.page.getContext('2d');c.save();c.translate(img.x,img.y);c.clearRect(0,0,64,64);c.beginPath();c.rect(0,0,64,64);c.clip();
  c.translate(32,36);c.scale(1.8,1.8);c.lineCap='square';c.lineJoin='miter';sx=4;
  const model={k,m:u.m,g:u.g,yaw:yaw*TAU/dir,aim:aim*TAU/dir,fired:foot?-1:t-(1-phase/2)/3.9,motion:u.motion,travel:u.travel};
  if(foot)footSquad(model,t,wet);
  else{
   if(wet){oval(0,.4,6,2.4,'#dfffffc7');oval(0,.1,5.6,2,'#257589');c.scale(.85,.68)}
   else oval(1.1,.47,6.26,ortho?3.6:2.8,'#121b19a0');
   vehicle(model,t)
  }
  c.restore();sx=old;c=save;
 }
 c.drawImage(img.page,img.x,img.y,64,64,-32/1.8,-20,64/1.8,64/1.8)
}
let crowdedView=false;
function drawUnits(){
 if(sx<1.12&&!battleView)return [];
 let visible=[],time=fxTime(),margin=Math.ceil(sx*14+6);
 for(let side of sim.sides)for(let g of side.groups){
 if(g.s&&!g.visible)continue;
 for(let u of g.units){
 if(g.s&&!u.spotted)continue;
 let pos=displayPosition(u);
 let px=ox+sx*(ortho?pos.x:pos.x-pos.y);if(px< -margin||px>w+margin)continue;
 let q=loc(pos);
 if(q.x< -margin||q.x>w+margin||q.y< -margin||q.y>h+margin)continue;
 visible.push({u,q,pos})
 }}
 crowdedView=visible.length>(crowdedView?115:150);
 const distant=crowdedView&&sx*pixelRatio<3.55;
 visible.sort((a,b)=>a.q.y-b.q.y);
 for(let {u,q,pos} of visible){
 let wet=inRiver(u.x,u.y),size=unitScale(u.k),selUnit=!battleView&&!u.g.s&&sel.includes(u.g.id);
 c.save();clipScenery(q,pos,size,u.k===4,u);c.translate(q.x,q.y);c.scale(size,size);
 if(selUnit){
 selectionBrackets(u,size);
 }
 if(u.motion>.01&&u.k&&!wet&&sx>1.9){
 for(let j=0;j<5;j+=distant?3:1){
 let a=(time*1.1+j*.2)%1,[x,y]=localPoint(u.yaw,-3.8-a*8,cos(j*5.7+u.id)*2,a*1.75);
 puff(x,y,1.48+a*1.71,'#e5c691',.21*(1-a))
 }}
 if(distant)distantModel(u,time,wet);
 else if(!u.k)spriteFoot(u,time,wet);
 else{
 if(wet){oval(0,.4,6,2.4,'#dfffffc7');oval(0,.1,5.6,2,'#257589');c.scale(.85,.68)}
 else{oval(1.1,.47,6.26,ortho?3.6:2.8,'#121b19a0')}
 spriteUnit(u,time)
 }
 c.restore();
 }
 return visible
}
// Use the same interpolated positions and visibility as the sprites. Draw on
// the screen canvas so even the smallest bars keep a one-pixel outline.
function drawHealthBars(visible){
 const thickness=sx<4?2:3,tag=thickness+1;
 const ceiling=new Int32Array(w).fill(h+thickness+3);
 for(let i=visible.length-1;i>=0;i--){
  let {u,q}=visible[i];
  const size=unitScale(u.k),span=clamp(round(size*6),6,24),width=span+tag+3;
  let x=round(q.x-width/2),y=round(q.y-size*(u.k===4?9.6:6.1))-thickness-3;
  if(x+width<0||x>w||q.y>h+size*5||q.y<0)continue;
  // Stack bars when multiple reinforcements share a spawn point.
  y=Math.max(0,y);
  const left=Math.max(0,x),right=Math.min(w,x+width);
  for(let j=left;j<right;j++)y=Math.min(y,ceiling[j]-thickness-3);
  if(y<0)continue;
  ceiling.fill(y,left,right);

  let ratio=clamp(u.hp/u.type.hp),fill=Math.max(1,round(span*ratio));
  c.fillStyle='#0a1017';c.fillRect(x,y,width,thickness+2);
  c.fillStyle=u.g.s?'#ff6548':'#45baff';c.fillRect(x+1,y+1,tag,thickness);
  if(!u.g.s&&sx>=1.4&&u.response){
   // White crosshair for a return shot, amber chevron for a short withdrawal.
   c.fillStyle='#0a1017';c.fillRect(x-7,y-1,7,7);
   if(u.response.kind==='return'){
    c.fillStyle='#fffbd2';c.fillRect(x-6,y+2,5,1);c.fillRect(x-4,y,1,5)
   }else{
    c.fillStyle='#ffd04a';c.fillRect(x-6,y+1,1,2);c.fillRect(x-5,y+2,1,2);c.fillRect(x-4,y+3,1,2);c.fillRect(x-3,y+2,1,2);c.fillRect(x-2,y+1,1,2)
   }
  }
  x+=tag+2;
  c.fillStyle='#41474b';c.fillRect(x,y+1,span,thickness);
  c.fillStyle=ratio>.5?'#89ed52':ratio>.25?'#ffd047':'#ff5138';
  c.fillRect(x,y+1,fill,thickness);
  if(thickness>=3){
   c.fillStyle='#ffffff50';c.fillRect(x,y+1,fill,1);
   c.fillStyle='#09141b9c';
   for(let i=4;i<span;i+=4)c.fillRect(x+i-1,y+1,1,thickness)
  }
 }
 return []
}

