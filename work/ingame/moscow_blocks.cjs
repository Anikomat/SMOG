'use strict'
// Chertanovo-inspired microdistricts. Coordinates are in the authored 2.5 m grid.
// Long streets define groups of buildings. The few hand-placed complexes use
// the same collision tests as the generated infill. Never rotate lots at random.
const rad=d=>d*Math.PI/180,round=x=>Math.round(x*100)/100
const zones=[
 // x0 y0 x1 y1, dominant bearings on opposite sides of the collector, typology
 [1200,1200,1520,1520,-12,-33,'park'],
 [1200,1520,1840,2000,-9,-43,'court'],
 [2160,1200,2800,1680,34,-7,'slab'],
 [2160,1680,2800,2000,-6,19,'tower'],
 [1200,2000,1840,2320,16,-17,'slab'],
 [1200,2320,1840,2800,41,11,'court'],
 [2400,2000,2800,2400,-11,-33,'park'],
 [2160,2400,2800,2800,-31,8,'court'],
 [1200,720,1840,1200,-29,-6,'park'],
 [2160,720,2800,1200,13,39,'slab'],
 [1200,2800,1840,3280,9,34,'tower'],
 [2160,2800,2800,3280,-12,-31,'park'],
 // Development follows the radial roads beyond the old centre.
 [1840,720,2160,1200,4,-14,'park'],
 [1840,2800,2160,3280,18,-7,'slab'],
 [286,344,702,720,15,32,'park'],[852,467,1138,730,-10,-14,'factory'],
 [1580,412,1950,720,10,-28,'park'],[2200,284,2540,720,30,15,'slab'],
 [3310,608,3670,890,-7,-7,'factory'],
 [435,3120,690,3456,6,6,'factory'],[775,3270,1200,3650,24,11,'park'],
 [1470,3280,1940,3512,-24,-7,'slab'],[2170,3280,2510,3660,-8,-8,'factory'],
 [3150,3180,3560,3536,-9,28,'court'],
 [667,1070,1040,1665,7,7,'factory'],[757,1680,1040,2100,-8,-8,'factory'],
 [498,2100,1040,2580,7,32,'slab'],[717,2668,1040,2956,-12,-12,'factory'],
 [3194,956,3506,1330,-6,-6,'factory'],[3160,1480,3620,2000,-31,-8,'court'],
 [3160,2080,3540,2640,13,13,'factory'],[3190,2760,3460,3000,-8,-8,'factory'],
 [1680,1200,1840,1520,-9,21,'tower'],
 // Transitions from the broad Varshavskoye corridor to the wooded
 // southwest, the lower eastern industrial bank and outer housing estates.
 [82,766,592,1164,-32,13,'court'],[160,1228,632,1500,33,-10,'slab'],
 [458,1530,732,1970,9,-18,'tower'],[125,2050,460,2340,-17,28,'park'],
 [480,2640,710,3080,21,2,'court'],[785,772,1036,1050,-11,18,'slab'],
 [1260,344,1546,706,-34,12,'court'],[1220,56,1760,328,-29,-9,'slab'],
 [1900,86,2130,675,8,16,'tower'],[3080,140,3495,572,-14,16,'factory'],
 [3620,804,3944,1200,12,-26,'tower'],[3652,1998,3956,2475,-14,14,'court'],
 [3500,2612,3900,3120,19,38,'slab'],[1250,3360,1460,3840,4,-21,'court'],
 [1610,3560,1930,3960,-9,12,'tower'],[2190,3710,2610,3950,-3,25,'park']
]
const covered=(x,y)=>zones.some(([l,t,r,b])=>x>l&&x<r&&y>t&&y<b)
function streets(roads){
 // Only the surviving sections of the old interior grid reach the new edges.
 const retained=[]
 for(const [s,w] of roads){
  const [[x,y],[u,v]]=s
  if(s.length!==2||w>=18||x!==u&&y!==v){retained.push([s,w]);continue}
  const horizontal=y===v,lo=horizontal?x:y,hi=horizontal?u:v
  const at=t=>horizontal?[t,y]:[x,t]
  const cuts=[lo,hi]
  for(const [l,t,r,b] of zones){
   for(const k of (horizontal?[l,r]:[t,b]))if(k>lo&&k<hi)cuts.push(k)
  }
  cuts.sort((a,b)=>a-b)
  let a=lo
  for(let j=1;j<cuts.length;j++){
   const k=cuts[j-1],z=cuts[j]
   if(k===z||!covered(...at((k+z)/2)))continue
   if(a<k)retained.push([[at(a),at(k)],w])
   a=z
  }
  if(a<hi)retained.push([[at(a),at(hi)],w])
 }
 roads.splice(0,roads.length,...retained)
 const add=(s,w=12)=>roads.push([s,w])
 // Inner orbital, with cut corners, the stadium bypass and a westbound spur.
 add([[1200,2000],[1260,1788],[1444,1600],[1520,1520],[1680,1520],[1774,1430],[1840,1270]],16)
 add([[2160,1270],[2352,1314],[2528,1435],[2680,1620],[2750,1840],[2800,2000]],16)
 add([[1200,2000],[1260,2176],[1368,2340],[1648,2586],[1840,2680]],16)
 add([[2160,2680],[2390,2610],[2530,2490],[2698,2284],[2800,2000]],16)
 // Northern and southern radial routes cross the orbital at different bearings.
 add([[400,400],[789,660],[1110,838],[1280,890],[1485,1200],[1520,1285]],14)
 add([[2800,720],[2700,935],[2525,1200],[2352,1314],[2160,1440]],12)
 add([[1200,3280],[1270,3070],[1440,2840],[1648,2586],[1840,2400]],13)
 add([[2800,3280],[2580,3140],[2430,2870],[2390,2610],[2400,2400]],14)
 // Local collectors have explicit intersections and retain open passages.
 add([[1200,1438],[1360,1404],[1520,1285]],9)
 add([[1200,1650],[1444,1600],[1680,1704],[1840,1680]],9)
 add([[1450,2000],[1504,1840],[1680,1704],[1680,1520]],9)
 add([[2160,1610],[2348,1588],[2528,1435],[2800,1378]],9)
 add([[2450,2000],[2406,1788],[2348,1588]],10)
 add([[2160,1814],[2406,1788],[2586,1835],[2750,1840],[2800,1840]],8)
 add([[1200,2114],[1420,2176],[1570,2214],[1840,2132]],10)
 add([[1420,2176],[1394,2334],[1264,2530],[1200,2730]],8)
 add([[2160,2535],[2390,2610],[2538,2644],[2800,2575]],9)
 add([[2400,2240],[2580,2204],[2698,2284],[2800,2330]],8)
 add([[1200,1046],[1495,955],[1672,910],[1840,720]],10)
 add([[2160,865],[2328,902],[2480,998],[2700,935],[2800,935]],9)
 add([[1200,2992],[1592,3054],[1840,3030]],9)
 add([[2160,3050],[2388,3000],[2580,3140],[2800,3050]],9)
 for(const [x,y,u,v,d,e,type] of zones){
  if(x>=1200&&u<=2800&&y>=720&&v<=3280)continue
  const middle=(y+v)/2,drop=(u-x)*Math.tan(rad(d))*.27
  add([[x,middle-drop],[x+(u-x)*.3,middle-drop],[u-(u-x)*.16,middle+drop],[u,middle+drop]],type==='factory'?9:7)
  const gate=type==='factory'?(x<2000?1040:3200):[400,1040,1200,1840,2000,2160,2800,3200,3600].reduce((a,b)=>Math.abs(b-(u+x)/2)<Math.abs(a-(u+x)/2)?b:a)
  const link=gate<x?[x,middle-drop]:[u,middle+drop]
  if(gate<x||gate>u)add([link,[gate,link[1]]],8)
  if(type!=='factory'){
   const end=[720,1200,2000,2800,3280].reduce((a,b)=>Math.abs(b-middle)<Math.abs(a-middle)?b:a)
   const mid=x+(u-x)*.3
   add([[mid,middle-drop],[mid-17,(middle+end)/2],[mid+12,end]],7)
  }
 }
}
// A separating-axis test for the solid lot, road strips and service yards.
function box(x,y,w,h,a=0){
 const c=Math.cos(a),s=Math.sin(a)
 return {x,y,w:w/2,h:h/2,c,s,rx:(Math.abs(c)*w+Math.abs(s)*h)/2,ry:(Math.abs(s)*w+Math.abs(c)*h)/2}
}
function hit(a,b,gap=0){
 const x=b.x-a.x,y=b.y-a.y
 if(Math.abs(x)>a.rx+b.rx+gap||Math.abs(y)>a.ry+b.ry+gap)return false
 const c=Math.abs(a.c*b.c+a.s*b.s),s=Math.abs(a.c*b.s-a.s*b.c)
 return Math.abs(x*a.c+y*a.s)<a.w+b.w*c+b.h*s+gap&&Math.abs(y*a.c-x*a.s)<a.h+b.h*c+b.w*s+gap&&
        Math.abs(x*b.c+y*b.s)<b.w+a.w*c+a.h*s+gap&&Math.abs(y*b.c-x*b.s)<b.h+a.h*c+a.w*s+gap
}
function index(){
 const ids=new Map(),items=[]
 function bins(b,pad,visit){
  for(let j=Math.floor((b.y-b.ry-pad)/72);j<=Math.floor((b.y+b.ry+pad)/72);j++)
   for(let i=Math.floor((b.x-b.rx-pad)/72);i<=Math.floor((b.x+b.rx+pad)/72);i++)
    if(visit(j*128+i))return true
  return false
 }
 return {items,add:b=>{items.push(b);bins(b,0,k=>{if(!ids.has(k))ids.set(k,[]);ids.get(k).push(b)})},
  intersects:(b,gap=0)=>bins(b,gap,k=>ids.get(k)?.some(a=>hit(a,b,gap)))}
}
// Solve the access roads *after* all buildings have been placed. Cost to
// the public network is shared by the entire city. A line-of-sight shortcut
// never crosses a facade or a reserved pitch. These drives are too narrow
// for the arterial speed bonus on the 20 m gameplay grid.
function access(roads,solids,sites,keepOut,draw,turn,rect,bayCars){
 const n=1000,s=4,dest=new Int32Array(n*n).fill(-1),queue=new Int32Array(n*n)
 const length=new Uint16Array(n*n)
 const spot=k=>[(k%n+.5)*s,(Math.floor(k/n)+.5)*s],node=([x,y])=>Math.floor(x/s)+n*Math.floor(y/s)
 const segment=([x,y],[a,b],r)=>box((x+a)/2,(y+b)/2,Math.hypot(a-x,b-y)+.05,r,Math.atan2(b-y,a-x))
 for(const o of solids){
  for(let j=Math.floor((o.y-o.ry-4)/s);j<=Math.floor((o.y+o.ry+4)/s);j++)
   for(let i=Math.floor((o.x-o.rx-4)/s);i<=Math.floor((o.x+o.rx+4)/s);i++){
    const k=i+n*j
    if(hit(o,box(...spot(k),.1,.1),2.8))dest[k]=-2
   }
 }
 let head=0,end=0
 const step=[-1,1,n,-n,-1-n,1+n,-n+1,n-1]
 for(const [seq] of roads)for(let j=1;j<seq.length;j++){
  const [x,y]=seq[j-1],[u,v]=seq[j],count=Math.max(1,Math.ceil(Math.hypot(u-x,v-y)/1.75))
  for(let t=0;t<=count;t++){
   const k=node([x+(u-x)*t/count,y+(v-y)*t/count])
   if(k>0&&k<n*n&&dest[k]===-1){dest[k]=k;queue[end++]=k}
  }
 }
 while(head<end){
  const k=queue[head++]
  if(k<=n||k>=n*n-n||k%n===0||k%n===n-1)continue
  for(const q of step){
   if(dest[k+q]!==-1)continue
   dest[k+q]=k;length[k+q]=length[k]+1;queue[end++]=k+q
  }
 }
 const lanes=[],runs=[],air=index(),entrances=[]
 for(const b of solids)air.add(b)
 // The first through drives belong to the most remote buildings. Later
 // entrances can join an actual projection on them, including on a curve.
 // Never use an unfinished link as someone else's way to the public road.
 const network=new Map(),bin=48
 function remember(a,b){
  const lo=Math.floor(Math.min(a[0],b[0])/bin),hi=Math.floor(Math.max(a[0],b[0])/bin)
  const top=Math.floor(Math.min(a[1],b[1])/bin),bottom=Math.floor(Math.max(a[1],b[1])/bin)
  const dx=b[0]-a[0],dy=b[1]-a[1],d2=dx*dx+dy*dy
  if(d2<.01)return
  const entry={x:a[0],y:a[1],dx,dy,d2}
  for(let v=top;v<=bottom;v++)for(let u=lo;u<=hi;u++){
   const k=u+128*v
   if(!network.has(k))network.set(k,[])
   network.get(k).push(entry)
  }
 }
 function nearest(p,limit,w){
  const [x,y]=p,u=Math.floor(x/bin),v=Math.floor(y/bin)
  let point,best=Math.min(bin,limit)**2
  for(let j=v-1;j<=v+1;j++)for(let i=u-1;i<=u+1;i++){
   const paths=network.get(j*128+i)
   if(!paths)continue
   for(const q of paths){
    const t=Math.min(1,Math.max(0,((x-q.x)*q.dx+(y-q.y)*q.dy)/q.d2))
    const a=q.x+q.dx*t,b=q.y+q.dy*t,d=(a-x)**2+(b-y)**2
    if(d>=best||air.intersects(segment(p,[a,b],w)))continue
    best=d;point=[a,b]
   }
  }
  return point
 }
 for(const [x,y,a,w,h,industrial] of sites){
  const c=Math.cos(a),f=Math.sin(a),half=Math.min(w/2+1,25)
  const pt=(u,v)=>[round(x+u*c-v*f),round(y+u*f+v*c)]
  let start,side,distance=1e6,entry
  for(const sign of [1,-1])for(const u of [0,-half*.72,half*.72]){
   const p=pt(u,sign*(h*.5+5.9)),k=node(p)
   if(dest[k]<0||length[k]>=distance||air.intersects(segment(p,spot(k),industrial?4.9:3.25)))continue
   start=p;side=sign;distance=length[k];entry=u
  }
  // A short side or a recessed side entrance can be the only possible
  // connection on the inside of a very acute corner.
  if(!start)for(const sign of [1,-1])for(let u=-half;u<=half;u+=2){
   const p=pt(u,sign*(h*.5+5.9)),k=node(p)
   if(dest[k]<0||length[k]>=distance||air.intersects(segment(p,spot(k),3.25)))continue
   start=p;side=sign;distance=length[k];entry=u
  }
  if(!start)continue
  const v=side*(h*.5+5.9),strip=industrial?4.9:3.6
  let l=entry,r=entry
  for(let t=entry-2;t>=-half;t-=2){
   if(air.intersects(segment(start,pt(t,v),strip+.25)))break
   l=t
  }
  for(let t=entry+2;t<=half;t+=2){
   if(air.intersects(segment(start,pt(t,v),strip+.25)))break
   r=t
  }
  if(r-l>=3){
   const path=[pt(l,v),pt(r,v)]
   lanes.push([path,strip])
   keepOut.add(segment(...path,strip+.8))
   for(let k=l+2;k<=r;k+=9){
    draw([pt(k,side*h*.49),pt(k,v)],1.6,'#c2b69f')
   }
   if(r-l>=10&&!industrial){
    const mid=(l+r)*.5
    turn(...pt(mid,v-3.2*side),a,()=>{
     rect(-4.5,-1.4,9,2.8,'#797c7a')
     for(let j=-4.5;j<=4.5;j+=1.5)rect(j,-1.4,.25,2.8,'#d3cbb3')
    })
    if((Math.round(x+y)&3)===0)bayCars.push([...pt(mid-.7,v-3.2*side),round(a+1.57),Math.floor(x)%6,Math.floor(x*y)%65535])
   }
  }
  entrances.push({start,industrial,distance})
 }
 // If the coarse lattice cuts the tip of an oblique building, route
 // around its corner in free space and rejoin a strictly downhill cell.
 function bend(p,k,w){
  const open=[{p,k,parent:null}],seen=new Set([k])
  for(let i=0;i<open.length&&i<192;i++){
   const prev=open[i]
   for(const d of step){
    const u=prev.k+d
    if(dest[u]<0||seen.has(u))continue
    const b=spot(u)
    if(air.intersects(segment(prev.p,b,w)))continue
    seen.add(u)
    const next={p:b,k:u,parent:prev}
    if(length[u]<length[k]){
     const via=[]
     for(let q=next;q.parent;q=q.parent)via.push(q.p)
     return [u,via.reverse()]
    }
    open.push(next)
   }
  }
  return null
 }
 let merged=0,unlinked=0,narrow=0
 entrances.sort((a,b)=>b.distance-a.distance)
 for(const {start,industrial} of entrances){
  let k=node(start)
  const path=[start]
  let width=industrial?4.9:3.25
  let done=false
  while(k!==dest[k]&&path.length<150){
   const p=path.at(-1),link=nearest(p,length[k]*s*.87,width)
   if(link){
    if(Math.hypot(p[0]-link[0],p[1]-link[1])>.25)path.push(link)
    merged++;done=true;break
   }
   let next=dest[k],q=-1
   // Look around a bend before giving up on an acute corner.
   for(let t=0;t<10;t++){
    if(!air.intersects(segment(p,spot(next),width)))q=next
    if(next===dest[next]||nearest(spot(next),s*.9,width))break
    next=dest[next]
   }
   if(q<0){
    const by=bend(p,k,width)
    if(by){k=by[0];path.push(...by[1]);continue}
    if(width>2.25){width=2.25;narrow++;continue}
    break
   }
   path.push(spot(q))
   k=q
  }
  if(!done&&k!==dest[k]){unlinked++;continue}
  if(path.length<2)continue
  runs.push([path,width])
  for(let i=1;i<path.length;i++){
   remember(path[i-1],path[i])
   keepOut.add(segment(path[i-1],path[i],width+.65))
  }
 }
 if(unlinked)throw Error('driveway disconnected at a building corner')
 const all=[...runs,...lanes]
 for(const [p,w] of all)draw(p,w+1.6,'#a59f8f')
 for(const [p,w] of all)draw(p,w,'#545859')
 for(const [p,w] of all)draw(p,w-.85,'#71736c')
 for(const [p,w] of lanes)draw(p,w*.24,'#8e8a7650')
 console.log('residential and service drives',lanes.length,'links',runs.length,'merged',merged,'narrow',narrow,'short landings',unlinked,'pedestrian only',sites.length-entrances.length)
}
function place({precincts,canopy,g,roads,objects,points,block,paint,line,oval,rect,house,prop,tree,car,bayCars,rand,pick}){
 streets(roads)
 const fixed=index(),walls=index(),trees=index(),drives=index(),sites=[],grounds=[]
 for(const [seq,w] of roads){
  for(let j=1;j<seq.length;j++){
   const [x,y]=seq[j-1],[u,v]=seq[j],a=Math.atan2(v-y,u-x)
   const b=box((x+u)/2,(y+v)/2,Math.hypot(u-x,v-y)+w,w,a)
   fixed.add(b)
  }
 }
 for(const [x,y,k,v,w,h,z,yaw] of objects)if(k===1||k===3)walls.add(box(x,y,w,h,yaw))
 for(const [x,y] of points)fixed.add(box(x,y,53,53))
 const local=(x,y,a)=>(u,v)=>[round(x+u*Math.cos(a)-v*Math.sin(a)),round(y+u*Math.sin(a)+v*Math.cos(a))]
 const turn=(x,y,a,draw)=>{g.save();g.translate(x,y);g.rotate(a);draw();g.restore()}
 const lane=(p,w=1.4,col='#b3af9d')=>line(p,w,col)
 let buildings=0
 // A winding collector, pedestrian shortcuts and an actual sports ground
 // give the enclosed gardens a direction even at tactical scale.
 function pitch(x,y,a){
  const b=box(x,y,29,17,a)
  if(walls.intersects(b,3)||fixed.intersects(b,3))return
  fixed.add(b);grounds.push(b)
  turn(x,y,a,()=>{
   rect(-14,-8,28,16,'#c1ae91')
   rect(-13,-7,26,14,rand()<.5?'#737e5a':'#985f4e')
   g.strokeStyle='#d7cfb5';g.lineWidth=.45;g.strokeRect(-12,-6,24,12)
   g.strokeRect(-12,-3.5,4,7);g.strokeRect(8,-3.5,4,7)
   line([[0,-6],[0,6]],.45,'#d7cfb5')
   g.beginPath();g.arc(0,0,2.4,0,Math.PI*2);g.stroke()
  })
 }
 function plant(x,y,zone){
  if(x<zone[0]+6||y<zone[1]+6||x>zone[2]-6||y>zone[3]-6)return
  const b=box(x,y,2.2,2.2)
  if(walls.intersects(b,1.2)||fixed.intersects(b,.9)||trees.intersects(b,.4))return
  trees.add(b)
  tree(x,y,pick([6,9,11,12,15,18,19,21]))
 }
 function lot(zone,x,y,w,h,z,a,style,space=4){
  const b=box(x,y,w,h,a)
  const margin=(zone[1]<720||zone[3]>3280||zone[0]<1200||zone[2]>2800)?
    .17*(zone[2]-zone[0])*Math.pow(Math.abs((y-zone[1])/(zone[3]-zone[1])-.5)*2,3):0
  if(x-b.rx<zone[0]+5+margin||x+b.rx>zone[2]-5-margin)return false
  if(x-b.rx<zone[0]+5||x+b.rx>zone[2]-5||y-b.ry<zone[1]+5||y+b.ry>zone[3]-5)return false
  if(fixed.intersects(b,3.1)||walls.intersects(b,space))return false
  if(!house(x,y,w,h,z,style,a))return false
  walls.add(b);buildings++
  sites.push([x,y,a,w,h,style>=18])
  turn(x,y,a,()=>{
   rect(-w*.5-1.55,-h*.5-1.55,w+3.1,h+3.1,'#b6b2a6')
   rect(-w*.5-.4,-h*.5-.4,w+.8,h+.8,'#535454')
  })
  return true
 }
 function court(zone,x,y,angle,type){
  const a=rad(angle),at=local(x,y,a)
  const face=pick([9,10]),high=pick([15,19,21,25]),low=pick([7,8,11,13])
  const rows=[]
  const build=(dx,dy,w,h,z,skew=0,style=face)=>{
   const [px,py]=at(dx,dy),yaw=a+rad(skew)
   if(lot(zone,px,py,w,h,z,yaw,style,3.8))rows.push([px,py,yaw,w,h])
  }
  if(type==='factory'){
   const width=pick([34,44,48])
   for(let i=-1;i<=1;i++){
    build(-24,i*25,width,15,pick([5,6,9]),0,pick([18,19,20,21,22,23,24,25]))
    build(27,i*25+(i===0?4:0),29,13,7,0,pick([18,19,22,25]))
   }
  }else if(type==='court'){
   // Connected rhythm, interrupted at the two garden entrances. A shorter
   // arm opens toward a public path instead of closing the fourth side.
   const sign=rand()<.5?1:-1
   build(-16*sign,-33,43,7,high)
   build(24*sign,-23,31,7,high,33*sign)
   build(40*sign,13,32,7,low,90)
   build(-47*sign,-6,26,7,low,90)
   build(-30*sign,25,32,7,high,25*sign)
   build(7*sign,33,13,12,high+6,0,9)
  }else if(type==='tower'){
   for(let i=0;i<3;i++)build(-39+i*36,-27+13*(i%2),12,12,high+6+2*(i%2),0,i===1?10:9)
   build(-32,21,35,7,low)
   build(20,23,45,8,low)
  }else if(type==='park'){
   build(-32,-22,37,7,low)
   build(24,-28,32,7,low)
   build(-36,17,12,12,high)
   build(20,23,30,8,low,0,8)
  }else{
   const sign=rand()<.5?-1:1
   const skew=pick([0,0,6])*sign
   for(let j=0;j<4;j++)build(-43+j*28,sign*((j%2)*14-7),pick([36,48,52]),7.5,(j<3?high:low),90+skew)
   build(0,36,22,7,6,0,8)
  }
  if(!rows.length)return
  // Draw the access paths in world space; the ground pad lines up with
  // each rotated facade and all painted stems end outside the solid wall.
  for(const [u,v,b,w,h] of rows){
   const pt=local(u,v,b)
   const side=rand()<.5?-1:1
   const end=pt((rand()-.5)*w*.75,h*.5+5.4)
   const dest=at(0,0)
   const join=box((end[0]+x)*.5,(end[1]+y)*.5,Math.hypot(end[0]-x,end[1]-y),1.,Math.atan2(y-end[1],x-end[0]))
   if(!walls.intersects(join)&&!fixed.intersects(join))lane([end,dest],1.12,'#b0ab91')
   if(type==='factory'){
    if(rand()<.44)car(...pt(w*.33,h*.5+3.2),b)
    continue
   }
   for(let k=0;k<Math.floor(w/7);k++){
    const t=pt(-w*.49+k*7.5+rand()*3,-h/2-3-rand()*2)
    plant(...t,zone)
   }
   if(rand()<.23)car(...pt(w*.23*side,h*.5+5.8),b)
  }
  if(rows.length>2&&type!=='factory'){
   if(type==='court'||type==='park')pitch(x,y,a)
   for(let t=0;t<(type==='park'?25:10);t++)plant(...at(rand()*78-39,rand()*60-30),zone)
  }
 }
 for(const z of zones){
  const [l,t,r,b,d,e,mode]=z
  const w=r-l,h=b-t
  const industry=mode==='factory'
  const tone=industry?pick(['#7d7874','#858179']):pick(['#85836e','#888b72','#81826e','#7f8867'])
  if(t>=720&&b<=3280&&l>=1200&&r<=2800)block(l+1,t+1,w-2,h-2,3,tone)
  else {
   // Terraced edges follow a stepping tree line, leaving planted corners.
   for(let v=t;v<b;v+=8){
    const bias=Math.pow(Math.abs((v-t)/h-.5)*2,3)
    const x0=l+Math.floor(5+bias*w*(.10+.11*Math.sin(t*.029))+7*Math.sin(v*.035))
    const x1=r-Math.floor(6+bias*w*(.16+.08*Math.cos(l*.012))+8*Math.sin(v*.029))
    rect(x0,v,x1-x0,8.1,tone)
    paint(x0,v,x1-x0,8,3)
   }
  }
  g.save();g.beginPath();g.rect(l+1,t+1,w-2,h-2);g.clip()
  // Soft boundaries between planted lawns, sand, worn concrete and verge.
  for(let n=0;n<w*h/520;n++){
   const x=l+w*rand(),y=t+h*rand()
   oval(x,y,rand()*26+4,rand()*17+4,industry?pick(['#bfb8a623','#604f4033']):pick(['#61724052','#afa27449','#6578494a','#d3ceab2d']))
  }
  if(!industry){
   for(let n=0;n<Math.round(w*h/13000);n++){
    const x=l+w*rand(),y=t+h*rand()
    lane([[x,y],[x+13+rand()*22,y+rand()*9],[x+64,y+rand()*55]],1.05,'#bab28d')
   }
  }
  g.restore()
 }
 // Reserve the two visually distinctive ends of the west green and the
 // diagonal rows north of the river before a smaller block can consume them.
 for(const [i,x,y,d,style] of [[1,1341,1823,-9,'court'],[1,1664,1882,-9,'court'],[1,1566,1750,-43,'slab'],
     [2,2625,1320,34,'slab'],[3,2296,1900,-6,'tower'],[5,1535,2605,41,'court'],[7,2614,2532,-31,'court']])
    court(zones[i],x,y,d,style)
 for(const z of zones){
  const [l,t,r,b,d,e,mode]=z
  const cx=(l+r)/2,cy=(t+b)/2
  const width=r-l,height=b-t
  const industry=mode==='factory'
  // One family of axes per side. Each compound is aligned with its
  // neighbours, with three openings in the row for foot and service access.
  const dx=industry?119:123,dy=industry?90:108
  for(let j=-Math.ceil(height/180)-1;j<=Math.ceil(height/180)+1;j++){
   for(let i=-Math.ceil(width/180)-1;i<=Math.ceil(width/180)+1;i++){
    const angle=i+.64*j<0?d:e
    const at=local(cx,cy,rad(angle))
    const [x,y]=at(i*dx+(j%2)*18,j*dy+(i%2)*8)
    if(x<l-20||x>r+20||y<t-20||y>b+20)continue
    const shape=industry?mode:pick([mode,mode,mode,'slab','park','tower','court'])
    court(z,x,y,angle,shape)
   }
  }
  // Plant shorter blocks into the remaining triangular spaces beside
  // angled avenues. Leave schools and paths as actual open ground.
  if(industry){
   // Tanks and loading bays occupy the free ends of service yards.
   for(let i=0;i<16;i++){
    const x=l+24+rand()*(width-48),y=t+24+rand()*(height-48)
    const pad=box(x,y,25,14)
    if(fixed.intersects(pad,3)||walls.intersects(pad,3))continue
    fixed.add(pad)
    rect(x-12,y-7,24,14,'#555859')
    for(const u of [-8,0,8]){
     prop(x+u,y,3,0,5,5,6)
     walls.add(box(x+u,y,5,5))
    }
   }
  }
  const count=Math.round(width*height/(industry?1800:1400))
  for(let i=0;i<count;i++){
   const x=l+rand()*width,y=t+rand()*height
   const a=rad(x-cx+.64*(y-cy)<0?d:e)
   const narrow=rand()<.45
   const w=industry?29:narrow?11:pick([18,24,32]),h=industry?14:narrow?11:7
   const style=industry?pick([19,20,21,22,24,25]):narrow?pick([3,5,6,7,9,9,10]):pick([4,8,9,10,10,16])
   const rise=industry?7:style===9||style===10?(narrow?pick([14,17,22,30]):pick([7,10,12])):pick([4,5,6])
   lot(z,x,y,w,h,rise,a,style,9)
  }
  if(!industry)for(let i=0;i<width*height/380;i++){
   const x=l+rand()*width,y=t+rand()*height
   if(mode==='park'&&i%3===0)for(let j=0;j<7;j++)plant(x+rand()*21-10,y+rand()*17-8,z)
   else plant(x,y,z)
  }
 }
 // Add short street walls along free sections of the orbital and radial
 // roads. Reserve the whole parcel before inserting the individual houses.
 let ribbons=0
 for(const [path,width] of roads){
  if(width<8||width>19)continue
  for(let j=1;j<path.length;j++){
   const [x0,y0]=path[j-1],[x1,y1]=path[j],len=Math.hypot(x1-x0,y1-y0)
   if(len<104)continue
   const axis=Math.atan2(y1-y0,x1-x0),at=local(x0,y0,axis)
   for(let i=0,t=47;t<len-35;t+=82,i++){
    const side=(i+j)%2?1:-1
    const [x,y]=at(t,side*(width*.5+8.75))
    if(x<450||x>2770||y<620||y>3420||Math.abs(x-1080)<62)continue
    const ward=zones.find(([l,t,r,b])=>x>l&&x<r&&y>t&&y<b)
    if(!ward||ward[6]==='factory'||points.some(([a,b])=>Math.hypot(a-x,b-y)<72))continue
    const a=axis+(side>0?Math.PI:0),street=local(x,y,a)
    const reserve=box(x,y,42,9,a)
    if(fixed.intersects(reserve,2.1)||walls.intersects(reserve,4.5))continue
    const [u,v]=street(0,5.75)
    turn(x,y,a,()=>rect(-20,-5.4,40,13.7,'#bdb3a4'))
    precincts.plots.push([u,v,Math.cos(a),Math.sin(a),19.5,1.8,i%2?2:1])
    for(let k=-1;k<=1;k++){
     const [px,py]=street(k*13,0)
     if(!house(px,py,12.96,8,k===0?12:10,11,a))throw Error('incomplete frontage')
     walls.add(box(px,py,12.96,8,a))
    }
    for(const k of [-1,1])precincts.retail.push([...street(k*12.2,5.72),4,0,a])
    precincts.groups.push([x,y,3,a]);ribbons++
   }
  }
 }
 console.log('radial shopping terraces',ribbons)
 g.save();g.lineJoin='round';g.lineCap='round'
 access(roads,walls.items.concat(grounds),sites,drives,lane,turn,rect,bayCars)
 g.restore()
 // Streetside shelter belts and the planted sides of long apartment rows.
 // Keep species and spacing coherent within a row. A private sequence lets
 // the visual treatment evolve without moving any streets or buildings.
 let seed=53629
 const roll=()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296)
 let planted=0
 for(const [x,y,a,w,h,industry] of sites){
  if(industry||roll()>.78)continue
  const pt=local(x,y,a),sign=roll()<.5?1:-1
  for(const face of [sign,-sign]){
   const v=face*(h*.5+8+roll()*3)
   const species=[6,9,11,12,15,18,19,21][Math.floor(roll()*8)]
   let row=0
   for(let u=-w*.5+1;u<w*.5;u+=4.4+roll()*2.6){
    const [px,py]=pt(u,v+roll()*1.5-.75)
    const lot=box(px,py,2.8,2.8)
    if(fixed.intersects(lot,1.)||walls.intersects(lot,2.)||drives.intersects(lot,1.)||trees.intersects(lot,.85))continue
    if(!covered(px,py))continue
    trees.add(lot)
    canopy(px,py,species,4.2+roll()*3.)
    oval(px,py,2.6+roll()*2.,2.1+roll()*1.7,'#536b3d5c')
    row++;planted++
   }
   if(row>=3)break
  }
 }
 console.log('new planted rows',planted)
 console.log('oblique buildings',buildings,'microdistricts',zones.length)
 const clear=(x,y,pad)=>!walls.intersects(box(x,y,.1,.1),pad)
 clear.pitches=grounds.map(b=>[b.x,b.y,Math.atan2(b.s,b.c)])
 clear.add=(x,y,w,h)=>walls.add(box(x,y,w,h))
 clear.drive=(x,y,r=.5)=>drives.intersects(box(x,y,2*r,2*r))
 return clear
}
module.exports={covered,place,box,hit,index,zones}
