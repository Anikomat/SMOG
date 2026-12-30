'use strict'
// Native SMOG ground brushes. Three linear channels, no photos or imported art.
// R is a signed light deviation, G a warm/cool pigment, B a wear field.
// Each layer is a torus. Strokes crossing an edge continue at the opposite edge.
const fs=require('node:fs'),path=require('node:path'),sharp=require('sharp')
const N=1024,M=N-1,COUNT=N*N,TAU=2*Math.PI
const root=path.resolve(__dirname,'../../godot/assets/lod')
const names=['slab','asphalt','grit','meadow','litter','scree','snow','water','specks']
const sat=v=>Math.max(0,Math.min(1,v)),lerp=(x,y,f)=>x+(y-x)*f
let state=0
function rnd(){state=(Math.imul(state,1664525)+1013904223)>>>0;return state/4294967296}
const r=(lo,hi)=>lerp(lo,hi,rnd()),pick=a=>a[Math.floor(rnd()*a.length)]
const at=(x,y)=>(y&M)*N+(x&M)
let light,dye,wear,cloud,chip,soil,dust,pore,noise

function broad(n,m=n){
 const tab=Float32Array.from({length:n*m},()=>rnd()-.5),out=new Float32Array(COUNT)
 for(let y=0,k=0;y<N;y++){
  const u=y*m/N,row=Math.floor(u),a=row*n,b=(row+1)%m*n,v=u-row,e=v*v*(3-2*v)
  for(let x=0;x<N;x++,k++){
   const t=x*n/N,i=Math.floor(t),j=(i+1)%n,g=t-i,f=g*g*(3-2*g)
   out[k]=lerp(lerp(tab[a+i],tab[a+j],f),lerp(tab[b+i],tab[b+j],f),e)
  }
 }
 return out
}
function base(strength,warm){
 cloud=broad(8);soil=broad(27);dust=broad(81);pore=broad(233);noise=broad(476)
 light=new Float32Array(COUNT);dye=new Float32Array(COUNT);wear=new Float32Array(COUNT);chip=new Float32Array(COUNT)
 for(let i=0;i<COUNT;i++){
  const f=rnd()-.5
  light[i]=strength*(cloud[i]*.64+soil[i]*.47+dust[i]*.44+pore[i]*.52+noise[i]*.65+f*.89)
  dye[i]=warm*(cloud[i]+soil[i]*.46+dust[i]*.36+pore[i]*.2)
  wear[i]=dust[i]*.74+pore[i]*.66+noise[i]*.68+f*.58
  chip[i]=.5+dust[i]*.44+pore[i]*.42+noise[i]*.32+f*.3
 }
}
// World XY. Vector (1,-1) runs across the screen. Lift marks along (-1,-1).
function dab(cx,cy,a,b,value,tint=0,blur=.5,angle=0,ragged=0){
 const s=Math.sin(angle),c=Math.cos(angle)
 const w=Math.ceil((Math.abs(c)*a+Math.abs(s)*b)*(1+ragged))+1,h=Math.ceil((Math.abs(c)*b+Math.abs(s)*a)*(1+ragged))+1
 const edge=1/Math.max(.15,blur)
 for(let y=Math.floor(cy)-h;y<=Math.floor(cy)+h;y++){
  const v=y-cy
  for(let x=Math.floor(cx)-w;x<=Math.floor(cx)+w;x++){
   const u=x-cx,f=(c*u+s*v)/a,g=(c*v-s*u)/b,k=at(x,y)
   const mask=sat((1-f*f-g*g+(chip[k]-.5)*ragged)*edge)
   light[k]+=mask*value;dye[k]+=mask*tint
  }
 }
}
function stroke(x,y,u,v,diameter,value,tint=0,chips=0,opacity=0){
 const dx=u-x,dy=v-y,inv=1/Math.max(.001,dx*dx+dy*dy),r=diameter*.5+.55
 const minx=Math.floor(Math.min(x,u)-r),maxx=Math.ceil(Math.max(x,u)+r)
 const miny=Math.floor(Math.min(y,v)-r),maxy=Math.ceil(Math.max(y,v)+r)
 for(let j=miny;j<=maxy;j++)for(let i=minx;i<=maxx;i++){
  const ax=i-x,ay=j-y,t=sat((ax*dx+ay*dy)*inv),a=ax-t*dx,b=ay-t*dy
  const k=at(i,j),mask=sat(r-Math.sqrt(a*a+b*b))*sat(1-chips*(chip[k]-.22))
  light[k]+=mask*(value-opacity*light[k]);dye[k]+=mask*(tint-opacity*dye[k])
 }
}
function flecks(amount,range,scale=1){
 for(let j=0;j<amount;j++){
  const x=rnd()*N,y=rnd()*N,k=at(x,y)
  const w=scale*r(.51,1.15+chip[k]),h=w*r(.48,1),c=r(-range,range)
  dab(x,y,w,h,c,c*r(-.46,.62),.46,TAU*rnd())
 }
}
function stone(x,y,a,contrast=1,round=1){
 const angle=rnd()*TAU,h=r(.49,.96)*a*round
 const v=r(-24,23)*contrast,tint=r(-20,19)
 dab(x+a*.28,y+a*.34,a*1.29,h*1.13,-28*contrast,0,.98,angle,.43)
 dab(x,y,a,h,v,tint,.29,angle,.54)
 dab(x-a*.2,y-a*.24,a*.71,h*.66,(r(16,39)-v*.3)*contrast,5,.32,angle,.6)
 if(a>2.3)stroke(x-a*.55,y-a*.13,x+a*.25,y-a*.61,1.16,22*contrast,2,.77)
}
function cracks(x,y,angle,n,weight,split=1){
 let a=angle
 for(let j=0;j<n;j++){
  a+=r(-.79,.79)+(angle-a)*.33
  const d=r(2.7,11.7),u=x+d*Math.cos(a),v=y+d*Math.sin(a)
  const fade=Math.min(1,(n-j)/4),width=weight*fade
  stroke(x,y,u,v,width+2.2,-7,4,.84)
  stroke(x-1.14,y-1.14,u-1.14,v-1.14,width*1.12,19,2,1.2)
  stroke(x,y,u,v,width,-44*fade,2,.56)
  if(rnd()<.16&&split)cracks(x,y,a+pick([1.22,-1.08]),Math.ceil(r(3,10)),weight*.56,split-1)
  if(rnd()<.15)dab(u,v,r(1.5,3.3),r(1.2,3.2),-25,7,.34,angle,1.)
  x=u;y=v
 }
}
function paving(tar){
 base(tar?22:17,tar?13:24)
 // Air holes and small pieces of exposed aggregate.
 flecks(tar?90000:50400,tar?33:27,.78)
 for(let k=0;k<COUNT;k++){
  const f=light[k],rag=sat(.1+cloud[k]*.7+dust[k]*.8)
  light[k]=f*(.82+rag*.71)+Math.min(0,pore[k]+noise[k]*.3-.21)*4
 }
 // Milling patches and branching hairline cracks.
 for(let n=0;n<(tar?16:5);n++){
  let x=rnd()*N,y=rnd()*N
  const w=r(14,80),h=r(12,57),delta=r(-13,4)
  for(let j=0;j<h;j++)for(let i=0;i<w;i++){
   const k=at(x+i,y+j),v=Math.min(i,w-i,j,h-j)+2*wear[k]
   light[k]+=(v<1.2?-20:delta)*(.72+.5*chip[k])
   dye[k]-=4
  }
 }
 for(let n=0;n<(tar?76:53);n++)cracks(rnd()*N,rnd()*N,rnd()*TAU,Math.ceil(r(5,21)),r(.66,1.74),1)
 // Spalled pits, worn margins and a few scattered stones, localized in patches.
 for(let j=0;j<(tar?95:66);j++){
  const x=rnd()*N,y=rnd()*N,s=r(3,18),t=rnd()*TAU
  dab(x,y,s*1.38,s,-10,5,.88,t,1.3)
  for(let k=0;k<r(5,24);k++){
   const a=rnd()*TAU,d=rnd()*s
   const u=x+d*Math.cos(a),v=y+d*Math.sin(a),size=r(.46,2.3)
   dab(u+.86,v+.83,size,size*.86,23,1,.44,t,.75)
   dab(u,v,size,size*.82,-36,3,.42,t,.85)
   if(k%5===0)stone(u+4,v+4,size,.86)
  }
 }
 // Faint rubber sweeps, interrupted oil stains and flattened grit.
 for(let j=0;j<(tar?3:12);j++){
  const cx=rnd()*N,cy=rnd()*N,R=r(105,335),start=rnd()*TAU,len=r(.16,.94),span=r(27,45)
  for(let n=0;n<2;n++){
   let x,y
   for(let i=0;i<40;i++){
    const a=start+len*i/40,b=R+n*span,u=cx+b*Math.cos(a),v=cy+b*Math.sin(a)
    if(i>0)stroke(x,y,u,v,4.42,-r(4,14)*Math.sin(Math.PI*i/40),-1,.9)
    x=u;y=v
   }
  }
 }
 for(let j=0;j<38;j++){
  const cx=rnd()*N,cy=rnd()*N,R=r(3,24)
  dab(cx,cy,R*2,R,-r(1,7),r(3,12),1.,2.,1.3)
  for(let i=0;i<r(4,16);i++){
   const a=rnd()*TAU,d=rnd()*R,b=r(.43,1.7+R*.16)
   dab(cx+d*Math.cos(a),cy+d*Math.sin(a),b*1.34,b,-r(5,22),-4,r(.27,.83),a,.88)
  }
 }
}
function gravel(){
 base(27,28)
 flecks(59970,28,.97)
 for(let k=0;k<COUNT;k++)light[k]+=12*cloud[k]+12*dust[k]
 for(let j=0;j<8500;j++){
  let x=rnd()*N,y=rnd()*N
  const a=at(x,y),m=sat(.6+soil[a]+dust[a])
  if(rnd()>m)continue
  stone(x,y,r(.75,1.9)+3.1*rnd()**7,.77+m*.33)
  if(rnd()<.19){
   for(let i=0;i<6;i++)stone(x+r(-8,8),y+r(-8,8),r(.65,1.98),.83)
  }
 }
 for(let i=0;i<26;i++)cracks(rnd()*N,rnd()*N,rnd()*TAU,Math.ceil(r(4,8)),.61)
}
function tuft(x,y,size,depth,straw,chance=0){
 // Clumps taper into individual hooked blades. Orient the base shadow with
 // the game's isometric camera, and keep the tips just a few texels apart.
 const s=size,v=depth
 const height=s*r(.65,1.07),lean=r(-.46,.77)
 const tint=straw?19+rnd()*11:r(-17,2)
 dab(x+.5,y+1.,s*.91,s*.32,-10*v,tint*.27,.95,-.78,.49)
 for(let j=0;j<7;j++){
  const offset=r(-.47,.47)*s,dx=x+offset,dy=y-offset
  const a=r(.27,.94)*height,b=offset*.85+lean*s*.44+r(-.27,.27)*s
  const u=dx-a+b,t=dy-a-b,w=r(.73,1.84)
  const midx=lerp(dx,u,.56)-.08*s,midy=lerp(dy,t,.56)-.08*s
  stroke(dx+.65,dy+.75,midx+.55,midy+.8,w+1.02,-22*v,-3,0,.57)
  stroke(midx+.8,midy+1,u+.9,t+.9,w+.27,-18*v,2,0,.59)
  stroke(dx,dy,midx,midy,w,r(-7,14)*v,tint*.31,0,.63)
  stroke(midx,midy,u,t,w*.86,r(13,41)*v,tint*.69,0,.72)
  if(chance>0&&j==2){
   dab(u,t,1.5,1.25,-12,12)
   dab(u-1,t-1,1.21,.98,65,chance<.4?-62:49)
  }
 }
}
function meadow(pine){
 base(pine?23:19,19)
 flecks(25500,25,.88)
 for(let i=0;i<COUNT;i++){
  const e=cloud[i]+.5*soil[i]+.32*dust[i]
  const hole=sat((e-.28)*3)
  light[i]+=14*e+8*dust[i]-hole*13
  dye[i]+=hole*18
 }
 if(pine){
  // The shaded floor is made of twigs, leaves and sparse undergrowth.
  for(let i=0;i<750;i++){
   let x=rnd()*N,y=rnd()*N,a=rnd()*TAU
   for(let j=0;j<4;j++){
    a+=r(-.53,.53)
    const b=r(3.,9.),u=x+b*Math.cos(a),v=y+b*Math.sin(a)
    stroke(x+.64,y+.84,u+.64,v+.84,2,-23,3)
    stroke(x,y,u,v,1.4,14,21)
    if(j==2)stroke(x,y,x+b*Math.cos(a+1.),y+b*Math.sin(a+1.),1.06,12,17)
    x=u;y=v
   }
  }
  for(let i=0;i<20700;i++){
   const x=rnd()*N,y=rnd()*N,s=r(1.07,3.21),t=rnd()*TAU
   dab(x+.74,y+.63,s*1.25,s*.57,-19,4,.7,t)
   dab(x,y,s,s*.5,r(-4,33),r(4,51),.47,t)
  }
  for(let j=0;j<875;j++)stone(rnd()*N,rnd()*N,r(1.,4.5),.89)
 }
 const list=[]
 for(let i=0;i<(pine?4100:11400);i++){
  const x=rnd()*N,y=rnd()*N,k=at(x,y),f=cloud[k]+soil[k]*.7
  if(f>.31&&rnd()>.32)continue
  const mult=sat(.54+soil[k]-.52*cloud[k]+dust[k]*.3)
  const size=r(1.43,2.78)+mult*r(1.,4.3)+3.*rnd()**15
  const count=1+(rnd()<.10&&mult>.47?3:0)
  for(let n=0;n<count;n++)list.push([x+r(-9,9),y+r(-9,9),size,.5+mult*.48,rnd()<.18+.24*f,rnd()<.013?rnd():0])
 }
 list.sort((a,b)=>a[0]+a[1]-b[0]-b[1])
 for(const q of list)tuft(...q)
}
function rock(){
 base(28,27)
 // Overlapping facets in banks of slate, with smaller loose chips on top.
 const clusters=[]
 for(let i=0;i<4470;i++){
  const x=N*rnd(),y=N*rnd(),k=at(x,y)
  if(cloud[k]+dust[k]*.4>.19)continue
  const s=1+14*rnd()**2
  clusters.push([x,y,s])
 }
 clusters.sort((a,b)=>a[1]+a[0]-b[1]-b[0])
 for(const [x,y,s]of clusters){
  const a=-.85+r(-.43,.39)
  dab(x+1.8,y+1.9,s*1.42,s*.87,-22,1,.65,a,.53)
  dab(x,y,s*1.25,s*.81,r(-22,17),r(-12,19),.12,a,.39)
  dab(x-1.3,y-1.6,s*1.12,s*.6,r(13,37),r(-9,11),.26,a,.65)
  stroke(x-Math.cos(a)*s,y-Math.sin(a)*s,x+Math.cos(a)*s*.41,y+Math.sin(a)*s*.41,1.45,16,6,.58)
 }
 for(let i=0;i<5000;i++)stone(rnd()*N,rnd()*N,r(.83,3.51),.84)
 for(let i=0;i<640;i++)tuft(rnd()*N,rnd()*N,r(2.,7.),.85,true)
}
function tundra(){
 base(12,12)
 const bank=broad(121,16)
 for(let i=0;i<COUNT;i++){
  const drift=bank[i]*.67+soil[i]*.44+dust[i]*.29
  light[i]+=16*drift+Math.min(0,drift+.2)*15
  dye[i]=Math.min(0,drift)*27+7*cloud[i]
 }
 // Wind-drawn crusts have a short cold lip and a soft white back.
 for(let j=0;j<1020;j++){
  const x=rnd()*N,y=rnd()*N,a=r(2.5,24),b=r(1.03,5.1),t=r(-.94,-.51),s=r(.35,1)
  dab(x+1.7,y+1.7,a,b*1.4,-17*s,-8,.99,t,.58)
  dab(x,y,a*1.07,b*1.08,16*s,2,.88,t,.53)
 }
 for(let i=0;i<105;i++){
  const x=rnd()*N,y=rnd()*N
  if(cloud[at(x,y)]<-.12)continue
  dab(x,y,10,6,-12,7,1,-.75,1.2)
  for(let j=0;j<7;j++){
   const u=x+r(-8,8),v=y+r(-8,8)
   dab(u,v,r(.58,2),r(.38,2),r(-45,-13),9,.49)
   if(rnd()<.2)tuft(u,v,r(2,4),.81,true)
  }
 }
 flecks(46200,19,.71)
}
function water(){
 base(6,5)
 // Water is addressed along the camera's horizontal and depth axes.
 const swell=broad(18,134),wind=broad(58,288)
 for(let i=0;i<COUNT;i++){
  const h=swell[i]+.32*wind[i]
  light[i]=h*39+wind[i]*12
  dye[i]=wind[i]*49
  wear[i]=.75*h+.46*dust[i]+.37*noise[i]
 }
 for(let j=0;j<4500;j++){
  const x=rnd()*N,y=rnd()*N,a=r(2.2,16),b=r(.48,1.9),t=r(-.19,.1)
  dab(x,y+1.24,a,b,-19,0,.83,t,.55)
  dab(x-.4,y,a*.86,b,r(10,37),0,.64,t,.72)
 }
}
function layer(id){
  if(id===8)return require('./specks.cjs')(rnd)
  const jobs=[()=>paving(false),()=>paving(true),gravel,()=>meadow(false),()=>meadow(true),rock,tundra,water]
  jobs[id]()
  let avg=light.reduce((a,b)=>a+b,0)/COUNT,colour=dye.reduce((a,b)=>a+b,0)/COUNT
  const bytes=new Uint8ClampedArray(COUNT*3)
  for(let i=0;i<COUNT;i++){
   // Keep overlapping grass tips legible without pooling implausibly dark
   // shadows. Quantize the auxiliary channels to avoid carrying film grain
   // in low-order bits through the archive and the entire mip chain.
   const turf=id===3||id===4
   const l=turf?38*Math.tanh((light[i]-avg)/35):light[i]-avg
   const g=turf?26*Math.tanh((dye[i]-colour)/26):dye[i]-colour
   bytes[i*3]=128+2*Math.round(.67*l)
   bytes[i*3+1]=128+4*Math.round(.355*g)
   bytes[i*3+2]=128+4*Math.round(44*wear[i])
  }
  return Buffer.from(bytes.buffer)
}
async function generate(){
 for(const [id,name] of names.entries()){
  state=(971113+id*15139)>>>0
  const bytes=layer(id)
  const dest=path.join(root,'grain_'+name+'.png')
  const result=await sharp(bytes,{raw:{width:N,height:N,channels:bytes.length/COUNT}}).png({compressionLevel:9}).toBuffer()
  if(process.argv.includes('--verify')){
   if(!fs.readFileSync(dest).equals(result))throw Error('Out of date '+name)
  }else fs.writeFileSync(dest,result)
  console.log(name,result.length)
 }
}
generate().catch(e=>{console.error(e);process.exitCode=1})
