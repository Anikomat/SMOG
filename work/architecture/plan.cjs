'use strict'
// Runs in the terrain painter, with access to the original road polylines
// and high-resolution land mask. Coordinates here precede Terrain.expand.
function streetPlan({district,points=[],bases=[],entries=[],freight=false,extra=[]}){
 const {objects,extent,seed}=district
 let r=(seed^0xa7223e65)>>>0
 const rnd=()=>((r=Math.imul(1664525,r)+1013904223>>>0)/4294967296)
 const f=x=>Math.round(x*100)/100
 const lots=objects.filter(o=>o[2]===1)
 const streets=[],parked=[],bins=new Map(),routes=[]
 function add(row){
  const key=Math.floor(row[0]/24)+1024*Math.floor(row[1]/24)
  if(!bins.has(key))bins.set(key,[])
  bins.get(key).push(row)
 }
 for(const o of [...objects,...extra])if(o[2]!==4)add(o)
 function local(x,y,radius=36){
  const rows=[]
  for(let j=Math.floor((y-radius)/24);j<=Math.floor((y+radius)/24);j++)
   for(let i=Math.floor((x-radius)/24);i<=Math.floor((x+radius)/24);i++){
    const bin=bins.get(i+j*1024)
    if(bin)for(const row of bin)rows.push(row)
   }
  return rows
 }
 // Check the actual road width, including diagonals between navigation cells.
 for(const road of roads){
  const pad=[1.86,2.62,3.69][road.main]
  for(let i=1;i<road.a.length;i++){
   const [x,y]=road.a[i-1],[a,b]=road.a[i]
   const length=Math.hypot(a-x,b-y)
   if(length>.001)routes.push([x,y,a,b,pad,(a-x)/length,(b-y)/length,length,road.main])
  }
 }
 function crosses(x,y,w,d){
  for(const [a,b,c,e,pad,u,v] of routes){
   if(Math.min(a,c)>x+w+pad||Math.max(a,c)<x-w-pad||Math.min(b,e)>y+d+pad||Math.max(b,e)<y-d-pad)continue
   if(Math.abs((x-a)*v-(y-b)*u)<Math.abs(v)*w+Math.abs(u)*d+pad)return true
  }
  return false
 }
 const strategic=[...points,...bases,...entries.flat()]
 function dry(x,y,w,d,street){
  if(Math.min(x-w,y-d,extent-x-w,extent-y-d)<3)return false
  if(land[I(x,y)]>=5)return false
  const h=height(x,y)
  for(let a=-1;a<=1;a++)for(let b=-1;b<=1;b++){
   const u=x+a*w,v=y+b*d,t=land[I(u,v)]
   if(t>=5||(!street&&t===1)||Math.abs(h-height(u,v))*isoZ>(street?.52:1.12))return false
  }
  return true
 }
 const dense=o=>o[3]>=18?2:o[3]<3||(o[3]>=12&&o[3]<15)?0:1
 function clear(o,neighbors,w,d){
  const x=o[0],y=o[1],a=w*.5,b=d*.5
  if(!dry(x,y,a,b,false)||crosses(x,y,a+.47,b+.47))return false
  for(const [u,v] of strategic)if(Math.abs(x-u)<a+4&&Math.abs(y-v)<b+4)return false
  for(const k of neighbors){
   if(k===o)continue
   const dx=Math.abs(x-k[0]),dy=Math.abs(y-k[1])
   if(k[2]===0){
    if(dx<a+k[4]*.22&&dy<b+k[5]*.22)return false
   }else{
    const pad=k[2]===3&&k[3]===5?.58:2.12
    const scale=k[2]===3&&k[3]===4?.89:.5
    if(dx<a+k[4]*scale+pad&&dy<b+k[5]*.5+pad)return false
   }
  }
  return true
 }
 // Keep centres, IDs and construction class. Never consume the simulation
 // RNG. Lots are processed in a stable order even if a legacy rock is absent.
 const order=lots.map(o=>({o,rank:rnd()+dense(o)*.32})).sort((a,b)=>b.rank-a.rank)
 const widened=[],unique=new Map()
 const harbour={
  '55,306':24,'112,320':22,'110,365':18,'169,365':19,'201,339':21,
  '265,293':26,'266,348':25,'338,367':20,'337,398':23,'445,326':18,
  '437,354':24,'478,356':22,'411,412':19,'347,459':20,'662,244':22,
  '684,238':26,'733,245':23,'670,306':21,'670,346':20,'717,295':25,
  '742,296':18,'716,334':22,'741,335':19,'644,356':17,'639,289':7,
  '369,532':15,'365,548':8,'396,553':10,'397,537':6,'455,416':4
 }
 const special=new Set([8,11,16,17,24,25,26])
 for(const {o} of order){
  const [x,y,,initial,w,d,h]=o,k=dense(o),neighbours=local(x,y)
  let large=w*d>55
  const authored=freight&&harbour[x+','+y]!==undefined?harbour[x+','+y]:-1
  if(!freight&&!large&&rnd()<(k===2?1:k===1?.81:.54)&&
    !widened.some(a=>Math.hypot(a[0]-x,a[1]-y)<21)){
   const sizes=k===2?[[17.5,10.2],[14,8.5],[12.5,6.8],[11.5,5.6],[9.6,6]]:
    k===1?[[14,8.5],[12.4,6.8],[10.8,6],[9.5,5.7]]:[[12.8,7.6],[10.2,6.2],[9.5,5.9]]
   outer:for(const [a,b] of sizes)for(const [u,v] of [[a,b],[b,a]]){
    const nw=Math.max(w,u),nd=Math.max(d,v)
    if(!clear(o,neighbours,nw,nd))continue
    o[4]=nw;o[5]=nd
    o[6]=f(Math.max(h,(k===2?5.4:k===1?4.95:3.6)+Math.sqrt(nw*nd)*.185))
    widened.push(o)
    large=true
    break outer
   }
  }
  const palette=large?[[12,13,14],[8,9,10,11,16,17],[18,19,20,21,22,23,24,25,26]]:
    [[0,1,2,12,13,14],[3,4,5,6,7,8,9,10,11,15,16,17],[18,19,20,21,22,23,24,25,26]]
  const people=unique.get(initial)||[]
  const repeat=people.some(a=>Math.hypot(a[0]-x,a[1]-y)<(special.has(initial)?81:21))
  let style=authored>=0?authored:initial
  if(authored<0&&(repeat||!palette[k].includes(initial))){
   let best=-Infinity
   for(const option of palette[k]){
    const nearest=Math.min(87,...(unique.get(option)||[]).map(a=>Math.hypot(a[0]-x,a[1]-y)))
    const score=Math.min(23,nearest)+rnd()*4.5-(special.has(option)&&(nearest<80||!large)?16:0)
    if(score>best){best=score;style=option}
   }
  }
  if(!unique.has(style))unique.set(style,[])
  unique.get(style).push(o)
  o[3]=style
  if(dense(o)!==k)throw Error('construction class changed at '+x+','+y)
 }
 // The roadside layer is visual only. Store it apart from targetable
 // structures to keep hit tests, morale, kill credit and navigation intact.
 function place(x,y,yaw,kind,lot=false){
  const remains=kind>=6
  const cx=Math.abs(Math.cos(yaw)),cy=Math.abs(Math.sin(yaw))
  const [a,b]=remains?[.56,.31]:kind===5?[2.24,.66]:kind>=3?[1.49,.61]:[1.24,.57]
  const w=a*cx+b*cy,d=a*cy+b*cx
  if(!dry(x,y,w,d,true)||lot&&crosses(x,y,w-.17,d-.17))return false
  for(const [u,v] of strategic)if(Math.hypot(u-x,v-y)<(remains?2.3:4.5))return false
  for(const o of local(x,y,28)){
   const p=o[2]===0?.22:o[2]===3&&o[3]===4?.94:.5
   if(Math.abs(x-o[0])<w+o[4]*p+.36&&Math.abs(y-o[1])<d+o[5]*p+.36)return false
  }
  for(const [u,v,q,e] of parked)if(Math.abs(u-x)<w+q+.24&&Math.abs(v-y)<d+e+.24)return false
  parked.push([x,y,w,d])
  streets.push([f(x),f(y),Math.round(yaw*1000)/1000,kind,Math.floor(rnd()*65536)])
  return true
 }
 const motorists=[]
 function accident(x,y,yaw,kind,lot=false){
  if(!place(x,y,yaw,kind,lot))return false
  motorists.push([x,y])
  const count=rnd()<.19?2:rnd()<.63?1:0
  for(let j=0;j<count;j++){
   for(let n=0;n<7;n++){
    const phi=rnd()*Math.PI*2,radius=1.64+rnd()*(kind===5?3.17:2.24)
    if(place(x+Math.cos(phi)*radius,y+Math.sin(phi)*radius,rnd()*6.28,6+Math.floor(rnd()*3)))break
   }
  }
  return true
 }
 const options=[]
 for(const [a,b,,,pad,u,v,length,road] of routes){
  for(let at=2+rnd()*10;at<length-1;at+=6+rnd()*11){
   const side=rnd()<.5?1:-1,dist=pad+.49+rnd()*.93
   const x=a+u*at+v*side*dist,y=b+v*at-u*side*dist
   const near=local(x,y,33).some(o=>o[2]===1&&Math.hypot(o[0]-x,o[1]-y)<36)
   if(!near&&rnd()>.32)continue
   options.push([x,y,Math.atan2(v,u)+(side<0?Math.PI:0),rnd()+(near?.74:0)+road*.09,near])
  }
 }
 const minSpace=freight?25:30,limit=Math.round(extent*(freight?.095:.069))
 for(const [x,y,yaw,,near] of options.sort((a,b)=>b[3]-a[3])){
  if(motorists.length>=limit)break
  if(motorists.some(([u,v])=>Math.hypot(u-x,v-y)<(near?minSpace:47)))continue
  const kind=[0,1,2,3,4,5,0,1,2,4][Math.floor(rnd()*10)]
  if(!accident(x,y,yaw+(rnd()-.5)*.85,kind))continue
  if(near&&rnd()<.18)accident(x+Math.cos(yaw)*4.65,y+Math.sin(yaw)*4.65,yaw-.22,Math.floor(rnd()*4))
 }
 // Yard and alley incidents also cover cities mapped without road splines.
 for(const {o} of order){
  const [x,y,,style,w,d]=o
  const far=motorists.every(([u,v])=>Math.hypot(u-x,v-y)>24)
  if(far&&rnd()<(freight?.98:.65)){
   for(let j=0;j<4;j++){
    const u=x+(j%2===0?(j===0?1:-1)*(w*.5+2.36):0)
    const v=y+(j%2?(j===1?1:-1)*(d*.5+2.21):0)
    const angle=j*Math.PI*.5+Math.PI*.5+(rnd()-.5)*.52
    if(accident(u,v,angle,style>=18?3+Math.floor(rnd()*2):Math.floor(rnd()*3),true))break
   }
  }
  if(rnd()<(freight?.43:.125)){
   const u=x+(rnd()-.5)*w,v=y+(rnd()<.5?1:-1)*(d*.5+1.26)
   place(u,v,rnd()*6.28,6+Math.floor(rnd()*3),true)
  }
 }
 district.street=streets
 return district
}
module.exports=streetPlan
