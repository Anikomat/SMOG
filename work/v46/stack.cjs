module.exports=async(p,snap)=>{
 const result=await p.evaluate(()=>{
 const g=focus(),s=sim.sides[0],cell=dry(g);
 for(const side of sim.sides)for(const f of side.groups)f.units=[];
 g.task='idle';g.line=[];g.plan=null;g.auto=false;g.forming=true;
 const team=[0,1,2,3,4,5,0].map(k=>unit(g,k,cell));indexUnits();
 const posts=team.map(u=>u.post=reservePost(u,cell));
 if(!posts.includes(cell)||posts.some(p=>posts.filter(n=>n===p).length>stopLimit))throw Error('reservation');
 for(let j=0;j<55;j++){
  for(let u of team)u.prev=P(u.x,u.y);
  manage(g);separateStops(s);
 }
 const counts=Array.from(occupants[0].values(),set=>set.size);
 const stayed=team.filter(u=>u.cell===cell);
 if(stayed.length!==3||Math.max(...counts)>3||team.some(u=>near(u)!==u.cell))throw Error('overflow '+counts);
 if(stayed.some(u=>stayed.some(v=>v!==u&&D(u,v)<5)))throw Error('overlap');
 const walker=unit(g,1,cell.nb[0]);registerCell(walker,cell.nb[0]);walker.path=[cell,cell.nb[3]];
 for(let i=0;i<70&&walker.path.length;i++)march(walker);
 if(walker.cell!==cell.nb[3])throw Error('passage');
 const e=unit(sim.sides[1].groups[0],0,cell);registerCell(e,cell);walker.path=[cell];march(walker);
 if(!walker.blocked)throw Error('enemy');
 return {counts,pos:stayed.map(u=>[u.x,u.y])}
 });console.log(result)
}

