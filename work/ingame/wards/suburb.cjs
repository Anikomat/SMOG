'use strict'
// Residential estates beyond the centre. Source units are 2.5 metres.
// Local +Y is the frontage. Each court keeps its entrance and ends open.
module.exports = function suburb({lots,place,pave,free}) {
  let placed=0, paved=0
  const radii=[1.48,.88,.85,.90,1.18,1.18]
  for(const {x,y,w,d,a=0,id=0,style=0} of lots) {
    const c=Math.cos(a),s=Math.sin(a)
    const seed=Math.abs(Math.floor(x*31+y*17+id*13))
    const point=(u,v)=>[x+c*u-s*v,y+s*u+c*v]
    const put=(u,v,k,turn=0)=>{
      const [px,py]=point(u,v)
      if(place(px,py,36+k,a+turn,radii[k])) {placed++;return true}
      return false
    }
    const panel=(u,v,ww,dd,mat)=>{
      if(ww<.7||dd<.7)return
      for(const [du,dv] of [[0,0],[-.44,-.44],[-.44,.44],[.44,-.44],[.44,.44]]) {
        const [px,py]=point(u+du*ww,v+dv*dd)
        if(!free(px,py,.10))return
      }
      if(pave(...point(u,v),ww,dd,mat,a)){paved++;return true}
    }
    // Keep the entrance path continuous. Shorten it at collector bends.
    if(!panel(0,d/2+1.2,w,1.9,1)){
      for(const sign of [-1,1])panel(sign*w/4,d/2+1.2,w*.5,1.9,1)
    }
    // Seats and bins occupy occasional side courts, set back from the doors.
    if(w>4.5&&seed%3===0) {
      const side=seed%2===0?1:-1
      put(side*(w/2+1.65),d*.15,2,side*Math.PI/2)
      if(seed%2===0)put(side*(w/2+1.65),d*.15+1.8,3,side*Math.PI/2)
    }
    if(w<6||d<3)continue
    // Rear service strips alternate between garages, drying yards and gardens.
    // Each type is clustered, so neighbouring buildings have distinct courts.
    const tall=style===9||style===10
    const court=tall ? [2,4,1,2,3][seed%5] : seed%5
    if(court===0||court===3) {
      for(let u=-w/2+1.7;u<w/2-1;u+=3.3) {
        put(u,-d/2-2.1,0,Math.PI)
      }
    } else if(court===1) {
      for(let u=-w/2+2;u<w/2-1.4;u+=3.1)put(u,-d/2-1.8,1,Math.PI)
    } else if(court===2) {
      for(let u=-w/2+1.5;u<w/2-1;u+=5.1)put(u,-d/2-2.1,4,Math.PI)
    } else {
      for(let u=-w/2+1.8;u<w/2-1.3;u+=4.8)put(u,-d/2-2.0,5,Math.PI)
    }
    // End courts have a shared recycling point or a small exercise station.
    for(const side of [-1,1]) {
      if((seed+(side>0?1:0))%3!==0)continue
      const k=(seed+(side>0?2:0))%3
      put(side*(w/2+1.65),0,[3,2,4][k],side*Math.PI/2)
    }
  }
  return {lots:lots.length,placed,paved}
}
