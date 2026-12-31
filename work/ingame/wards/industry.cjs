'use strict'
// Industrial service courts. All distances here are in the map's 2.5 m units.
// The long loading face is local +Y, consistent with the source lot rotation.
module.exports = function industry({lots,place,pave,free}) {
  const counts = Array(6).fill(0)
  let attempts=0, paved=0
  for (const lot of lots) {
    const {x,y,w,d,a=0,id=0}=lot
    if(lot.style===23&&d>w*3)continue // Stadium service wings.
    const c=Math.cos(a), s=Math.sin(a)
    const point=(u,v)=>[x+c*u-s*v,y+s*u+c*v]
    const seed=Math.abs(Math.floor(x*73+y*137+(Number(id)||0)*19))
    const put=(u,v,k,ang=0)=>{
      const [px,py]=point(u,v)
      const radii=[.65,1.18,.82,.85,1.32,.70]
      attempts++
      if(!place(px,py,24+k,a+ang,radii[k])) return false
      counts[k]++
      return true
    }
    // Check the corners and centre of each short paving panel. The placement
    // callback reserves props separately; panels can continue under equipment.
    const panel=(u,v,ww,dd,mat)=>{
      if(ww<.5||dd<.5||ww>100||dd>100) return
      const [px,py]=point(u,v)
      for(const [du,dv] of [[0,0],[-.45,-.45],[-.45,.45],[.45,-.45],[.45,.45]]){
        const [qx,qy]=point(u+du*ww,v+dv*dd)
        if(!free(qx,qy,.12)) return
      }
      if(pave(px,py,ww,dd,mat,a)!==false) paved++
    }
    const step=8
    for(let u=-w/2+step/2;u<w/2;u+=step) {
      const span=Math.min(step,w/2-u+step/2)
      const mid=u-(step-span)/2
      panel(mid,d/2+2.2,span,3.6,0)
      if((Math.floor((u+w)*2)+seed)%3!==0) panel(mid,-d/2-1.65,span,2.7,3)
    }
    // Loading frontage: alternating stacks and skips leave clear door bays.
    for(let u=-w/2+1.6,i=0;u<w/2-1;u+=3.4,i++){
      if((i+seed)%5===0) continue
      const k=[0,0,3,2][(i+seed)%4]
      put(u,d/2+1.55,k)
      if((i+seed)%3===0) put(u,d/2+4.65,0)
    }
    // Back-of-house utilities and racks are spaced along the service wall.
    for(let u=-w/2+2,i=0;u<w/2-1.2;u+=5.2,i++){
      const k=[4,5,1,1,2][(i+seed)%5]
      put(u,-d/2-(k===4||k===1?5.1:1.45),k,Math.PI)
    }
    // Side courts hold long stock and utility cabinets. Alternate the sides
    // so each shed reads as a working compound from either approach.
    for(const side of [-1,1]){
      for(let v=-d/2+2,i=0;v<d/2-1;v+=4.1,i++){
        const k=[1,4,5,2,3,0][(i+seed+(side>0?2:0))%6]
        put(side*(w/2+1.8),v,k,side*Math.PI/2)
      }
    }
  }
  return {lots:lots.length,attempts,placed:counts.reduce((a,b)=>a+b,0),counts,paved}
}
