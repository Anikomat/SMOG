// Original pixel sprites. No extracted game data or vector drawing API.
// Every cell is 128x128, with its terrain contact at (64,94). The second
// atlas records surface orientation, snow retention and intact window glass.
const fs=require('fs'),path=require('path'),sharp=require('sharp');
const dir=path.resolve(__dirname,'../../godot/assets/lod');
const C=128,cols=16,rows=17,count=68,W=C*cols,H=C*rows;
const diffuse=Buffer.alloc(W*H*4),normal=Buffer.alloc(W*H*4),footprint=Buffer.alloc(W*H*4);
const {sin,cos,PI,floor,round,hypot,min,max,abs,sqrt}=Math;
const clamp=(v,a=0,b=255)=>min(b,max(a,v)),TAU=2*PI;
let seed,ox,oy;
const rnd=()=>((seed=Math.imul(1664525,seed)+1013904223|0)>>>0)/4294967296;
const random=(lo,hi)=>lo+(hi-lo)*rnd();
const n=(x,y,k=0)=>{
 let q=Math.imul(floor(x),3841973)^Math.imul(floor(y),19345621)^Math.imul(k,90147);
 q=Math.imul(q^(q>>>13),4321687);return ((q^(q>>>17))>>>0)/4294967296
};
const palette=s=>s.split(' ').map(t=>parseInt(t,16));
const pick=a=>a[floor(rnd()*a.length)];
function shade(c,f){return clamp((c>>16)+f)<<16|clamp((c>>8&255)+f)<<8|clamp((c&255)+f)}
function set(x,y,c,nx=0,ny=0,snow=0,a=255,layer=diffuse){
 x=round(x);y=round(y);if(x<1||y<1||x>C-1||y>C-1||c<0)return;
 let i=((x+ox)+(y+oy)*W)*4;
 layer[i]=c>>16;layer[i+1]=(c>>8)&255;layer[i+2]=c&255;layer[i+3]=a;
 if(layer!==diffuse)return;
 normal[i]=clamp(128+nx);normal[i+1]=clamp(128+ny);normal[i+2]=snow;normal[i+3]=255
}
function line(x,y,a,b,c,r=1,snow=0){
 const l=Math.max(1,Math.ceil(Math.max(abs(a-x),abs(b-y))));
 for(let i=0;i<=l;i++)for(let j=0;j<r;j++)set(x+(a-x)*i/l+j,y+(b-y)*i/l,c,-15,20,snow)
}
function rect(x,y,w,h,c,snow=0){
 for(let i=0;i<w;i++)for(let j=0;j<h;j++)set(x+i,y+j,c,0,0,snow)
}
function ellipse(x,y,w,h,f){
 const a=floor(x-w),b=floor(y-h);
 for(let v=b;v<=y+h;v++)for(let u=a;u<=x+w;u++){
  const s=(u-x)/w,t=(v-y)/h,d=s*s+t*t;
  if(d<=1)f(u,v,s,t,d)
 }
}
function ao(a,b,power=1){
 ellipse(64,94,a,b,(x,y,u,v,d)=>{
  const f=power*(1.-d)*(.94+n(x,y)*.12);
  set(x,y,0x19180f,0,0,0,clamp(f*245),footprint)
 })
}
function face(x,y,u,v,q,r,paint){
 const det=u*r-v*q;
 for(let Y=floor(y+min(0,v)+min(0,r));Y<=y+max(0,v)+max(0,r);Y++)
 for(let X=floor(x+min(0,u)+min(0,q));X<=x+max(0,u)+max(0,q);X++){
  const a=((X-x)*r-(Y-y)*q)/det,b=((Y-y)*u-(X-x)*v)/det;
  if(a>-.0001&&a<1.0001&&b>-.0001&&b<1.0001)paint(X,Y,a,b);
 }
}
function plank(x,y,w,d,h,c,top=16){
 face(x-w,y-w*.5,w,w*.5,0,-h,(u,v,a,b)=>set(u,v,shade(c,b<.12?-26:0),0,105,10));
 face(x,y,d,-d*.5,0,-h,(u,v,a,b)=>set(u,v,shade(c,b<.12?-56:-30),106,0,4));
 face(x,y-h,-w,-w*.5,d,-d*.5,(u,v)=>set(u,v,shade(c,top),0,0,164))
}
const treeSets=['112e2e 173d31 1b502e 2e6234 4d773d 749145 99ab55','10282a 15332c 1a472f 235e3f 397353 628458 8faa6e','142b2b 223f39 28584c 346b59 457a66 639879 9aa97b','25301b 323e1e 4a5626 647132 85923e a7ab45 cac057','1a311f 264622 365722 4b6e27 698638 8ba744 b0ba55','1b3826 234e2d 346937 4a783b 709c48 8eb956 c5d976','372b17 57421c 765727 956626 b27f33 c99842 e3bc64'].map(palette);
function tree(id,s){
 seed=id*713+421;
 const fir=id<12,pop=id>=12&&id<17,birch=id>=17&&id<21;
 let pal=treeSets[fir?id%3:3+(id%3)];
 if(id===26||id===15)pal=treeSets[6];
 const h=78+(id%3)*2,width=fir?16+(id%4)*1.55:(pop?12.2:birch?19.6:25);
 const lean=random(-4,4),base=94;
 ao(width*.86,5+width*.23,s===3?.52:1);
 const trunk=birch?0xb7b094:0x5c432f;
 const bark=(x,y,u,v,r)=>{
  line(x-1,y,u-1,v,0x24201b,r+2);line(x,y,u,v,trunk,r);
  line(x,y-1,u,v,shade(trunk,38),1);
  if(birch)for(let t=.02;t<.98;t+=.13)set(x+(u-x)*t,y+(v-y)*t,0x403d32);
 };
 const broken=s===2||s===3;
 const stump=s===3?8:s===2?31+(id%6):h-4;
 bark(63,base,63+lean*stump/h,base-stump,3);
 for(const k of [-1,1])line(64,90,64+k*6,94+random(-1,2),0x493420,2);
 if(broken){
  const dx=id%2?1:-1;
  const tip=base-stump;
  for(let k=0;k<5;k++)line(62+lean*stump/h+k,tip+3,62+lean*stump/h+k,tip-random(0,6),k%2?0x9e784a:0xd6af71);
  for(let j=0;j<3;j++)line(65,base-8-j*7,65-dx*(7+j*2),base-14-j*7,0x493829,1);
  if(s===3){
   const x=64+dx*(31+id%10),y=94+(id%7-3)*3;
   bark(66,94,x,y,3);
   for(let j=0;j<18;j++){
    const a=random(.28,.98),u=65+(x-65)*a,v=94+(y-94)*a,k=j%2?1:-1;
    line(u,v,u+7*dx,v+k*random(3,9),0x443421);
    for(let z=0;z<9;z++)set(u+random(-2,9)*dx,v+k*random(2,9),pick([0x434221,0x646034,0x333923,0x44382a]),0,0,120)
   }
  }
  for(let i=0;i<105;i++){
   const x=64+random(-20,20),y=94+random(-7,7);
   line(x,y,x+random(-2,2),y-1,pick([0x836039,0xb58851,0x5b4329,0x3b3424]),1,84)
  }
  return
 }
 const bud=(x,y,w,l,light)=>{
  const a=floor(rnd()*1000);
  ellipse(x,y,w,l,(X,Y,u,v,d)=>{
   const speck=n(X,Y,a),patch=n(X/3,Y/2,a);
   if(d>.6+speck*.41+patch*.12||s===1&&speck<.077)return;
   const f=light-u*.61-v*1.78+(patch-.5)*1.6+(speck-.5)*1.7;
   const snow=clamp(76-v*129+(patch-.5)*96,0,217);
   set(X,Y,pal[clamp(round(f),0,6)],u*61+v*33,v*68-u*46,snow)
  })
 };
 if(fir){
  // Build downward sweeping tiers from the trunk outward.
  for(let i=0;i<14;i++){
   const t=i/13,x=64+lean*(.16+t*.84),y=base-16-(h-22)*t;
   const radius=width*(1-.87*t)*(i%3===0?.84:1.);
   for(let j=0;j<11;j++){
    const a=(j/11+.023*i)*TAU,dx=cos(a)*radius,dy=3+sin(a)*radius*.245;
    if(s===1&&j%5===0&&i>7)continue;
    line(x,y-6,x+dx,y+dy,pal[0],1);
    for(let z=.21;z<1.05;z+=.23)bud(x+dx*z,y-5+(dy+5)*z,3.8-z*1.55,3.7-z*.9,1.9+t*1.2-z*.23-dx*.036)
   }
  }
  line(64+lean,base-h+5,64+lean,base-h-2,pal[5],1,190)
 }else{
  const groups=[];
  for(let j=0;j<28;j++){
   const a=(.38*j+.13)*TAU,t=(j+.5)/28;
   const dx=cos(a)*width*sqrt(1-(t*2-1)**2)*random(.56,1.04);
   const y=base-(pop?21:31)-t*(pop?49:40)+sin(a)*3;
   const x=64+dx+lean*t;
   line(64+lean*t*.6,y+16,x,y,trunk,2);
   line(64+lean*t*.6,y+17,x,y+1,0x35261b,1);
   groups.push({x,y,a,dx,t})
  }
  for(const {x,y,t,dx} of groups){
   if(s===1&&t>.29&&t<.7&&dx>0)continue;
   const rad=pop?5:birch?7:9;
   bud(x,y,rad+2,rad,2+t*.93-dx*.051);
   for(let z=0;z<5;z++)bud(x+random(-rad*.81,rad*.81),y+random(-rad*.8,rad*.5),rad*.58,rad*.55,2.42+t*1.3-dx*.044)
  }
 }
 if(s===1)for(let j=0;j<8;j++)line(64,base-h*.45,64+random(3,width*.88),base-h*.45+random(-9,10),pick([0x3a271a,0x745238]),1);
}

