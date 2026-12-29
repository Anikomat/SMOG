module.exports=async p=>console.log(await p.evaluate(()=>{
 indexUnits();
 const results=[];
 for(let s of [0,1]){
 const a=sim.sides[s];
 for(let g of a.groups.slice(0,3)){
 const us=g.units.filter(combat);
 const dest=us.map(formationPost);
 function stats(fn){
  const cells=new Map();let total=0,road=0;
  for(let [i,u] of us.entries()){
   const path=fn(u,dest[i]);
   if(!path.length||path.at(-1)!==dest[i]||(!amphib[u.k]&&path.some(n=>n.wet)))throw Error('invalid path');
   for(let n of path.slice(2,-2)){total++;road+=n.t===1;cells.set(n,(cells.get(n)||0)+1)}
  }
  return [total,cells.size,Math.max(...cells.values()),road]
 }
 results.push([s,g.id,stats((u,d)=>route(u,d)),stats(plannedRoute)])
 }
 const side={money:2160,roll:rng(89)};
 if(new Set(Array.from({length:500},()=>drawFormation(side,false))).size!==9)throw Error('pool');
 const g=a.groups[3];
 const pos=dry(P(bases[s].x+(s?-1:1)*150,bases[s].y+100));
 for(let n of hex)if(D(n,pos)<56)n.link=n.owner=1-s;
 if(!sendSector(g)||g.aiOrder.kind!=='fill'||D(g.aiOrder.n,pos)>85)throw Error('breach');
 const anchor=g.aiOrder.n;
 command(g,'idle',[]);
 if(g.aiOrder||g.plan)throw Error('stale AI');
 lineOrder(g,'advance',[pos,anchor]);const order=g.plan;
 commandAI(s);if(order!==g.plan)throw Error('player overridden')
 }
 return JSON.stringify(results)
}))

