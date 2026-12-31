'use strict'
// SMOG — authored fictional city. All layout distances are in 2.5 m source
// units. Generate with Node, @napi-rs/canvas and sharp. No external textures.
const fs=require('fs'),path=require('path')
function moduleAt(id){
 try{return require(id)}catch{return require(path.resolve(process.execPath,'../..','node_modules',id))}
}
const {createCanvas}=moduleAt('@napi-rs/canvas'),sharp=moduleAt('sharp')
const dst=path.resolve(process.argv.slice(2).find(a=>!a.startsWith('--'))||path.join(__dirname,'../../godot/assets/moscow'))
const lod=path.join(dst,'lod'),pages=path.join(lod,'surface3d')
fs.mkdirSync(pages,{recursive:true})
const N=4000,W=500,scale=1.6,side=640,total=scale*N,count=total/side
const districts=require('./moscow_blocks.cjs')
const build='moscow-districts-9',seed=870912
fs.writeFileSync(path.join(dst,'.gdignore'),'')
let sequence=seed
const rand=()=>((sequence=Math.imul(sequence,1664525)+1013904223>>>0)/4294967296)
const pick=a=>a[Math.floor(rand()*a.length)],clamp=(x,a,b)=>Math.max(a,Math.min(x,b)),mix=(a,b,t)=>a+(b-a)*t
const smooth=x=>clamp(x,0,1)**2*(3-2*clamp(x,0,1)),round=x=>Math.round(x*100)/100
const canvas=createCanvas(total,total),g=canvas.getContext('2d')
g.scale(scale,scale)
const grid=new Uint8Array(W*W),elevation=new Uint8Array(W*W)
const street=[],objects=[],paths=[],widths=[],counts=[0,0,0,0,0],roads=[]
const crossings=[720,1200,2000,2800,3280]
const points=[[1840,720,-1],[2160,1440,-1],[2000,2000,-1],[1840,2560,-1],[2160,3280,-1],
 [1040,1200,0],[1040,2800,0],[3200,1200,1],[3200,2800,1]]
const entries=[0,N].map(x=>[720,2000,3280].map(y=>[x,y]))
const houseBoxes=[],treeRows=[]
function prop(x,y,k,v,w,h,z,angle=0){
 const record=[round(x),round(y),k,v,round(w),round(h),round(z)]
 if(angle)record.push(Math.round(angle*1e6)/1e6)
 objects.push(record)
 counts[k]++
}
function rect(x,y,w,h,color){g.fillStyle=color;g.fillRect(x,y,w,h)}
function line(seq,w,color,dash=[]){
 g.strokeStyle=color;g.lineWidth=w;g.setLineDash(dash);g.beginPath();g.moveTo(...seq[0])
 for(let i=1;i<seq.length;i++)g.lineTo(...seq[i])
 g.stroke();g.setLineDash([])
}
function oval(x,y,u,v,color){
 g.beginPath();g.ellipse(x,y,u,v,0,0,Math.PI*2);g.fillStyle=color;g.fill()
}
function paint(x,y,w,h,t){
 const lo=Math.max(0,Math.ceil((x-4)/8)),hi=Math.min(W,Math.ceil((x+w-4)/8))
 for(let j=Math.max(0,Math.ceil((y-4)/8));j<Math.min(W,Math.ceil((y+h-4)/8));j++)grid.fill(t,j*W+lo,j*W+hi)
}
function block(x,y,w,h,v,color){rect(x,y,w,h,color);paint(x,y,w,h,v)}
function road(seq,w){
 roads.push([seq,w])
}
function markRoad(seq,w){
 let length=0
 for(let i=1;i<seq.length;i++){
  let [x,y]=seq[i-1],[u,v]=seq[i],d=Math.hypot(u-x,v-y)
  paths.push([x,y,u,v,w>=19?2:1,round(length)])
  widths.push(w*.5)
  length+=d
  for(let l=0;l<=d;l+=3){
   const a=mix(x,u,l/d),b=mix(y,v,l/d),r=Math.max(4.2,w*.5)
   paint(a-r,b-r,2*r,2*r,1)
  }
 }
}
function pavement(seq,w){
 line(seq,w+(w>=11?7.6:5.2),'#bab5a8')
 if(w>=11)line(seq,w+3.4,'#707f55')
 line(seq,w+1.2,'#a39f8e')
 line(seq,w+1.5,'#444648')
}
function highway(seq,w){
 markRoad(seq,w)
 line(seq,w,'#686967')
 if(w>9)line(seq,.55,'#d7cdb0',[3.6,4.3])
 else if(w===7)line(seq,.37,'#bdb8a5',[2.3,3.4])
 if(w<19||seq.length!==2)return
 const [[x,y],[u,v]]=seq,dx=Math.sign(u-x),dy=Math.sign(v-y)
 for(const s of [-1,1]){
  const shift=(d)=>seq.map(([a,b])=>[a+dy*d*s,b+dx*d*s])
  line(shift(w*.47),.55,'#c9c6af')
  line(shift(w*.26),.42,'#c2bfa8',[3.2,4.8])
  line(shift(1.35),.44,'#cabf9a')
 }
 line(seq,1.9,'#777a60')
}
function car(x,y,direction){
 const n=rand()
 street.push([round(x),round(y),round(direction+.12*(rand()-.5)),n<.78?pick([0,0,1,2,3,4,5]):pick([6,7,8]),Math.floor(rand()*65536)])
}
function house(x,y,w,h,z,style,angle=0){
 if(points.some(([a,b])=>{
  const setback=(a===1040||a===3200)?18:28
  return Math.abs(x-a)<w/2+setback&&Math.abs(y-b)<h/2+setback
 }))return
 if(Math.abs(x-axis(y))<half(y)+w*.5+30)return
 houseBoxes.push([x,y,w,h,angle])
 g.save();g.translate(x,y);g.rotate(angle)
 rect(-w*.5-1,-h*.5-1,w+2,h+2,'#77766b')
 g.restore()
 prop(x,y,1,style,w,h,z,angle)
 return true
}
function tree(x,y,k=pick([4,6,8,9,10,15,18,19,21,24])){
 const z=4.1+rand()*4.
 treeRows.push([x,y,k,z])
}
function axis(y){
 // Sweeping bend above the industrial strip. Keep both embankments
 // clear of the freight tracks and the five approaches normal to the flow.
 if(y<680)return 2980-772*smooth((680-y)/555)
 if(y<1080)return 2980-20*smooth((y-765)/315)
 if(y>3320)return 2900+270*smooth((y-3320)/615)
 if(y>2840)return 2960-60*smooth((y-2840)/390)
 return 2960+24*smooth((y-1240)/330)-48*smooth((y-1610)/340)+24*smooth((y-2050)/490)
}
function half(y){
 const d=Math.min(...crossings.map(s=>Math.abs(y-s)))
 return 36+smooth((d-45)/125)*(12+6*Math.sin(y/49)+7*Math.cos(y/125))
}
// Continuous southwestern woodland, gullies and riparian shelter belts.
rect(0,0,N,N,'#89845d')
const forest=[ [320,270,460,295],[1060,200,370,425],[1680,330,220,272],[2755,205,375,370],
 [3700,380,440,288],[3730,1520,280,560],[210,1640,350,260],[430,2530,432,325],
 [152,3170,315,669],[412,3740,486,518],[1230,1190,130,423],[1380,995,122,282],
 [1340,3650,275,408],[2020,3940,340,258],[2720,3820,240,412],[3570,3750,438,370]]
