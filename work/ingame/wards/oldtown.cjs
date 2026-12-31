'use strict'
// Historic residential streets. Source distances are 2.5 metres.
// The lot's local +Y faces the street. Courtyards remain accessible at the ends.
module.exports = function oldtown({lots,place,pave,free}) {
  const radii=[.70,.82,.65,.86,.72,.62]
  let count=0
  for(const {x,y,w,d,a=0,id=0,style=0} of lots) {
    const c=Math.cos(a),s=Math.sin(a)
    const point=(u,v)=>[x+c*u-s*v,y+s*u+c*v]
    const seed=Math.abs(Math.floor(x*31+y*17+id*13))
    const put=(u,v,k,turn=0)=>{
      const [px,py]=point(u,v)
      if(place(px,py,30+k,a+turn,radii[k]))count++
    }
    // Try one continuous sidewalk first. If a road crosses the frontage,
    // retain the two longer sections on either side of the intersection.
    const walk=(u,span)=>{
      if(span<1.8)return false
      const [px,py]=point(u,d/2+1.22)
      for(const du of [-.44,0,.44]){
        const [qx,qy]=point(u+du*span,d/2+1.22)
        if(!free(qx,qy,.12))return false
      }
      return pave(px,py,span,1.9,seed%3===0?1:0,a)!==false
    }
    if(!walk(0,w)){
      walk(-w/4,w/2)
      walk(w/4,w/2)
    }
    // Ornamental bollards and cast iron lanterns flank the doors.
    if(w>=4) {
      put(-w/2+.9,d/2+1.45,0)
      put(w/2-.9,d/2+1.45,0)
      if(seed%3!==0)put(-w/2+.9,d/2+3.65,1)
    }
    // A small number of service entrances receive a cellar grate and bins.
    // Keep a generous central route between the back door and the courtyard.
    for(const side of [-1,1]){
      const u=side*Math.max(.9,w/2-1.2)
      if(w>=8&&(seed+(side>0?1:0))%3===0)put(side*(w/2-3.2),d/2+1.22,2)
      if((seed+(side>0?2:0))%4===0)put(u,-d/2-1.65,4,Math.PI)
    }
    // Small planted courts have a seat and an iron planter at one edge.
    if(w>5&&seed%3===0){
      put(-w/2-1.35,-d*.15,3,Math.PI/2)
      put(-w/2-1.35,d*.18,5,Math.PI/2)
    }
    if(w>6&&seed%5===0)put(w/2-1.1,d/2+2.9,5)
  }
  return {lots:lots.length,placed:count}
}
