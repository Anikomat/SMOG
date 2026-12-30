'use strict'
// Only the visual alignments, in the painter's source coordinates. Do not
// use the centre lines as a shortcut through the simulation's road network.
// This function also runs in the portable map generator.
module.exports=function groundChart(roads,parcels,extent,rails=[]){
 const paths=[],plots=[]
 const quantize=x=>Math.round(x*1024)/1024
 const line=(type,points)=>{
  let offset=0
  for(let i=1;i<points.length;i++){
   const [x,y]=points[i-1],[u,v]=points[i],d=Math.hypot(u-x,v-y)
   if(d>.01&&Math.max(x,u)>=-6&&Math.min(x,u)<=extent+6&&Math.max(y,v)>=-6&&Math.min(y,v)<=extent+6)
    paths.push([x,y,u,v,type,offset].map(quantize))
   offset+=d
  }
 }
 for(const road of roads)line(road.main,road.a)
 for(const way of rails)line(3,way)
 for(const [x,y,c,s,w,h,crop] of parcels){
  if(x+w+h<0||y+w+h<0||x-w-h>extent||y-w-h>extent)continue
  plots.push([x,y,c,s,w,h,crop].map(quantize))
 }
 return {version:1,industrial:rails.length>0,paths,plots}
}