const masonry=palette('605548 725f4d 83684f a17b61 9a8a78 bd9467 d2b795 51443b 564f47 353331 686257');
function rubble(cx,cy,rx,ry,amount,k){
 let dust=palette('403732 413733 5c4e44 69594c 897667 9e8a6f');
 ellipse(cx,cy,rx,ry,(x,y,u,v,d)=>{
  if(n(x,y,k)>.89-d*.5)return;
  set(x,y,dust[floor(n(x/2,y,k)*5)],0,0,64,clamp(255*(1.45-d)))
 });
 for(let i=0;i<amount;i++){
  let a=rnd()*TAU,l=rnd()**.73,x=cx+cos(a)*rx*l,y=cy+sin(a)*ry*l;
  let w=1+rnd()*4,h=1+rnd()*2,c=pick(masonry);
  if(i%6===0){w*=2.1;h*=1.2;c=i%12===0?0x433932:0x835040}
  line(x,y+1,x+w,y+h+1,shade(c,-49),2);
  line(x,y,x+w,y+h,c,1);
  if(w>3)line(x,y-1,x+w*.68,y+h*.68-1,shade(c,35),1,146)
 }
}
function building(id,s){
 seed=8473*id+991;
 const type=floor(id/3),v=id%3,industrial=type>=6,cabin=type===0,store=type===2,barn=type===4;
 const W=48,D=34,X=64-7,Y=94-(W+D)*.25;
 const eave=industrial?44:31+(v===1&&!barn?5:0),peak=13;
 const lx=X-D,baseY=Y+D*.5,fx=X+W-D,fy=Y+(D+W)*.5;
 const brick=[0xb0895f,0xe1c696,0xd4cbb5,0xb2b09b,0xa65132,0xba986f,0xb39c7e,0x9d644b,0xc0b69d][type];
 const roof=[0x493f34,0xac4932,0x8f382a,0x4a6173,0x55616a,0x714335,0x646867,0x695742,0x70655f][type];
 const hull=shade(brick,[2,-8,7][v]);
 const punch=(x,y,k,rx,ry)=>((x-rx)/1.18)**2+((y-ry)*1.17)**2+n(x/3,y/2,k)*42+n(x,y,k)*17;
 const gap=(x,y)=>s===1&&punch(x,y,id,48+v*11,fy-eave-13)<171;
 ao(55,29,s>1?.84:1.22);
 // Interior and rear walls stay visible through the broken facade.
 face(X,Y,W,W*.5,-D,D*.5,(x,y)=>set(x,y,shade(0x41382f,n(x,y)*26-14),0,0,110));
 if(s>=2){
  const collapse=s===3;
  for(const sign of [-1,1]){
   const w=sign===1?W:D;
   face(X,Y,sign*w,.5*w,0,-eave,(x,y,a,b)=>{
    const h=(collapse?.06:.24)+(1-a)*(.09+.32*(s===2))+.13*n(x/4,11,id);
    if(b>h)return;
    const c=b>h-.04?0xa7987d:shade(0x493c33,n(x,y)*23-(y%4<1?13:0));
    set(x,y,c,0,0,b>h-.04?120:12)
   })
  }
  rubble(64,95,38,16,133,id);
  for(let k=0;k<8;k++){
   const x=random(45,87),y=random(85,100),a=(rnd()-.5)*35,b=random(-12,11);
   line(x,y,x+a,y+b,0x27211e,3);
   line(x,y-2,x+a,y+b-2,k%2?0x77583c:0x534233,1,86)
  }
 }
 // Alternating masonry courses, timber cladding, eaves and grounded walls.
 for(const left of [true,false]){
  const w=left?W:D,h=eave;const x0=left?lx:fx,y0=left?baseY:fy;
  const step=(left?1:-1)*.5;
  const relief=(u)=>.44+.15*sin(u*.24+id)+.17*n(u*.18,0,id)+.06*n(u,3,id);
  face(x0,y0,w,w*step,0,-h,(x,y,a,b)=>{
   let u=round(a*w),z=round(b*h);
   const health=s===0?1.02:s===1?(gap(x,y)?.38:1.02):s===2?
    (left?relief(u)*.96+(a<.18?.26:0):relief(u)*.72+(a>.76?.38:0)):.04+relief(u)*.15+(a<.11?.1:0);
   if(b>health)return;
   let c=shade(hull,left?0:-50),snow=7;
   const hue=(n(x,y,id)-.5)*12+(n(u>>2,z/2,id)-.5)*7;
   if(cabin||barn){
    const t=cabin?z%4:u%4;c=shade(c,t===3?-29:t===0?18:0)
   }else{
    const joint=(u+floor(z/3)%2*4)%8;
    const seam=z%3===0||joint===0;
    c=shade(c,seam?(type===7?17:-9):0);
   }
   if(z<=3)c=left?0x716759:0x4c423b;
   if(b>.89)c=shade(c,-25);
   if(u<=1||u>=w-2)c=shade(c,z%4===0?-34:16);
   const door=left&&abs(u-w/2)<(barn||industrial?10:4)&&z<(barn||industrial?21:15);
   if(door){
    c=industrial?0x535959:(barn?0x7e3423:0x5b3723);
    if(z<2||u===24)c=0x2d2621;
    else if(industrial&&z%4===0)c=0x333a3c;
    else if(barn&&abs(abs(u-24)-abs(z-10))<.91)c=0xe1cdb2;
    else if(z===7&&u===27)c=0xe7ca85
   }else{
    const spacing=industrial?10:(barn?14:12),tier=industrial?12:14;
    const U=((u+1+(left?0:1))%spacing),Z=(z-5+tier)%tier;
    const cut=U>1&&U<(industrial?9:10)&&Z<=8&&z>3&&z<h-4&&u>2&&u<w-3;
    if(cut&&(!barn||z>22)){
     if(U===2||U===(industrial?8:9)||Z===8){c=left?0x6b5140:0x413632}
     else if(Z===0){c=left?0xf2e1bc:0xafa18a;snow=157}
     else if(U===5||Z===5)c=left?(industrial?0x938971:0xe2d0a6):0x796d58;
     else{
      c=Z<3?(left?0x677f81:0x4b5960):left?0x314551:0x252e33;
      if(U<5&&Z>5)c=left?0x849ba1:0x65777d;
      if(s>0&&(s===2||n((u+2)/spacing,z/tier,id)>.65)&&n(x,y,44)>.17)c=0x1b1d1f;
      else if(s===0&&n((u+2)/spacing,(z+1)/tier,id)>.66)snow=253;
     }
    }
   }
   if(store&&left&&z>=18&&z<23){
    c=z==18?0x47271e:(floor(u/3)%2===0?0xffe2b4:0x933224);snow=z>20?130:0
   }
   if(s===1&&punch(x,y,id,fx-17,fy-15)<77){c=n(x,y)>.59?0x655347:0x342d28;snow=0}
   if(s>=2){
    c=shade(c,-39);
    if(b>health-.075)c=0x513b30;
    if(b>health-.038){c=n(x/2,y,id)>.5?0xb39873:0x8b7663;snow=144}
   }
   set(x,y,shade(c,hue),left?4:99,left?96:0,snow)
  });
 }
 if(s<2&&!industrial){
  face(fx,fy-eave,D,-D*.5,0,-peak,(x,y,a,b)=>{
   if(b>1-abs(a*2-1))return;
   const c=abs(a-.5)<.084&&b>.17&&b<.56?0x252a28:shade(brick,-59+(x%3===0?-18:0));
   set(x,y,c,96,0,6)
  });
  for(let j=0;j<2;j++){
   const back=!j;const Z=(u)=>back?u*peak:peak*(1.-u);
   const startY=Y+j*D*.25-eave-Z(0),startX=X-j*D*.5;
   face(startX-2,startY-1,W+4,(W+4)*.5,-D*.5,D*.25+Z(0)-Z(1),(x,y,a,b)=>{
    let u=round(a*(W+4)),v=round(b*24);
    const seam=v%4===0||((u+floor(v/4)*2)%5===0&&!barn);
    let c=shade(roof,(back?38:-4)+((u%5===0&&barn)?-35:seam?-20:v%4===1?16:0));
    if(v===24)c=back?shade(roof,66):0x422b23;
    if(gap(x,y)){
     c=u%8===0?0xa28059:(v%12==0?0x6b4832:0x241f1f);set(x,y,c);return
    }
    if(s===1&&punch(x,y,id,48+(id%3)*11,fy-eave-13)<230)c=shade(c,-53);
    set(x,y,shade(c,n(x,y,id)*11-5),-7,back?-81:81,188)
   })
  }
  if(!barn&&s===0){
   plank(76,fy-eave-12,4,5,15,0x865842);
   plank(76,fy-eave-25,5,6,3,0x534336,51)
  }
 }else if(industrial&&s<2){
  face(X,Y-eave,W,W*.5,-D,D*.5,(x,y,a,b)=>{
   const u=floor(a*W),v=floor(b*D);
   let c=shade(roof,(u%7===0?-12:0)+(v%8===0?-8:0)+n(x,y,id)*13);
   if(a<.04||a>.96||b<.06||b>.94)c=0xd0b89b;
   if(gap(x,y))c=n(x,y)>.82?0x624733:0x272424;
   set(x,y,c,0,0,gap(x,y)?0:202)
  });
  for(let i=0;i<3;i++){
   const x=X+13+10*i,y=Y-eave+18+5*i;
   plank(x,y,6,13,2,0x526873,40);line(x-3,y-3,x+9,y-9,0xc3d2cd,1,184)
  }
  if(type===8){
   const x=X+7,y=Y-eave+8;
   for(let h=0;h<30;h++)for(let j=-3;j<=3;j++)set(x+j,y-h,shade((h%10)<5?0xb8462a:0xe1cfaa,-12*j),j*29,50);
   rect(x-4,y-30,9,2,0x393330,148)
  }else if(type===7){plank(40,51,6,5,10,0x79593c)}
 }else{
  rubble(64,99,47,19,s===2?99:308,id);
  if(s===2)for(let j=0;j<4;j++){
   const x=lx+random(1,10),y=baseY+random(0,5)-eave+5;
   line(x,y,x+23,y+24,0x3b302d,3);line(x,y-1,x+23,y+23,0x967455,1,116)
  }
  for(let j=0;j<15;j++){
   const x=random(29,95),y=random(92,111);
   line(x,y,x+random(-6,10),y-random(2,8),pick([0x3d322a,0x2d2b28,0x936550]),2)
  }
 }
}