function wooded(x,y){return forest.some(([a,b,w,h])=>((x-a)/w)**2+((y-b)/h)**2<.83+.18*Math.sin(y*.042+x*.026)+.10*Math.cos(y*.107-x*.05))}
// Broad vegetation bands and narrower swales instead of the old repeated
// square farm tiles under every Moscow estate. Preserve the layout RNG.
const greens=['#747e56','#7b855c','#818961','#898b60','#878557','#8e855d','#948962']
for(let y=0;y<N;y+=80)for(let x=0;x<N;x+=80){
 rand();rand()
}
for(let j=0;j<W;j++)for(let i=0;i<W;i++){
 const x=4+i*8,y=4+j*8
 const tone=3+Math.sin(x*.014+y*.009)+Math.cos(y*.023-x*.006)+.74*Math.cos(x*.049+y*.037)+.48*Math.cos(y*.092-x*.085)
 rect(x-4,y-4,8.2,8.2,greens[clamp(Math.round(tone),0,6)])
 if(wooded(x,y)){
  grid[i+W*j]=2
  rect(x-4,y-4,8.2,8.2,tone<2.4?'#485b41':tone<4?'#536442':'#5d6949')
 }
}
for(let i=0;i<50000;i++){
 const x=rand()*N,y=rand()*N
 oval(x,y,1+rand()*11,1+rand()*8,rand()<.5?'#433c2824':'#d8c58221')
}
// Walking trails in the Bitsa woodland terminate at the park entrances.
for(const path of [
 [[0,3710],[123,3600],[224,3475],[246,3340],[400,3280]],
 [[160,4000],[165,3750],[123,3600],[87,3270],[155,3080],[120,2800]],
 [[0,2960],[155,3080],[289,2995],[400,2910]],
 [[165,3750],[400,3660],[538,3590],[765,3580],[825,3600]]]){
 line(path,3.8,'#484e37');line(path,2.6,'#b2a77d');line(path,.72,'#cbc09c',[3,1])
}
for(const x of [400,1040,1200,1840,2160,2800,3200,3600]){
 // The old northern grid used to drive straight into the river.
 if(x===1840||x===2160){
  // A wider, separately authored boulevard continues through the centre.
  road([[x,x===2160?250:0],[x,1200]],11)
  road([[x,2800],[x,4000]],11)
 }else road([[x,x===2800?564:0],[x,x===2800?3280:4000]],x===1040||x===3200?19:11)
}
for(const y of crossings)road([[0,y],[N,y]],y===2000?32:22)
for(const y of [400,1680,2320,3600]){
 road([[0,y],[1200,y]],10);road([[3200,y],[4000,y]],10)
}
for(const x of [240,3680]){
 road([[x,720],[x,1200],[x+(x<1000?245:-245),2000],[x,2800],[x,3280]],15)
}
// Civic core. 80-source-unit cells are 200 m blocks, with alternating
// perimeter flats, mid-century slab courts, tower clusters and parks.
const bayCars=[]
// Decorative surface details have a private sequence. Repainting the
// paving must never reorder houses, reroll cover or change the AI map.
function courtDetail(x,y,n){
 let paintSeed=(x*4099+y*397+(n+1)*127)>>>0
 const roll=()=>((paintSeed=(Math.imul(1664525,paintSeed)+1013904223)>>>0)/4294967296)
 const foot=(route,w=1.08)=>{
  const points=route.map(([a,b])=>[x+a,y+b])
  line(points,w+.54,'#6c6b5b')
  line(points,w,'#bbb6a5')
 }
 function garden(a,b,w,h){
  rect(x+a-.44,y+b-.44,w+.88,h+.88,'#bbb4a4')
  rect(x+a,y+b,w,h,roll()<.5?'#63734d':'#6d7951')
  for(let k=0;k<Math.ceil(w*h/7);k++)oval(x+a+.5+roll()*(w-1),y+b+.45+roll()*(h-.9),.35+roll()*.63,.52,roll()<.6?'#404e3154':'#acb97765')
 }
 function play(a,b){
  // Faded small hard court, 15 x 28 metres inside a paved apron.
  rect(x+a-1,y+b-1,13.2,8,'#b1aa92')
  rect(x+a,y+b,11.2,6,roll()<.5?'#955d45':'#567469')
  g.strokeStyle='#e3dab8';g.lineWidth=.32
  g.strokeRect(x+a,y+b,11.2,6)
  g.strokeRect(x+a,y+b+2,2.4,2)
  g.strokeRect(x+a+8.8,y+b+2,2.4,2)
  g.beginPath();g.arc(x+a+5.6,y+b+3,1,0,Math.PI*2);g.stroke()
  line([[x+a+5.6,y+b],[x+a+5.6,y+b+6]],.27,'#e3dab8')
 }
 // Raised entrance paving along the building rows and planted verges.
 if(n===0){
  foot([[8,25],[55,25],[55,54],[8,54]],1.6)
  foot([[25,25],[25,54],[55,54],[55,73]],1.6)
  for(const a of [20,44])foot([[a,25],[a,22]])
  if(roll()<.5)play(34.4,32)
  else {garden(31,31,18,5);garden(31,38,7,10);garden(42,38,7,10)}
  garden(26,56,28,1.4)
 }else if(n===1){
  for(const a of [9,51])garden(a,44,19,4.8)
  for(const b of [28,52]){
   foot([[7,b],[73,b]],1.7)
   foot([[38,b],[38,b+(b<40?-9:9)]])
   for(const a of [24,55])foot([[a,b],[a,b+(b<40?-3:3)]])
  }
  foot([[27,28],[27,52]])
  foot([[53,28],[53,52]])
  if(roll()<.54)play(12,35)
  else garden(12,35,11,6)
  garden(56,34,12,7)
 }else if(n===2){
  for(const d of [21,59]){
   foot([[d,27],[d,53]],1.7)
   foot([[27,d],[53,d]],1.7)
   for(const e of [31,44])if(d<50||e>36)garden(d-7,e,5,5)
  }
  if(roll()<.48)play(44,30)
  for(const d of [30,46])foot([[d,7],[d,73]])
 }else if(n===3){
  foot([[8,18],[72,18]],1.7);foot([[8,62],[72,62]],1.7)
  for(const a of [19,40,61]){
   foot([[a-7,18],[a-7,62]],1.45)
   foot([[a+6,18],[a+6,62]])
   for(const b of [27,40,53]){
    foot([[a-7,b],[a-4,b]])
    foot([[a+4,b],[a+6,b]])
   }
  }
  for(const a of [26.6,47.6]){
   for(const b of [21,36,51])garden(a,b,4.7,8)
  }
 }else{
  // Keep paths out of the parked cars and the pedestrian circulation ring.
  for(const d of [13,67])foot([[d,13],[d,67]],1.6)
  for(const d of [13,67])foot([[13,d],[67,d]],1.6)
  oval(x+40,y+40,6.9,6.9,'#6a7853')
  oval(x+40,y+40,4.7,4.7,'#a59d7f')
  oval(x+40,y+40,3.6,3.6,'#87665a')
 }
 // The access strip and kerbs terminate at the same side street.
 // Don't paint bays across the park entrance or the widest avenue.
 if(n===4 || y+80===2000 || y+80===2800)return
 for(const sx of [13,46]){
  rect(x+sx-.4,y+67.4,21.8,5.4,'#c2bdae')
  rect(x+sx,y+67.8,21,5,'#757573')
  for(let i=0;i<16;i++)rect(x+sx+i*1.4,y+68,.29,2.4,'#d0cbb7')
  rect(x+sx,y+68,21,.28,'#d0cbb7')
  if(roll()<.2)continue
  for(let k=0;k<2;k++){
   const u=round(x+sx+.7+1.4*(k*8+Math.floor(roll()*7)))
   const v=y+69.25
   bayCars.push([u,v,round((roll()<.5?1:-1)*Math.PI*.5+(roll()-.5)*.09),Math.floor(roll()*5),Math.floor(roll()*65536)])
  }
 }
}

