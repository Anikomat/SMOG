module.exports=async p=>console.log(await p.evaluate(()=>{
 const enabled=spaceMarch;
 function run(on){
  spaceMarch=on?enabled:u=>{u.steerSide=0;u.steerSpeed=1};
  for(let a of sim.sides)for(let g of a.groups)g.units=[];
  const g=allied()[0],from=dry(P(215,360)),end=dry(P(520,360));
  const team=Array.from({length:10},(_,i)=>unit(g,1,P(from.x-i*3,from.y)));
  indexUnits();
  for(let u of team){u.dest=end;u.path=[end]}
  let pairs=0,samples=0;
  for(let i=0;i<400;i++){
   for(let u of team)march(u);
   if(i>=25&&i<105)for(let u of team)for(let v of team)if(u.id<v.id){samples++;if(D(u,v)<7)pairs++}
  }
  if(team.some(u=>u.path.length||u.cell!==end))throw Error('stalled');
  return [pairs,samples]
 }
 const off=run(false),on=run(true);
 if(on[0]>=off[0])throw Error(JSON.stringify([off,on]));
 return JSON.stringify({off,on})
}));
