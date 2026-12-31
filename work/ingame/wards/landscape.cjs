'use strict'
// Natural margins. Retain unbuilt land, mark woodland entrances and add
// groups of downed timber, low brush and exposed rock on dry ground.
module.exports=function landscape({tiles,place,free,grid,axis,half,roads}){
 let seed=417105
 const roll=()=>((seed=Math.imul(1664525,seed)+1013904223>>>0)/4294967296)
 const soil=(x,y)=>grid[(x>>3)+(y>>3)*500]
 for(let id=0;id<tiles.length;id++){
  const t=tiles[id],ox=id%20*200,oy=Math.floor(id/20)*200
  const forest=t.trees>130
  const count=t.houses>8?2:forest?26:t.water>120?10:13
  let n=0
  for(let i=0;i<count*8&&n<count;i++){
   const x=ox+12+roll()*176,y=oy+12+roll()*176
   const type=soil(x,y)
   if(type!==0&&type!==2||Math.abs(x-2000)<168&&Math.abs(y-2000)<225)continue
   const a=roll()*Math.PI*2
   const kind=type===2&&roll()<.56?44:(roll()<.38?45:47)
   if(!place(x,y,kind,a,1.5))continue
   for(let j=0;j<2+Math.floor(roll()*4);j++){
    const xx=x+(roll()-.5)*12,yy=y+(roll()-.5)*10
    if(soil(xx,yy)!==type)continue
    place(xx,yy,j%3===1?45:47,a+roll()*1.3,1.)
   }
   n++
  }
 }
 // Trail boards face the path, with a seat in the clearing beside them.
 for(const [seq,w] of roads){
  if(w>12||seq.length>25)continue
  for(let i=1;i<seq.length;i++){
   const [x,y]=seq[i-1],[u,v]=seq[i],a=Math.atan2(v-y,u-x)
   const c=Math.cos(a),s=Math.sin(a)
   for(let d=23;d<Math.hypot(v-y,u-x)-12;d+=65){
    for(const sign of [1,-1]){
     const px=x+d*c-sign*(w/2+5)*s,py=y+d*s+sign*(w/2+5)*c
     if(soil(px,py)!==2||!free(px,py,1.3))continue
     const yaw=sign===1?a+Math.PI:a
     place(px,py,46,yaw,1.3)
     place(px+3*c,py+3*s,7,yaw,.96)
     break
    }
   }
  }
 }
}