function blockFace(x,y,n){
 const facade=pick([9,10,10])
 const towers=rand()<.29
 const width=rand()<.42?24:19
 block(x+4,y+4,72,72,3,pick(['#a3a094','#968f85','#959181','#98968f']))
 rect(x+13,y+13,54,54,pick(['#878974','#7e8568','#898c72']))
 rect(x+21,y+21,38,38,'#737d5b')
 if(n===0){
  for(const d of [18,62]){
   house(x+40,y+d,31,9,towers?22:9,facade)
   house(x+d,y+40,8,22,towers?18:9,facade)
  }
  rect(x+29,y+29,22,22,'#9e9989')
  line([[x+7,y+54],[x+40,y+54],[x+40,y+35]],3,'#b6b09f')
 }else if(n===1){
  for(const d of [20,60]){
   house(x+24,y+d,width,11,8,facade)
   house(x+55,y+d,width,11,8,facade)
  }
  house(x+40,y+40,20,10,6,8)
  for(let i=0;i<4;i++)tree(x+16+i*16,y+31)
 }else if(n===2){
  for(const d of [21,59])for(const e of [21,59]){
   const size=pick([11,12,14])
   house(x+d,y+e,size,size,towers?pick([26,30,34,40]):pick([14,16,18,20]),pick([9,10]))
  }
  line([[x+40,y+8],[x+40,y+72]],4,'#b1ac9d')
  line([[x+8,y+40],[x+72,y+40]],4,'#b1ac9d')
  for(let i=0;i<5;i++)tree(x+34,y+17+i*11)
 }else if(n===3){
  for(const d of [19,40,61]){
   house(x+d,y+40,9,38,towers?20:12,10)
   line([[x+d-7,y+14],[x+d-7,y+66]],2,'#b3ad9f')
  }
 }else{
  rect(x+11,y+11,58,58,'#616f52')
  line([[x+12,y+12],[x+68,y+68]],3,'#beb399')
  line([[x+12,y+68],[x+68,y+12]],3,'#beb399')
  oval(x+40,y+40,9,9,'#9fa69a')
  for(let i=0;i<24;i++)tree(x+11+rand()*58,y+11+rand()*58)
 }
 for(let i=0;i<6;i++)tree(x+15+i*10,y+10)
 if(rand()<.4)car(x+35,y+70,0)
 courtDetail(x,y,n)
}
function stadium(cx,cy){
 block(cx-76,cy-76,152,152,0,'#aaa18d')
 for(let i=-65;i<=65;i+=10){
  tree(cx+i,cy-69)
  tree(cx+i,cy+69)
 }
 for(const [w,h,color] of [[48,65,'#777366'],[45,62,'#c6bda4'],[40,57,'#a35846'],[35,52,'#687b51']])oval(cx,cy,w,h,color)
 for(let i=0;i<5;i++){
  g.beginPath();g.ellipse(cx,cy,35+i,52+i,0,0,2*Math.PI);g.strokeStyle='#d5bc9b';g.lineWidth=.35;g.stroke()
 }
 for(let i=-18;i<18;i+=6)rect(cx+i,cy-32,3,64,'#829166')
 g.strokeStyle='#d2ccb3';g.lineWidth=.7;g.strokeRect(cx-18,cy-32,36,64)
 g.strokeRect(cx-10,cy-32,20,9);g.strokeRect(cx-10,cy+23,20,9)
 line([[cx-18,cy],[cx+18,cy]],.7,'#d2ccb3')
 g.beginPath();g.arc(cx,cy,6,0,Math.PI*2);g.stroke()
 for(let s of [-1,1])for(let r=-1;r<=1;r++)house(cx+s*51,cy+30*r,7,25,6,23)
}
function civic(){
 block(1840,1760,320,480,0,'#a6a399')
 for(let i=-84;i<=84;i+=12)line([[2000+i,1782],[2000+i,2218]],.45,'#797975')
 for(let i=1784;i<2218;i+=12)line([[1916,i],[2084,i]],.45,'#797975')
 for(let s of [-1,1]){
  const x=2000+s*120
  for(let y=1778;y<2220;y+=48){
   if(Math.abs(y-2000)<36)continue
   rect(x-16,y-14,32,28,'#737d63')
   if((y-1778)%96===0)house(x,y,12,22,7,8)
   else{
    rect(x-7,y-8,14,16,'#b6b199')
    rect(x-6,y-7,12,14,'#616e4f')
    rect(x-3,y-4,6,8,'#b17562')
   }
   for(let j=0;j<4;j++)tree(x+s*12,y-11+j*7)
  }
  for(let y=1784;y<2218;y+=12)if(Math.abs(y-2000)>16)tree(x-s*26,y)
  for(let d=0;d<3;d++)line([[2000+s*(75+d*2),1784],[2000+s*(75+d*2),2216]],1,'#d2c8ad')
 }
 parterres()
}
// A clipped parterre north of the parade ground and long promenades
// south of it. Kept flat, traversable, with the 200 m objective left clear.
// No object RNG here: changing the paving cannot change the encounter.
function parterres(){
 const filled=(seq,c)=>{
  g.fillStyle=c;g.beginPath();g.moveTo(...seq[0])
  for(const p of seq.slice(1))g.lineTo(...p)
  g.closePath();g.fill()
 }
 const polygon=(seq,fill,edge,w)=>{
  filled(seq,fill)
  line([...seq,seq[0]],w,edge)
 }
 const lawn=(u,v,w,h,tone)=>{
  rect(u-1.4,v-1.4,w+2.8,h+2.8,'#ddd0ad')
  rect(u-.64,v-.64,w+1.28,h+1.28,'#65684f')
  rect(u,v,w,h,tone)
  for(let i=0;i<w-2;i+=3.85)rect(u+i,v,1.9,h,'#bcc28628')
 }
 const beds=['#9d614c','#a07155','#856149','#9a684e']
 const weed=(x,y,r)=>{
  oval(x+.72,y+.54,r+1,r+.14,'#4c513e99')
  oval(x,y,r,r,'#4c5d39')
  oval(x-.23,y-.27,r*.83,r*.76,'#778351')
 }
 g.save();g.translate(2000,1847)
 rect(-74,-60,148,120,'#baac93')
 for(let i=-69;i<=69;i+=6)line([[i,-60],[i,60]],.48,'#a69b89')
 for(let i=-59;i<=59;i+=6)line([[-74,i],[74,i]],.48,'#a89b83')
 for(const sx of [-1,1])for(const sy of [-1,1]){
  g.save();g.scale(sx,sy)
  const plot=(seq)=>polygon(seq,'#778455','#dbccac',1.35)
  plot([[17,35],[31,23],[62,54],[17,54]])
  plot([[38,7],[68,7],[68,48],[35,17]])
  polygon([[21,37],[30,30],[49,49],[21,49]],'#687343','#879467',1.4)
  polygon([[41,11],[63,11],[63,37],[39,16]],'#677749','#879467',1.4)
  line([[20,40],[20,50],[48,50]],1.8,'#ac6744')
  line([[42,12],[62,12],[62,36]],1.8,'#b48753')
  for(let j=0;j<5;j++)weed(48+j*4,6.4,1.25)
  for(let j=0;j<6;j++)weed(16.4,34+j*4,1.3)
  g.restore()
 }
 const oct=(r)=>Array.from({length:8},(_,i)=>[Math.cos((i+.5)*Math.PI/4)*r,Math.sin((i+.5)*Math.PI/4)*r])
 polygon(oct(30),'#8e8880','#d9cbad',2)
 polygon(oct(26),'#c5b390','#6b695e',1)
 polygon(oct(21),'#767d55','#e3d6b1',1.6)
 for(let i=0;i<8;i++){
  g.rotate(Math.PI/4)
  polygon([[4,0],[14,-4.2],[17,0],[14,4.2]],beds[i%4],'#ccad76',.92)
  for(let j=-7;j<=7;j+=3.5)weed(22.8,j,.82)
 }
 polygon(oct(4.8),'#b89d6b','#e5d2a9',.7)
 g.restore()
 g.save();g.translate(2000,2149)
 rect(-74,-62,148,122,'#b8ad99')
 for(const d of [-70,-42,-16,16,42,70])line([[d,-63],[d,67]],1.05,'#eee0bb')
 for(const d of [-61,-7,18,59])line([[-74,d],[74,d]],1.1,'#d9ccb0')
 for(const s of [-1,1]){
  g.save();g.scale(s,1)
  // Long striped lawns with a transverse promenade and recessed niches.
  for(const [i,x] of [20,46].entries()){
   const w=i===0?18:21
   lawn(x,-54,w,42,i?'#7b8356':'#707d4c')
   lawn(x,24,w,29,i?'#707d4c':'#808856')
   for(const y of [-49,-31,28]){
    rect(x+3,y,w-6,12,'#6b7040')
    rect(x+4,y+1,w-8,10,beds[i+(y>0?1:0)])
    rect(x+5,y+2,w-10,8,'#ba945e')
    rect(x+6,y+3,w-12,6,'#716f40')
   }
   for(let j=0;j<6;j++)weed(x+1+j*(w-2)/5,50,1.48)
   for(let j=0;j<10;j++)weed(x-.65,-53+j*4.4,1.08)
  }
  for(let i=0;i<5;i++){
   rect(19+i*10,-1,8,11,'#9b9687')
   rect(20+i*10,0,6,9,'#d4c5a9')
   weed(23+i*10,4.5,1.9)
  }
  g.restore()
 }
 for(const s of [-1,1])for(let j=-48;j<61;j+=9)rect(11*s-1,j,2,5,'#947c60')
 g.restore()
 // Broad bands break the grid of paving slabs without resembling a flag.
 for(const sy of [-1,1])for(const sx of [-1,1]){
  const p=(u,v)=>[2000+u*sx,2000+v*sy]
  line([p(2,87),p(57,87),p(73,71),p(73,25)],4.4,'#8f8378')
  line([p(2,86),p(56,86),p(72,70),p(72,25)],.86,'#d2c2aa')
  for(let i=0;i<4;i++)line([p(8+i*12,81),p(8+i*12,73)],1.25,'#ad8971')
 }
}
const precincts=require('./moscow_precincts.cjs')({g,house,block,points,canopy:(...row)=>treeRows.push(row),rect,line,box:districts.box,hit:districts.hit})
for(let x=1200;x<2800;x+=80)for(let y=1200;y<2800;y+=80){
 if(districts.covered(x+40,y+40))continue
 if(x>=1840&&x<2160&&y>=1760&&y<2240)continue
 if((x>=2240&&x<2400&&y>=2240&&y<2400)||(x>=1520&&x<1680&&y>=1360&&y<1520))continue
 if(!precincts.develop(x,y))blockFace(x,y,pick([0,0,1,1,2,2,3,3,4]))
}
console.log('wards',precincts.wards,'frontages',precincts.groups.length,'plotted buildings',precincts.built.length,'retail',precincts.retail.length)
civic();stadium(2320,2320);stadium(1600,1440)
for(let i=1280;i<2800;i+=80){
 const w=[1520,1840,2160,2480].includes(i)?17:(i===2000?25:7)
 if(i===2000){
  road([[i,240],[i,1760]],w);road([[i,2240],[i,3760]],w)
 }else if(i>1840&&i<2160){
  road([[i,1200],[i,1760]],w);road([[i,2240],[i,2800]],w)
 }else if(i===1600||i===2320){
  const y0=i===1600?1360:2240
  road([[i,1200],[i,y0]],w);road([[i,y0+160],[i,2800]],w)
 }else road([[i,1200],[i,2800]],w)
 if(i===2000)continue
 if(i>1760&&i<2240){
  road([[1200,i],[1840,i]],w);road([[2160,i],[2800,i]],w)
 }else if(i===1440||i===2320){
  const x0=i===1440?1520:2240
  road([[1200,i],[x0,i]],w);road([[x0+160,i],[2800,i]],w)
 }else road([[1200,i],[2800,i]],w)
}
// Industrial spurs enter from off-map. Stop well inside the plant perimeter.
const yards=[[3036,0,548,371,1],[2092,3410,4000,3510,-1]]
const inYard=(x,y,pad=0)=>yards.some(([a,b,c])=>Math.abs(x-a)<23+pad&&y>=b-pad&&y<=c+pad)
for(const [x,lo,hi] of yards){
 rect(x-13,lo,26,hi-lo,'#797061')
 for(const d of [-8,0,8]){
  const track=[[x+d,lo],[x+d,hi]]
  line(track,3.4,'#494744',[.55,1.1])
  for(const s of [-1,1])line(track.map(([u,v])=>[u+s,v]),.48,'#bcafa2')
  paths.push([x+d,lo,x+d,hi,3,0])
  widths.push(1.6)
 }
}
for(const s of [-1,1]){
 const seq=[]
 for(let y=0;y<=N;y+=10)seq.push([round(axis(y)+s*(half(y)+19)),y])
 road(seq,14)
 for(let y=16;y<3984;y+=10){
  if(!crossings.some(a=>Math.abs(a-y)<21))tree(axis(y)+s*(half(y)+7),y,11)
 }
}
const openGround=districts.place({precincts,canopy:(...row)=>treeRows.push(row),g,roads,objects,points,block,paint,line,oval,rect,house,prop,tree,car,bayCars,rand,pick})
// The old factory access merged into the boulevard for its final 130 m.
// Meet the boulevard once, at the west end of the factory courtyard.
for(const [seq,w] of roads){
 if(w===9&&seq[0][0]===717&&seq.at(-1)[0]===1040)seq.splice(2,2,[seq[1][0],2800])
}
road([[3064,556],[3200,556]],7)
road([[2120,3402],[2160,3402]],7)
// Narrow the carriageway inside the original reservation. The outer
// service strips remain available to pedestrians, trees and turning bays.
for(const road of roads){
 const [seq,w]=road
 if(w===19&&[1040,3200].includes(seq[0][0]))road[1]=13
 if(seq[0][0]===0&&seq.at(-1)[0]===4000&&crossings.includes(seq[0][1]))road[1]=w===32?20:16
}
roads.sort((a,b)=>a[1]-b[1])
// Kerbs are a single union. Never bake one road's pavement over another.
for(const [s,w] of roads)pavement(s,w)
for(const [s,w] of roads)highway(s,w)
const walks=require('./moscow_crosswalks.cjs')(roads,line)
for(const y of [1200,2000,2800]){
 for(let x=120;x<3900;x+=26)if(rand()<.43&&Math.abs(x-axis(y))>80)car(x,y+(y===2000?14:9)*pick([-1,1]),0)
}
for(let y=1160;y<=2820;y+=105)for(let side of [-1,1]){
 const x=round(axis(y)+side*96)
 if(!crossings.some(a=>Math.abs(a-y)<44)){
  rect(x-12,y-36,24,72,'#8d8881')
  if(house(x,y,14,36,6,18))openGround.add(x,y,14,36)
  for(let q=-2;q<=2;q++)rect(x+8,y+q*9,3.6,8,pick(['#6c7477','#8c594a','#465b6a']))
 }
}
// Draw both banks and sample exactly the same channel into navigation.
for(let y=0;y<N;y+=.5){
 let x=axis(y),a=half(y)
 rect(x-a-3,y,2*a+6,.9,'#ac9e8d')
 rect(x-a-1,y,2*a+2,.9,'#4c5957')
 rect(x-a,y,2*a,.9,'#356370')
 rect(x-a+1.8,y,2*a-3.6,.9,'#2b515e')
 rect(x-a+6,y,2*a-12,.9,'#274654')
}
for(let k=0;k<9500;k++){
 const y=rand()*N,x=axis(y)+(2*rand()-1)*(half(y)-7)
 rect(x,y,.38,rand()*5,'#90b6b848')
}
for(let j=0;j<W;j++){
 const y=j*8+4,bridge=crossings.some(v=>Math.abs(y-v)<12)
 for(let i=0;i<W;i++){
  let x=i*8+4
  if(Math.abs(x-axis(y))<=half(y))grid[i+j*W]=bridge?6:5
 }
}
for(const y of crossings){
 const x=axis(y)
 prop(x,y,2,0,91,16,5)
 // Water is continuous underneath. Destruction removes the separate deck.
 for(const s of [-1,1]){
  rect(x+s*44-7,y-10,14,20,'#626463')
  for(const d of [-1,1])rect(x+s*44-7,y+d*10,14,1,'#a79f8d')
 }
}
for(const [x,y,k,z] of treeRows){
 if(inYard(x,y,3)||x<2||y<2||x>N-2||y>N-2||[1,5,6].includes(grid[(x>>3)+W*(y>>3)]))continue
 if(openGround.drive(x,y)||!openGround(x,y,1.)||points.some(([a,b])=>Math.hypot(a-x,b-y)<22))continue
 prop(x,y,0,k,z*.6,z*.6,z)
}
for(let i=0;i<114000;i++){
 const x=3+rand()*(N-6),y=3+rand()*(N-6)
 if(inYard(x,y,3)||grid[(x>>3)+W*(y>>3)]!==2||!openGround(x,y,1.15)||openGround.drive(x,y))continue
 const h=4.5+rand()*6
 prop(x,y,0,pick([3,5,6,10,11,15,18,19,20,23,25]),h*.6,h*.6,h)
}
// Keep street props on the near kerb when a wide boulevard passes
// through the last row of a court. Do not perturb the city RNG stream.
const clear=(x,y)=>openGround(x,y,1.4)
for(const item of street){
 const [x,y]=item
 if(clear(x,y))continue
 let found=false
 for(let r=1;r<=24&&!found;r++){
  for(const [u,v] of [[x,y-r],[x,y+r],[x-r,y],[x+r,y]]){
   if(u<2||v<2||u>N-2||v>N-2||grid[(u>>3)+W*(v>>3)]===5||!clear(u,v))continue
   item[0]=u;item[1]=v;found=true;break
  }
 }
 if(!found)throw Error('no free kerb for street object')
}
// Use only vacant bays on dry blocks, with space for the entire wreck.
// These are visual street records. They never enter the collision index.
for(const car of bayCars){
 const [x,y]=car
 const ground=grid[(x>>3)+W*(y>>3)]
 if(ground!==3||!clear(x,y))continue
 if(street.some(q=>Math.abs(q[0]-x)<2.4&&Math.abs(q[1]-y)<2.4))continue
 street.push(car)
}
// No fixed wrecks on pedestrian crossings or within the rail reservation.
for(let i=street.length-1;i>=0;i--){
 const [x,y]=street[i]
 const onWalk=street[i][3]<6&&paths.some(([a,b,c,d,k],j)=>{
  if(k===3)return false
  const u=c-a,v=d-b,t=clamp(((x-a)*u+(y-b)*v)/(u*u+v*v),0,1)
  const edge=Math.hypot(x-a-u*t,y-b-v*t)-widths[j]
  return edge>-.53&&edge<(widths[j]>=5.5?4.33:3.13)
 })
 if(onWalk||inYard(x,y,2)||walks.some(([a,b,u,v,r])=>Math.abs((x-a)*u+(y-b)*v)<2.6&&Math.abs((y-b)*u-(x-a)*v)<r+4.6))street.splice(i,1)
}
// Reserve the whole landing on both curbs, including the opposite side of
// a T. Apply to both the authored tree rows and the later furnishing passes.
const ramps=districts.index()
for(const [x,y,u,v,r] of walks)for(const s of [-1,1]){
 ramps.add(districts.box(x-v*s*(r+1.9),y+u*s*(r+1.9),2.7,4.2,Math.atan2(v,u)))
}
const blocksWalk=(x,y,d=.85)=>ramps.intersects(districts.box(x,y,d,d))
for(let i=objects.length-1;i>=0;i--){
 const [x,y,k]=objects[i]
 if(k===0&&blocksWalk(x,y)){
  objects.splice(i,1)
  counts[0]--
 }
}
const coverage=require('./moscow_survey.cjs')({ramps,yards,objects,street,precincts,grid,openGround,points,roads,axis,half,house,prop,g,rect,line})
if(objects.some(([x,y,k])=>k===0&&blocksWalk(x,y))||precincts.retail.some(([x,y])=>blocksWalk(x,y,.15)))throw Error('obstructed sidewalk landing')
if(process.argv.includes('--survey')){
 fs.mkdirSync(path.join(__dirname,'local'),{recursive:true})
 fs.writeFileSync(path.join(__dirname,'local/survey.json'),JSON.stringify({coverage,objects,plots:precincts.plots,retail:precincts.retail}))
 process.exit(0)
}
require('./moscow_relief.cjs')(elevation,axis,half,crossings,houseBoxes)
const map={map_id:'moscow',title:'莫斯科',extent:N,seed,grid:Array.from(grid),elevation:Array.from(elevation),
 amphib:Array(6).fill(false),bases:[[320,2000],[3680,2000]],entries,points,battlefield:true,
 landscape:{version:2,extent:N,seed,climate:'temperate',architecture:'moscow',counts,objects,street}}
