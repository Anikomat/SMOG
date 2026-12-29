// One simulation attack is a volley. Visual timing never consumes the game RNG.
function fireVolley(u,v,aim,power,w){
 let k=u.k,gun=w.indirect,d=D(u,aim.b),a=P(u.x,u.y),b=aim.b;
 let [count,delay,flight]=tracePatterns[w.kind],angle=Math.atan2(b.y-a.y,b.x-a.x);
 let duration=gun?.88+.0031*d:flight*(.56+.52*clamp(d/w.range));
 if(!k||w===u.type.weapons[0]){u.aim=angle;u.fired=sim.t}
 let destroyed=!gun&&!aim.miss&&v.hp<=0,wet=inRiver(b.x,b.y),blast=gun||['rocket','missile','cannon','light'].includes(w.kind);
 const muzzle=displayPosition(u,1),impact=gun||aim.miss?b:displayPosition(v,1);
 sim.shots.push({a,b,kind:w.kind,weapon:w.name,muzzle,impact,k,m:u.m,s:u.g.s,t:sim.t,angle,heading:u.yaw,duration,count,delay,gun,wet,blast,power,miss:aim.miss,moving:aim.moving,
 seed:(sim.ticks*347+u.id*71+u.g.id*231+u.g.s*842)&65535,visible:!u.g.s||u.spotted,
 lane:nearestLane(v),target:v.k,destroyed,life:duration+(count-1)*delay+(destroyed?13:blast?6.2:1.16)})
}
const glowTiles=new Map(),bursts=[];
for(let color of ['#ff5106','#ff7a08','#ff8103','#fff6b8','#ffbd30','#e5c691']){
 const tile=surface(64,64),g=tile.getContext('2d'),gr=g.createRadialGradient(32,32,0,32,32,32);
 gr.addColorStop(0,color);gr.addColorStop(.46,color+'99');gr.addColorStop(1,color+'00');
 g.fillStyle=gr;g.fillRect(0,0,64,64);glowTiles.set(color,tile)
}
function puff(x,y,r,color,opacity){
 if(opacity<=.012||r<=.05)return;
 let a=c.globalAlpha;c.globalAlpha*=clamp(opacity);
 c.drawImage(glowTiles.get(color),x-r,y-r,2*r,2*r);c.globalAlpha=a
}
const plumeSprites=[];
function smokeSprite(i){
 if(plumeSprites[i])return plumeSprites[i];
 let buf=surface(104,104),ctx=buf.getContext('2d'),random=rng(i*683+619),dark=i>=3&&i<6,water=i>=6;
 for(let j=0;j<64;j++){
 let a=random()*TAU,r=sqrt(random())*32,x=52+cos(a)*r,y=52+sin(a)*r;
 let rad=8+random()*14,col=round((water?230:dark?66:165)+random()*25-(y-45)*.74);
 let channel=t=>clamp(round(t),0,255);
 let color=water?[col-39,col-8,col+9]:dark?[col+1,col-3,col-7]:[col+21,col+6,col-18];
 let rgb=color.map(channel).join(',');
 let grad=ctx.createRadialGradient(x,y,0,x,y,rad);grad.addColorStop(0,'rgba('+rgb+',.58)');grad.addColorStop(.56,'rgba('+rgb+',.33)');grad.addColorStop(1,'rgba('+rgb+',0)');
 ctx.fillStyle=grad;ctx.fillRect(x-rad,y-rad,rad*2,rad*2)
 }
 return plumeSprites[i]=buf
}
function vapor(x,y,size,opacity,frame,angle=0){
 if(opacity<.012||size<.45||x< -size||x>w+size||y< -size||y>h+size)return;
 c.save();c.globalAlpha*=clamp(opacity);c.translate(x,y);c.rotate(angle);
 c.drawImage(smokeSprite(frame),-size,-size,size*2,size*2);c.restore()
}
function fireball(x,y,r,n){
 if(r<.2)return;
 puff(x,y,r*2.1,'#ff5106',.68);
 let d=r*1.25;c.drawImage(burstTile(n&15),x-d,y-d,2*d,2*d)
}
function burstTile(idx){
 if(bursts[idx])return bursts[idx];
 let tile=surface(120,120),c=tile.getContext('2d'),x=60,y=60,r=48,n=idx*1543;
 let g=c.createRadialGradient(x-r*.12,y+r*.2,0,x,y,r);
 for(let [edge,color] of [[.24,'#fffde6'],[.43,'#ffed78'],[.6,'#ffac25'],[.75,'#ff6a0f'],[.9,'#ce3611de'],[1,'#92220555']]){g.addColorStop(Math.max(0,edge-.148),color);g.addColorStop(edge,color)}
 c.fillStyle=g;c.beginPath();
 for(let i=0;i<16;i++){
 let a=TAU*i/16,k=r*(.69+.56*noiseData[(n+i*233)&65535]);
 c.lineTo(x+k*cos(a),y+k*sin(a))
 }
 c.closePath();c.fill();return bursts[idx]=tile
}
function flare(p,angle,r,power){
 if(r<.18)return;
 c.save();c.translate(p.x,p.y);c.rotate(angle);
 puff(0,0,r*2.1,'#ff7a08',.87);
 poly(c,[[-.26*r,0],[.29*r,-.26*r],[.16*r,-.73*r],[.64*r,-.32*r],[r*1.65,0],[r*.68,r*.22],[r*.29,r*.78],[r*.23,r*.23]],'#ffb629ee');
 poly(c,[[-r*.18,0],[.37*r,-r*.26],[1.36*r,0],[.3*r,.26*r]],'#ffffe7');
 disk(c,0,0,r*.22,'#fffdde');
 if(power)for(let s of [-1,1])line3([r*.17,0],[r*.31,s*r*.87],'#fff5aa',r*.09);
 c.restore()
}
function burstAt(x,y,age,scale,q,id,strong){
 const wet=q.wet,random=i=>noiseData[(q.seed+id*393+i*47)&65535];
 let size=scale*(strong?(q.gun?7.25:4.8):q.k===1?1.6:1);
 if(age<0||age>(strong?5.5:1.1))return;
 if(x< -size*6||x>w+size*6||y< -size*6||y>h+size*10)return;
 if(strong&&age<.57){
 let t=age/.57;
 c.save();c.globalAlpha=.64*(1-t);
 let r=size*(.5+2.1*Math.sqrt(t));
 c.beginPath();c.ellipse(x,y,r,r*(ortho?.92:.48),0,0,TAU);c.strokeStyle=wet?'#f2ffff':'#ffedb9';c.lineWidth=size*.16*(1-t);c.stroke();c.restore()
 }
 if(strong&&age<3.9){
 let t=age/3.9;
 for(let i=0;i<7;i++){
 let a=i*2.4,l=size*(.37+random(i)*.78),r=(.29+random(i+17)*.47)*size;
 let rise=age*(.76+random(i+200)*.97);
 let X=x+cos(a)*l*(.35+Math.min(1,age*2))+size*t*2.36;
 let Y=y+sin(a)*l*.42-size*rise*(ortho?.29:.73);
 vapor(X,Y,r*(.85+sqrt(age)*.96),.53*(1-t)**1.65*clamp(age*7),i%3+(wet?6:i%2?3:0),a*.18+t*.56)
 }
 }
 if(age<(strong?.94:.36)){
 let t=age/(strong?.94:.36);
 let count=strong?24:4;
 for(let i=0;i<count;i++){
 let a=random(i+22)*TAU,r=(strong?6.3:3.6)*size*(.26+random(i+8));
 let dx=cos(a)*r,dy=sin(a)*r*(ortho?1:.55);
 let f=t*1.22-.24*t*t,z=4*t*(1-t)*size*(.42+random(i+44)*2.25)*(ortho?.32:1);
 let X=x+dx*f,Y=y+dy*f-z;
 let bright=i%3>0||!strong;
 let col=wet?'#edffff':bright?t<.35?'#fff8b3':'#ff982d':'#473221';
 if(bright&&strong&&t<.47)puff(X,Y,size*.18,'#ff8103',.74);
 line3([X,Y],[X-dx*.054,Y-dy*.054+(1-2*t)*size*.32],col,Math.max(.72,size*(bright?.044:.092))*(1-t*.72))
 }
 }
 if(wet){
 if(age<.86)for(let j=-1;j<=1;j++)vapor(x+j*size*.52,y-size*(1-j*j*.6)*sin(age*3.59)*1.84,size*(.6+age),1-age/.86,7+j);
 return
 }
 if(!strong){
 vapor(x+size*age,y-size*age*2.6,size*(1.22+age*2.2),.64*(1-age),id%3);
 if(age<.135)flare(P(x,y),random(22)*TAU,size*1.44*(1-age/.14),false);
 return
 }
 if(age<.72){
 let t=age/.72,k=size*(.51+Math.min(1,t*5))*(1-t**1.2);
 for(let j=0;j<7;j++){
 let a=j*2.4,r=k*(.23+random(j+43)*.73);
 fireball(x+cos(a)*r,y+sin(a)*r*.71-k*t*1.35,k*(.23+.31*random(j+61)),q.seed+j*28+floor(age*26))
 }
 fireball(x,y-size*t,k*(.7-.34*t),q.seed+floor(age*38));
 if(t<.28)puff(x,y,k*2.8,'#fff6b8',1-t/.28)
 }
}
function wreck(q,v,age,s){
 if(age<0||q.wet)return;
 let x=v.x,y=v.y;
 if(x< -s*65||x>w+s*20||y< -s*25||y>h+s*70)return;
 let size=s*(q.destroyed?5:q.gun?4:2.46);
 c.save();c.globalAlpha*=clamp((q.destroyed?12:5.35)-age);
 oval(x,y,size*1.24,size*(ortho?1:.56),'#322a235e');
 oval(x,y,size*.79,size*(ortho?.7:.35),'#251d1b85');
 if(q.destroyed&&q.target!==0){
 for(let j=0;j<8;j++){
 let r=noiseData[(q.seed+j*47)&65535];
 let X=x+cos(j*2.42)*r*size*1.38,Y=y+sin(j*2.42)*r*size*.72;
 line3([X,Y],[X+size*r*.59,Y-size*.17],j%2?'#453732':'#23221f',size*(.11+.18*r))
 }
 for(let i=0;i<9;i++){
 let t=(age*.29+i/9)%1;
 vapor(x+t*t*size*3.7+sin(t*8+i)*size*.36,y-1-size*t*7,size*(.83+t*1.84),.92*(1-t)*clamp(1.5-age*.1),3+i%3,t*1.4)
 }
 for(let j=0;j<4;j++){
 let r=(.45+.38*sin(age*12+j))*clamp(1.36-age/8);
 fireball(x+size*(j*.44-.68),y-r*size*.61,size*r,q.seed+j*71+floor(age*20))
 }}
 c.restore()
}
function effects(ground=false){
 const time=fxTime(),s=clamp(sx*.75,.79,6.5),close=sx>1.12;
 for(let q of sim.shots){
 if(!q.visible&&!inSight(q.b))continue;
 if(ground&&!q.destroyed&&!q.blast)continue;
 let age=time-q.t;
 let v=loc(q.impact||q.b),p=loc(q.muzzle||q.a);
 if(Math.min(v.x,p.x)>w+230||Math.max(v.x,p.x)<-230||Math.max(v.y,p.y)<-160||Math.min(v.y,p.y)>h+sx*95+80)continue;
 let R=i=>noiseData[(q.seed+i*161)&65535];
 let heavy=q.blast,gun=q.gun,lift=gun?Math.min(63,D(q.a,q.b)*.188)*sx:heavy?2.65*sx:0;
 if(ortho)lift*=.12;
 if(ground){if(inSight(q.b)&&(q.destroyed||heavy))wreck(q,v,age-q.duration,s);continue}
 if(age>q.duration+(q.count-1)*q.delay+(heavy?5.5:1.1))continue;
 let tip=weaponData[q.k],zoom=unitScale(q.k);
 for(let i=0;i<q.count;i++){
 let t=age-i*q.delay;
 if(t<0)break;
 if(!heavy&&t>q.duration+1.1)continue;
 const shape=silhouettes[q.m];
 let [fx,fy]=localPoint(q.angle,q.kind==='mg'&&q.k?2.1:q.m===7?2.95:q.m===6&&i%3===0?3.05:shape?.[4]??tip[3],0,shape?.[5]??tip[4]);
 if(!q.k){
 let [a,b]=footmen[q.m===7?0:q.m===6?i%3:(i+q.seed)%4],[u,v]=localPoint(q.heading,a,b);
 fx+=u;fy+=v
 }
 let from=P(p.x+fx*zoom,p.y+fy*zoom);
 let spread=heavy?.48:q.k===1?2.7:3.1;
 let to=P(v.x+(R(i+29)-.5)*spread*zoom,v.y+((R(i+50)-.5)*spread-(ortho||q.miss||gun?0:q.wet?.14:q.target?1.55:.88))*zoom);
 let dx=to.x-from.x,dy=to.y-from.y,ang=Math.atan2(dy-4*lift,dx);
 let duration=q.duration*(heavy?1:.85+.29*R(i+22));
 let pos=a=>P(from.x+a*dx,from.y+a*dy-4*a*(1-a)*lift);
 let r=heavy?(gun?5.3:4.4):q.k===1?2.12:1.46;
 let flash=heavy?.195:.084;
 if(q.visible&&t<flash)flare(from,ang,Math.max(heavy?7:3,r*s)*(1-.68*t/flash),heavy);
 if(q.visible&&heavy&&t<2.65&&close){
 for(let j=-1;j<=1;j++){
 let drift=t*3.3*s,X=from.x+(cos(ang)*2-sin(ang)*j)*drift,Y=from.y+(sin(ang)*2+cos(ang)*j-1.28)*drift;
 vapor(X,Y,s*(1.29+4.7*sqrt(t)),.62*(1-t/2.65),j+1,j*t*.32)
 }}
 if(t<duration){
 let f=t/duration;
 if(!q.visible&&(f<.88||!inSight(P(lerp(q.a.x,q.b.x,f),lerp(q.a.y,q.b.y,f)))))continue;
 let tail=Math.min(heavy?.055:.092,(gun?3.25:3.9)*s/(Math.hypot(dx,dy-4*(1-2*f)*lift)||1));
 let b=pos(f),a=pos(Math.max(0,f-tail));
 if((gun||q.kind==='missile'||q.kind==='rocket')&&q.visible){
 let step=clamp(10/(Math.hypot(dx,dy)+1),.006,.038);
 for(let j=1;j<=13;j++){
 let k=f-step*j;if(k<=0)break;
 let mid=pos(k);
 vapor(mid.x,mid.y,(.45+j*.094)*s,.56*(1-j/14),j%3)
 }
 let sh=pos(f);sh.y+=4*f*(1-f)*lift;oval(sh.x,sh.y,s*1.15,s*.51,'#211c1c65')
 }
 let thick=heavy?Math.max(1.6,s*.46):Math.max(1.02,s*(q.kind==='auto'?.36:q.kind==='hmg'?.28:.18));
 line3([a.x,a.y],[b.x,b.y],heavy?'#672e11b0':'#92401b94',thick*2.4);
 line3([a.x,a.y],[b.x,b.y],q.kind==='missile'?'#ff6925':q.s?'#ff974b':'#ffe264',thick*1.48);
 let lead=pos(f*.42+Math.max(0,f-tail)*.58);
 line3([lead.x,lead.y],[b.x,b.y],'#fffcd5',thick);
 puff(b.x,b.y,thick*(heavy?3.9:3.1),'#ffbd30',.77);
 disk(c,b.x,b.y,thick*.84,'#ffffe8')
 }else if(inSight(q.b)&&(close||heavy||i%2===0))burstAt(to.x,to.y,t-duration,s,q,i,heavy||q.destroyed&&i===0)
 }
 }
}
