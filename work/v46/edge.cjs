module.exports=async p=>{
 const gate=await p.evaluate(()=>gateTag(sim.sides[0].entries[2],0));await p.mouse.click(gate.x,gate.y);
 console.log(await p.evaluate(()=>{
 const g=focus();
 if(g.gate!==2)throw Error('click: '+g.gate);
 const south=sim.sides[0].entries[2];
 buy(g,1,true);g.queue[0].time=0;
 for(let n of south.cells)n.link=-1;
 manage(g);if(g.units.length||!g.queue.length||!g.entryBlocked)throw Error('blocked');
 g.gate=null;manage(g);
 if(g.units.length!==1||g.entry===2||g.units[0].x>=hx)throw Error('fallback');
 const results=[];
 for(const [size,style] of [[8,4],[8,3],[16,0],[24,3],[32,3]]){
  prepare(size,74219,style===4?0:style,style===4);reset();opening();hud();draw();
  for(const [s,a] of sim.sides.entries()){
   for(let i=0;i<3;i++){
    const f=a.groups[0];f.gate=i;buy(f,2,true);f.queue[0].time=0;manage(f);
    const u=f.units.at(-1);
    if(!u||Math.abs(u.x-(s?N:0))>=hx||u.cell.wet||f.entry!==i||!a.entries[i].cells.includes(u.cell)||u.cell===dry(bases[s]))throw Error('spawn '+[s,size,i])
   }
  }
  results.push([size,style,allied()[0].units.map(u=>Math.round(u.y))])
 }
 return JSON.stringify(results)
 }))
}