const json=(filename,object)=>fs.writeFileSync(filename,JSON.stringify(object))
const raw=(data,width,height)=>sharp(data,{raw:{width,height,channels:4}})
const png=(im,file)=>im.png({compressionLevel:7,adaptiveFiltering:false}).toFile(file+'.png')
const fine=N+1
const altitude=new Uint16Array(fine*fine)
function heightField(){
 const bits=Buffer.alloc(fine*fine*4)
 for(let y=0,k=0;y<=N;y++){
  const b=clamp((y-4)/8,0,W-1),j=Math.min(W-2,Math.floor(b)),v=b-j
  for(let x=0;x<=N;x++,k++){
   const a=clamp((x-4)/8,0,W-1),i=Math.min(W-2,Math.floor(a)),u=a-i,p=i+j*W
   const z=mix(mix(elevation[p],elevation[p+1],u),mix(elevation[p+W],elevation[p+W+1],u),v)
   const val=altitude[k]=Math.round(z*64)
   bits[k*4]=val>>8;bits[k*4+1]=val&255;bits[k*4+3]=255
  }
 }
 return png(raw(bits,fine,fine),path.join(lod,'height'))
}
async function light(){
 const colors=Buffer.alloc(fine*fine*4),horizon=Buffer.alloc(fine*fine*4)
 const at=(x,y)=>altitude[clamp(x,0,N)+clamp(y,0,N)*fine]/64
 for(let y=0,k=0;y<=N;y++)for(let x=0;x<=N;x++,k+=4){
  const h=at(x,y),dx=(at(x+2,y)-at(x-2,y))*.25,dy=(at(x,y+2)-at(x,y-2))*.25
  let a=0,b=0
  for(const d of [4,12,24,64]){
   a=Math.max(a,(at(x-d,y)-h)/d)
   b=Math.max(b,(at(x,y-d)-h)/d)
  }
  colors[k]=clamp(Math.round(128-188*dx),0,255);colors[k+1]=clamp(Math.round(128-188*dy),0,255)
  colors[k+2]=clamp(255-Math.round(74*(Math.abs(dx)+Math.abs(dy))),84,255);colors[k+3]=255
  horizon[k]=Math.min(255,Math.round(a*400));horizon[k+1]=Math.min(255,Math.round(b*400))
  horizon[k+2]=32*grid[Math.min(W-1,x>>3)+Math.min(W-1,y>>3)*W];horizon[k+3]=255
 }
 await png(raw(colors,fine,fine),path.join(lod,'illumination'))
 await png(raw(horizon,fine,fine),path.join(lod,'horizon'))
}
async function bake(){
 console.log('moscow source',counts,street.length,'street remains')
 // Abort before touching the destination if any solid overlaps an objective.
 for(const [x,y,w,h,angle] of houseBoxes)
  if(points.some(([a,b])=>districts.hit(districts.box(x,y,w,h,angle),districts.box(a,b,2,2))))throw Error('blocked objective')
 json(path.join(dst,'map.json'),map)
 if(process.argv.includes('--layout-only')){
  await png(raw(canvas.data(),total,total).resize(1440,1440,{kernel:'linear'}),path.join(dst,'ground'))
  return
 }
 // R = land class (woodland, verge, paving). G = signed shore distance.
 // Generate from the same painted parcels and channel as the colour pages.
 const dim=3200,mask=Buffer.alloc(dim*dim*3),pixels=canvas.data()
 for(let j=0;j<dim;j++){
  const y=(j+.5)*N/dim,center=axis(y),bank=half(y)
  for(let i=0;i<dim;i++){
   const x=(i+.5)*N/dim,d=Math.abs(x-center)-bank,k=3*(i+j*dim)
   const kind=grid[(x>>3)+(y>>3)*W],q=4*(2*i+1+(2*j+1)*total)
   const r=pixels[q],g=pixels[q+1],b=pixels[q+2]
   const grass=(g-r>1.8||g-b>38.25)&&g-b>14
   mask[k]=d<=0?0:grass?(kind===2?54:130):kind===3||kind===1?255:160
   mask[k+1]=clamp(Math.round(128+12*d),0,255)
  }
 }
 const maskPNG=await sharp(mask,{raw:{width:dim,height:dim,channels:3}}).png({compressionLevel:9}).toBuffer()
 json(path.join(lod,'levels.json'),{extent:N,tile:side,scale,surface_build:build,
  ground:{version:1,industrial:true,yards,walks,paths,widths,streets:roads,pitches:openGround.pitches,mask:maskPNG.toString('base64'),plots:precincts.plots,retail:precincts.retail,terraces:precincts.groups,coverage}})
 json(path.join(pages,'layout.json'),{extent:N,tile:side,count,scale,surface_build:build})
 await heightField()
 await light()
 const paint=canvas.data(),rgba=new Uint32Array(paint.buffer,paint.byteOffset,total*total)
 // Jointed slabs and mottled verges should remain legible below the
 // tactical overlay. Very fine grain is added by SMOG's terrain shader.
 for(let y=0;y<total;y+=4)for(let x=0;x<total;x+=4){
  const v=pick([-2,-1,0,0,0,1,2])*65793
  for(let b=0;b<4;b++){
   let j=(y+b)*total+x
   for(let a=0;a<4;a++)rgba[j+a]+=v
  }
 }
 await png(raw(paint,total,total).resize(2500,2500,{kernel:'linear'}),path.join(lod,'top'))
 await png(raw(paint,total,total).resize(3200,3200,{kernel:'linear'}),path.join(pages,'region'))
 function sample(xp,yp,w,h,s,depth){
  const buf=Buffer.alloc(w*h*4),out=new Uint32Array(buf.buffer)
  for(let j=0,k=0;j<h;j++)for(let i=0;i<w;i++,k++){
   const a=(xp+i+.5)/s*.5,b=(yp+j+.5)/s
   const X=b+a,Y=b-a
   let z=0
   for(let t=0;t<4;t++)z=altitude[clamp(Math.round(X+z),0,N)+fine*clamp(Math.round(Y+z),0,N)]/64
   const x=Math.floor((X+z)*scale),y=Math.floor((Y+z)*scale)
   if(x<0||y<0||x>=total||y>=total){
    out[k]=0xff19100a
    if(depth)depth[k]=0xff00ffff
   }else{
    out[k]=rgba[x+y*total]
    if(depth)depth[k]=0xff000000|((z*64)>>8)|(((z*64)&255)<<8)
   }
  }
  return raw(buf,w,h)
 }
 const z=new Uint32Array(2*N*N)
 await png(sample(-N,0,2*N,N,1,z),path.join(dst,'detail'))
 await png(raw(Buffer.from(z.buffer),2*N,N),path.join(dst,'depth'))
 await png(sample(-2500,0,5000,2500,.625),path.join(lod,'iso'))
 console.log('baked surface, normals, overview and click depth')
 for(let y=0;y<count;y++){
  for(let x=0;x<count;x++){
   let page=Buffer.alloc(side*side*4)
   for(let k=0;k<side;k++){
    const from=((y*side+k)*total+x*side)*4
    paint.copy(page,k*side*4,from,from+side*4)
   }
   await png(raw(page,side,side),path.join(pages,'page_'+x+'_'+y))
  }
  for(let x=-count;x<count;x++){
   if(Math.abs(x+.5)*.5+Math.abs(y+.5-count*.5)>count*.5+1)continue
   await png(sample(x*side,y*side,side,side,scale),path.join(lod,'iso_'+x+'_'+y))
  }
  console.log('2D/3D pages',y+1,'/',count)
 }
}
bake().catch(err=>{console.error(err);process.exitCode=1})
