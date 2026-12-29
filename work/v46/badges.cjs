module.exports=async(p,snap)=>{
console.log(await p.evaluate(()=>{
 const g=sim.sides[0].groups[0];sel=[0];
 g.units.slice(10).forEach(u=>u.spawn=true);g.org=25;
 const log=[];
 for(let z of [1,3,7,12]){
 centerCamera(g,z);hud();draw();
 let f=hit.find(v=>v.g===g);
 const {x,y}=f.v;
 function pixels(row,color){
  let n=0;
  for(let i=-21;i<21;i++){
   const rgb=c.getImageData(Math.floor((Math.round(x)+i+.5)*dpr),Math.floor((Math.round(y)+row)*dpr),1,1).data;
   if(color.every((v,i)=>rgb[i]===v))n++
  }
  return n
 }
 const entry=$('rows').children[0],bars=[...entry.querySelectorAll('.bar')];
 log.push([z,f.scale,pixels(12,[255,218,69]),pixels(17,[89,235,120]),atHit({x,y:y+18})?.g===g,bars.map(b=>[b.firstChild.style.width,b.getBoundingClientRect().bottom<=entry.getBoundingClientRect().bottom])]);
 }
 return JSON.stringify(log)
}));await snap('bars')
}