function service(id,s){
 seed=1547+id*19;ao(33,13,.83);
 if(s===3){rubble(64,94,26,11,76,id);return}
 const clang=s>0?0x696050:0xad9f83;
 if(id<2){
  const high=id===1,h=(high?65:47)*(s===2?.48:1);
  for(let i=-20;i<=20;i++){
   const side=sqrt(1-(i/20)**2);
   for(let j=0;j<h;j++){
    const panel=(j%12===0?-29:0)+(i%6===0?-7:0);
    let c=shade(clang,panel-i*2.75-33*(1-side));
    if(j>h*.61&&j<h*.75)c=shade(high?0x436477:0x984730,-i*2.);
    if(s&&hypot(i-6,j-h*.46)<8+n(i,j)*3)c=0x35322f;
    set(64+i,93+side*8-j,c,(i+13)*3,(13-i)*3,3)
   }
  }
  ellipse(64,93-h,20,8,(x,y,u,v,d)=>set(x,y,s===2?d>.7?0x716251:0x3f3632:shade(clang,d<.8?21:-15),u*26,v*26,156));
  if(s<2)plank(64,94-h,4,4,6,0x665f50);
  for(const i of [49,54])line(i,97,i,96-h,0x2c312f,1);
  for(let j=0;j<h;j+=4)line(49,97-j,54,98-j,0x5b5647,1,83)
 }else if(id===2){
  for(let j=0;j<9;j++){
   const x=48+(j%3)*11,y=94-floor(j/3)*10;
   plank(x,y,11,18,9,s===0?0xb38839:0x84683c);
   line(x-7,y-4,x-7,y-12,0x614926,1)
  }
 }else if(id===3){
  plank(66,105,28,20,24,0x948069);
  plank(66,81,30,22,3,0x393a35);
  for(const x of [45,52])rect(x,80+(x-45)*.5,4,7,0x293633);
  rect(59,89,5,13,0x50301b);
  if(s>=1)rubble(73,97,13,8,17,id)
 }else if(id===4){
  for(let i=0;i<=6;i++){
   if(s===2&&(i===2||i===3))continue;
   let x=33+i*10,y=79+i*5;plank(x,y,11,3,12,s===0?0xb0a790:0x897661);
   if(!(i%3))plank(x,y,4,5,15,0x827565)
  }
 }else{
  const top=s===2?46:20,X=s===2?88:64;
  line(62,94,X-2,top,0x37291e,4);line(62,93,X-2,top,0x947959,1);
  for(let i=0;i<2;i++){
   const Y=top+6+i*9;
   line(X-17,Y+6,X+14,Y-6,0x2d2923,2);
   line(X-17,Y+5,X+14,Y-7,0x816848,2,108);
   for(let j=-1;j<=1;j+=2){
    rect(X+13*j-1,Y-5*j-4,3,4,0x324d47);
    rect(X+13*j-1,Y-5*j-4,2,1,0xd0d5be,132)
   }
  }
 }
}
function outcrop(id,s){
 seed=6381+id*953;
 ao(43,16);
 if(s>=3){rubble(64,94,40,15,81,id);return}
 for(let i=0;i<10;i++){
  const X=64+random(-22,22),Y=92+i*1.3,Z=(i<4?random(20,43):random(6,23))*(1.-s*.26);
  const w=Z*.64+7;
  ellipse(X,Y-.4*Z,w,.67*Z,(x,y,u,v,d)=>{
   const m=n(x>>2,y>>2,id);
   if(d>.87+.14*m)return;
   let face=v<-.41+.26*u?0:u+v*.3>-.03?1:2;
   const a=(n(x,y,id)-.5)*17+(m-.5)*15;
   const seam=abs(sin(.19*(x-y*.6)+.26*m));
   const c=shade([0xb7ac90,0x625b4e,0x867c66][face],a-(seam<.2?25:0));
   set(x,y,c,face==1?85:-22,face==2?88:0,face==0?196:25)
  })
 }
}
function bridge(s){
 seed=231;
 const B=94;
 face(24,B-30,96,48,-16,8,(x,y,a,b)=>{
  if(s===3&&a>.34+.03*n(x,y)&&a<.67-.05*n(x,y))return;
  let c=(b<.12||b>.88)?0xb9b7a8:(abs(b-.5)<.04&&floor(a*24)%2===0?0xe9d48c:0x53545b);
  if(b<.02||b>.98)c=0x39302c;
  if(s>0&&hypot(x-61,y-94)<s*6+n(x,y)*5)c=n(x,y)<.35?0x382d25:0x735945;
  set(x,y,shade(c,n(x,y)*12-6),0,0,93)
 });
 for(let i=0;i<12;i++){
  const x=8+i*8,y=B-22+i*4;
  if(s===3&&i>=4&&i<=7)continue;
  line(x,y+1,x+8,y+5,0x332f2a,1);
  line(x,y+2,x+8,y+6,0x5f5749,1);
  if(i%3===0)rect(x-1,y+2,4,6,0x48403c);
  for(const edge of [0,1]){
   let a=x+16*edge,b=y-edge*8;
   line(a,b-2,a+8,b+2,0x3c372e);line(a,b-3,a+8,b+1,0xd4c69e,1,176);
   rect(a,b-4,2,4,0x796544);rect(a,b-4,2,2,i%2?0xe6a735:0xf5dcb4,117)
  }
 }
 if(s===3){
  for(let j=0;j<32;j++){
   let x=64+random(-18,18),y=94+.5*(x-64)+random(-2,7);
   line(x,y,x+random(2,6),y,pick([0x8ca8ab,0x594e3c,0x43585b,0xd7dfdb]))
  }
 }
}
async function output(){
 for(let stage=0;stage<4;stage++)for(let j=0;j<count;j++){
  const index=j+stage*count;ox=index%cols*C;oy=floor(index/cols)*C;
  if(j<28)tree(j,stage);
  else if(j<55)building(j-28,stage);
  else if(j===55)bridge(stage);
  else if(j<62)service(j-56,stage);
  else outcrop(j-62,stage)
 }
 const files={objects:diffuse,object_surface:normal,contact:footprint};
 for(const [name,buf] of Object.entries(files)){
  await sharp(buf,{raw:{width:W,height:H,channels:4}}).png().toFile(path.join(dir,name+'.png'));
 }
 // A development-only contact sheet assembled directly from the sprite data.
 const keys=[2,15,21,29,32,35,40,45,47,51,53,55,56,57,61,62],w=keys.length*96,h=4*116;
 const sheet=Buffer.alloc(w*h*3);
 for(let j=0;j<keys.length;j++)for(let s=0;s<4;s++)for(let x=0;x<96;x++)for(let y=0;y<116;y++){
  const i=keys[j]+s*count,p=(i%cols*C+x+16+(floor(i/cols)*C+y+5)*W)*4,o=(j*96+x+(s*116+y)*w)*3;
  const a=diffuse[p+3]/255;
  for(let k=0;k<3;k++)sheet[o+k]=diffuse[p+k]*a+([116,133,77][k]-(s%2)*8)*(1-a)
 }
 await sharp(sheet,{raw:{width:w,height:h,channels:3}}).png().toFile(path.join(__dirname,'sheet.png'));
}
output().catch(e=>{console.error(e);process.exitCode=1})
