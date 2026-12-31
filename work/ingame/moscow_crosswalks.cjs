'use strict'
// Derive individual curb-to-curb strips from the arms that actually exist.
// The end cap of a terminating road is never used as a paint contour.
module.exports=function crosswalks(roads,line){
 const segments=[],walks=[],seen=new Set()
 for(const [seq,w] of roads)for(let i=1;i<seq.length;i++){
  const [x,y]=seq[i-1],[u,v]=seq[i],d=Math.hypot(u-x,v-y)
  if(d>.001)segments.push({x,y,dx:(u-x)/d,dy:(v-y)/d,d,r:w/2,seq})
 }
 function arm(a,b,t,sine){
  for(const sign of [-1,1]){
   const u=a.dx*sign,v=a.dy*sign
   const reach=(sign>0?a.d-t:t)
   const edge=(b.r+Math.abs(u*b.dx+v*b.dy)*a.r)/sine
   if(reach<edge+4.1)continue
   const x=a.x+a.dx*t+u*(edge+1.65),y=a.y+a.dy*t+v*(edge+1.65)
   const id=[Math.round(x/2),Math.round(y/2),Math.round(u),Math.round(v)].join(',')
   if(seen.has(id))continue
   seen.add(id)
   const at=(d,q)=>[x-v*d+u*q,y+u*d+v*q]
   walks.push([x,y,u,v,a.r])
   for(let k=.4;k<a.r-.24;k+=.86)for(const f of [-1,1])line([at(f*k,-.91),at(f*k,.91)],.43,'#dad6c4')
   line([at(-a.r+.44,1.68),at(-.3,1.68)],.2,'#cbc8b6')
  }
 }
 for(let i=0;i<segments.length;i++){
  const a=segments[i]
  for(let j=0;j<i;j++){
   const b=segments[j]
   if(a.seq===b.seq||Math.min(a.r,b.r)<3.45)continue
   const det=a.dx*b.dy-a.dy*b.dx
   if(Math.abs(det)<.78)continue
   const x=b.x-a.x,y=b.y-a.y
   const t=(x*b.dy-y*b.dx)/det,h=(x*a.dy-y*a.dx)/det
   if(t<-.001||t>a.d+.001||h<-.001||h>b.d+.001)continue
   arm(a,b,t,Math.abs(det))
   arm(b,a,h,Math.abs(det))
  }
 }
 return walks
}
