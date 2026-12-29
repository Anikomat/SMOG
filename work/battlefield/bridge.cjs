// Deck raster at 8 pixels/source unit, matching the buildings rather than
// stretching an ordinary 128 px cell over the full river.
const sharp=require('sharp'),path=require('path');
const N=512,buf=Buffer.alloc(N*N*4*4);
const {round,abs,sin,cos,min,max,ceil,hypot,floor}=Math;
const clamp=v=>max(0,min(255,v));
let offset=0,stage=0,seed;
const rnd=()=>((seed=Math.imul(1664525,seed)+1013904223|0)>>>0)/4294967296;
function rgb(x,y,c,v=0,alpha=255){
 x=round(x);y=round(y);if(x<1||x>=511||y<1||y>=511)return;
 let i=offset+4*(y*N+x);
 buf[i]=clamp((c>>16)+v);buf[i+1]=clamp((c>>8&255)+v);buf[i+2]=clamp((c&255)+v);buf[i+3]=alpha
}
function line(x,y,u,v,c,w=1,alpha=255){
 const l=max(1,ceil(max(abs(u-x),abs(v-y))));
 for(let j=0;j<=l;j++)for(let k=0;k<w;k++)rgb(x+(u-x)*j/l,y+(v-y)*j/l+k,c,0,alpha)
}
function noise(x,y){
 let n=Math.imul(floor(x),2171967)^Math.imul(floor(y),15377);
 n=Math.imul(n^(n>>>13),3393671);
 return ((n^(n>>>15))>>>0)/4294967296
}
const X=256,Y=376,end=203;
const fall=a=>stage===3?max(0,102-abs(a))**1.43*.064:0;
function p(a,b,h=0){return [X+a-b,Y+(a+b)*.5-h+fall(a)]}
const rail=(a,b,h,u,v,z,c,w=1,opacity=255)=>line(...p(a,b,h),...p(u,v,z),c,w,opacity);
const gap=(a,b)=>stage==3&&abs(a)<66+12*sin(b*.11)+noise(a/5,b*.5)*7;
function post(a,b,h,z,c,w,light){
 let [x,y]=p(a,b,h);
 for(let k=0;k<z;k++)for(let j=-w;j<=w;j++)rgb(x+j,y-k,c,(j<0?14:-17)+(light&&k>z-3?43:0));
}
function pier(a){
 // Cast shadow and broken reflection at the base of a concrete pier.
 let [x,y]=p(a,19,-24);
 for(let j=0;j<24;j++){
  const u=x+rnd()*36-9,v=y+4+rnd()*9;line(u,v,u+3+rnd()*20,v,j%3?0x253432:0xb9cbcd,1,j%3?110:168)
 }
 for(let i=0;i<17;i++)rail(a-11,25,-20+i,a+11,25,-20+i,0x625d56,1);
 for(let j=-21;j<=20;j++)for(let k=0;k<48;k++){
  const s=-14+j*1.35;
  const [u,v]=p(a+(j<0?-7:7),s,-k*.49);
  rgb(u,v,0x5a554c,(j<0?11:-19)+rnd()*13)
 }
 for(let i=0;i<=30;i++){
  rail(a-9,28,-i,a+9,28,-i,i<25?0x8d806b:0x4a4941,1);
  rail(a+9,28,-i,a+9,16,-i,i<25?0x5c564b:0x343937,1)
 }
 for(let i=0;i<3;i++)rail(a-14,31,-14-i,a+14,31,-14-i,i===0?0xb2a588:0x5f5a4d,2)
}
function railing(b){
 for(let a=-192;a<192;a+=8){
  if(gap(a+3,b))continue;
  let bent=stage>=2&&abs(a)<95?max(0,88-abs(a))*.12:0;
  if(stage===2&&abs(a+17)<21&&b>0)continue;
  if(!(a%16)){
   post(a,b,-1,12-bent,0x41463e,2,true);
   if(!(a%48)){
    post(a,b,5-bent,6,0xb0a689,2,true);
    rail(a-1,b,8-bent,a+2,b,8-bent,0xc98723,2)
   }
  }
  for(let z of [6,11]){
   rail(a,b,z-bent,a+8,b,z-bent,0x332f29,2);
   rail(a,b,z+1-bent,a+8,b,z+1-bent,z===6?0x9d9680:0xe0d5ae)
  }
 }
}
for(stage=0;stage<4;stage++){
 offset=4*N*N*stage;seed=136417+stage;
 // A shadow on the water, fading into the banks.
 for(let a=-180;a<185;a++)if(!gap(a,20))for(let b=-10;b<=39;b++){
  rgb(...p(a+22,b,-16),0x121f22,0,round(66*min(1,(185-abs(a))/20)))
 }
 for(let a of [-109,-3,109])if(stage!==3||a!==-3)pier(a);
 if(stage===3){
  for(let j=0;j<108;j++){
   let x=178+rnd()*169,y=Y+(x-X)*.5+(rnd()-.4)*46;
   line(x,y,x+rnd()*14,y,j%6?0x83b3bc:0xc0d9cc,1,85+rnd()*113)
  }
  for(let j=0;j<22;j++){
   let a=(j%2?1:-1)*(24+rnd()*62),b=(rnd()-.5)*42;
   let x=X+a-b,y=Y+(a+b)*.5+11;
   line(x,y,x+rnd()*12,y-1-rnd()*7,0x514f47,j%3?2:5);
   line(x-3,y+2,x+rnd()*11,y+2,0xdfd2b1,1,150)
  }
 }
 railing(-33);
 for(let a=-end;a<end;a++){
  if(gap(a,32))continue;
  const [x,y]=p(a,32);
  for(let j=1;j<=12;j++){
   let tint=j<4?0x928573:j<6||j>10?0x4e4e42:0x3c3c39;
   if(j==1)tint=0xb1a78e;if(j==10)tint=0x777265;
   if(abs(a)%24<2&&j>3)tint=0x66655c;
   rgb(x,y+j,tint,rnd()*10-6);
  }
 }
 // Inverse scan conversion keeps the diagonal carriageway free of holes.
 for(let x=13;x<N-13;x++)for(let y=242;y<510;y++){
  const u=x-X,v=y-Y;
  let a=v+u*.5,b=v-u*.5;
  for(let j=0;j<3;j++){a=v+u*.5-fall(a);b=a-u}
  if(abs(a)>end||abs(b)>33||gap(a,b))continue;
  const edge=abs(b),joint=abs(a)%64,grain=noise(x,y),crack=noise(x*.3,y*.3);
  let c=edge<23?0x46464b:edge<25?0x2c3034:edge<30?0x918677:0xb1a384;
  let tint=grain*15-6+crack*6-3;
  if(edge<1.34&&(a+244)%38<20)c=0xe1be57;
  if(edge>19.5&&edge<20.7)c=0xd7ceaa;
  if(edge>8&&edge<14)tint-=5;
  if(edge>25&&(a+224)%13<1)tint-=28;
  if(joint<.9&&edge<29)tint-=38;
  if(abs(a)>191&&edge>24)tint-=25;
  if(edge>29&&abs(a)>173)c=(floor((a+b+248)/4)%2?0xebbc46:0x2e2c26);
  if(stage>0){
   let d=hypot(a+23,b-3)+grain*8+crack*5;
   if(d<27)c=0x272424;
   if(d<14)c=0x181817;
   if(d<32)tint+=15*crack-4;
   if(d<8||stage>=2&&hypot(a-22,b+14)+grain*8<22)tint-=21;
   if(stage>=2&&abs(a)<79&&abs(b)<32){
    tint-=abs(a)<48?31:14;
    if(abs(16*sin(a*.14+1.3)-b+crack*6)<1.4)c=0x161515
   }
  }
  rgb(x,y,c,tint)
 }
 railing(32);
 if(stage>0){
  for(let i=0;i<56*stage;i++){
   const a=(rnd()-.5)*188,b=(rnd()-.5)*56;
   if(gap(a,b))continue;
   const [x,y]=p(a,b);line(x,y,x+1+rnd()*4,y+1,0x23211d,2);
   line(x,y-1,x+2,y, i%2?0x827767:0xad9880)
  }
 }
 if(stage===3){
  for(let j=0;j<105;j++){
   const side=j%2?-1:1,b=66+rnd()*24,d=(rnd()-.5)*56;
   let [x,y]=p(b*side,d);
   const l=(7+rnd()*26)*-side;
   line(x,y,x+l,y+l*.5+rnd()*12,j%4?0x453a32:0x967b5b,j%5===0?3:1)
  }
 }
}
sharp(buf,{raw:{width:N,height:N*4,channels:4}}).png().toFile(path.resolve(__dirname,'../../godot/assets/lod/bridge.png'))
