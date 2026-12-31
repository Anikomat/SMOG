'use strict'
// Citywide authoring pass. Source coordinates are 2.5 m, angles in radians.
// Preserve the original random stream, building IDs and tactical road graph.
const {box,index,zones}=require('./moscow_blocks.cjs')
const round=x=>Math.round(x*100)/100
const cell=(x,y)=>Math.floor(x/200)+Math.floor(y/200)*20
const palette=['#9a9890','#b7b3a6','#a77b68','#606163','#798956','#656664']
module.exports=function survey({ramps,yards,objects,street,precincts,grid,openGround,points,roads,axis,half,house,prop,g,rect,line}){
 const tiles=Array.from({length:400},()=>({houses:0,trees:0,water:0,props:0,layers:0}))
 const occupied=index(),lanes=index(),facilities=index()
 const groups={},lots=[],retail=precincts.retail,plots=precincts.plots
 for(let y=0;y<500;y++)for(let x=0;x<500;x++){
  if(grid[y*500+x]===5)tiles[cell(x*8,y*8)].water++
 }
 const register=(record,id)=>{
  const [x,y,k,style,w,d,h,a=0]=record
  const tile=tiles[cell(x,y)]
  if(k===1){
   lots.push({x,y,w,d,h,style,a,id})
   tile.houses++
  }
  if(k===0)tile.trees++
  const trunk=.97+Math.min(1.3,w*.23)
  occupied.add(k===0?box(x,y,trunk,trunk):box(x,y,w,d,a))
 }
 objects.forEach(register)
 for(const [x,y] of [[1600,1440],[2320,2320]])facilities.add(box(x,y,136,136))
 for(const [x,y] of points)facilities.add(box(x,y,18,18))
 for(const [x,y,a] of openGround.pitches)facilities.add(box(x,y,32,20,a))
 for(const [x,y,a] of street)occupied.add(box(x,y,2,1.3,a))
 for(const [x,y,kind,_,a] of retail){
  const r=kind===13?2:kind===0?1:.76
  occupied.add(box(x,y,2*r,2*r,a))
  tiles[cell(x,y)].props++
 }
 for(const [seq,w] of roads)for(let i=1;i<seq.length;i++){
  const [x,y]=seq[i-1],[u,v]=seq[i]
  lanes.add(box((x+u)/2,(y+v)/2,Math.hypot(u-x,v-y)+w+2,w+4.2,Math.atan2(v-y,u-x)))
 }
 for(const [x,lo,hi] of yards)lanes.add(box(x,(lo+hi)/2,46,hi-lo+6))
 const ready=(b,r)=>b.x>b.rx+3&&b.y>b.ry+3&&b.x+b.rx<3997&&b.y+b.ry<3997&&
  Math.abs(b.x-axis(b.y))>half(b.y)+9+2*b.ry+b.rx&&
  !lanes.intersects(b)&&!facilities.intersects(b)&&!occupied.intersects(b,.15)&&!openGround.drive(b.x,b.y,r)
 function free(x,y,r=1){
  if(![x,y,r].every(Number.isFinite)||r<=0)throw Error('invalid placement')
  return ready(box(round(x),round(y),2*r,2*r),r)
 }
 let current
 function place(x,y,kind,angle=0,r=1){
  if(!Number.isInteger(kind)||kind<0||kind>57||!Number.isFinite(angle))throw Error('unknown prop '+kind)
  x=round(x);y=round(y)
  if(!free(x,y,r)||ramps.intersects(box(x,y,2*r,2*r)))return false
  retail.push([x,y,kind,Math.abs(Math.floor(37*x+17*y))%5,angle])
  occupied.add(box(x,y,2*r,2*r))
  tiles[cell(x,y)].props++
  current.placed++
  return true
 }
 function pave(x,y,w,d,mat,angle=0,railApron=false){
  if(![x,y,w,d,angle].every(Number.isFinite)||w<=0||d<=0||w>100||d>100||!palette[mat])throw Error('invalid plot '+[x,y,w,d,mat])
  const b=box(x,y,w,d,angle)
  if(x<b.rx||y<b.ry||x+b.rx>=4000||y+b.ry>=4000||Math.abs(x-axis(y))<=half(y)+b.rx+b.ry*2||(!railApron&&lanes.intersects(b))||facilities.intersects(b))return false
  plots.push([round(x),round(y),Math.cos(angle),Math.sin(angle),round(w/2),round(d/2),mat])
  g.save();g.translate(x,y);g.rotate(angle);rect(-w/2,-d/2,w,d,palette[mat]);g.restore()
  tiles[cell(x,y)].layers++
  current.plots++
  return true
 }
 const begin=(name,n)=>{current=groups[name]={lots:n,placed:0,plots:0,first:retail.length}}
 const core=l=>l.x>=1200&&l.x<=2800&&l.y>=1200&&l.y<=2800
 // Keep the existing bays and services, converting the low old-town
 // street walls on both sides of the centre to stucco and mansard roofs.
 for(const l of lots){
  if(!core(l)||l.h<7||l.h>10||![8,9,10].includes(l.style))continue
  if((l.x<1850||l.x>2170)&&Math.abs(l.y-2000)>450)continue
  if(l.style===8&&l.id%2)continue
  objects[l.id][3]=l.style=13
 }
 const passes=[
  ['industry',lots.filter(l=>l.style>=18)],
  ['oldtown',lots.filter(l=>l.style<18&&core(l))],
  ['suburb',lots.filter(l=>l.style<18&&!core(l))]
 ]
 begin('terminals',0)
 const building=(x,y,w,d,h,style,a=0)=>{
  const b=box(x,y,w+2.8,d+2.8,a)
  if(!ready(b,Math.max(w,d)*.5+1)||!house(x,y,w,d,h,style,a))return false
  register(objects.at(-1),objects.length-1)
  current.lots++
  return true
 }
 const plant=(x,y,kind=10,z=6.2)=>{
  if(!free(x,y,1.32)||ramps.intersects(box(x,y,1.6,1.6)))return false
  prop(x,y,0,kind,z*.6,z*.6,z)
  register(objects.at(-1),objects.length-1)
  return true
 }
 const services={building,plant,free,place,pave,roads,yards}
 const roadsides=require('./wards/terminals.cjs')(services)
 begin('avenues',0)
 require('./wards/arterial.cjs')(services)
 for(const [name,selection] of passes){
  begin(name,selection.length)
  require('./wards/'+name+'.cjs')({lots:selection,free,pave,place})
 }
 // Low-rise settlements face a real road. The gate and footpath have a
 // continuous clear strip; protect the original drive and through traffic.
 begin('cottages',0)
 for(const [seq,w] of roads){
  if(w>15||seq.length>20)continue
  for(let j=1;j<seq.length;j++){
   const [x,y]=seq[j-1],[u,v]=seq[j]
   const a=Math.atan2(v-y,u-x),length=Math.hypot(u-x,v-y)
   for(let t=40;t<length-28;t+=118){
    const sign=(Math.floor(t/118)+j+Math.round(x+y))%2?1:-1
    for(const side of [sign,-sign]){
     const yaw=side>0?a+Math.PI:a
     const loc=(s,o)=>[round(x+Math.cos(a)*s-Math.sin(a)*side*o),round(y+Math.sin(a)*s+Math.cos(a)*side*o)]
     const [cx,cy]=loc(t,w/2+15)
     if(cx<38||cy<38||cx>3962||cy>3962||cx>1000&&cx<3200&&cy>700&&cy<3300)continue
     if(tiles[cell(cx,cy)].houses>=9||Math.abs(cx-axis(cy))<half(cy)+62)continue
     const cluster=[]
     for(const ds of [-19.5,-6.5,6.5,19.5]){
      const [px,py]=loc(t+ds,w/2+14)
      const [gx,gy]=loc(t+ds,w/2+10.8)
      if(!ready(box(gx,gy,11.5,16,yaw),9)||grid[(px>>3)+(py>>3)*500]===2)continue
      cluster.push([ds,px,py])
     }
     if(cluster.length<2)continue
     for(const [ds,px,py] of cluster){
      if(!house(px,py,8.4,6.4,4.8,12,yaw))continue
      register(objects.at(-1),objects.length-1)
      current.lots++
      const at=(dx,o)=>loc(t+ds+dx,w/2+o)
      pave(...at(0,7),10.8,6.8,4,yaw)
      pave(...at(0,7),1.45,7,1,yaw)
      line([at(0,11),at(0,.6)],1.15,'#b7af92')
      for(const side of [-1,1]){
       place(...at(side*3.4,4.1),42,yaw,1.65)
       place(...at(side*4.2,8.1),12,yaw,1.)
      }
      place(...at(2.1,8.6),43,yaw,.72)
     }
    }
   }
  }
 }
 begin('roadsides',0)
 roadsides()
 // Survey every half-kilometre square, including the unbuilt landscape.
 begin('landscape',0)
 require('./wards/landscape.cjs')({tiles,free,place,pave,grid,axis,half,roads,line})
 const counts=Array(58).fill(0)
 for(const row of retail)counts[row[2]]++
 if(counts.includes(0))throw Error('unplaced prop types '+counts.map((v,i)=>v?'':i).filter(v=>v!==''))
 const districts=zones.map(([x,y,u,v,,,type])=>[x,y,u,v,type,retail.filter(([a,b])=>a>=x&&a<u&&b>=y&&b<v).length])
 console.log('survey groups',groups,'sectors',districts.filter(r=>r[5]).length,'cells with buildings / added props',tiles.filter(t=>t.houses).length,tiles.filter(t=>t.props).length)
 return {groups,tiles,districts,counts}
}
