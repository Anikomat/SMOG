module.exports=async p=>{
 const data=await p.evaluate(()=>{
 const settings={...orgRule};
 function test(config){
 Object.assign(orgRule,config); reset();
 const g=focus(),max=orgMax(g);
 g.org=100;g.hitLoss=100;g.contact=true;updateOrg(g,1,1000);
 const loss=(100-g.org)*max/100;
 Object.assign(g,{org:20,routed:true,rally:true,lastFight:0,reviewRetreat:Infinity,contact:false,hitLoss:0});
 for(let i=1;g.routed&&i<600;i++){sim.t=i/5;updateOrg(g,0,1000)}
 const ready=sim.t;
 reset();setPilot(true);
 const routed=new Set();let retreats=0;
 for(let i=0;i<625;i++){tick();for(let a of sim.sides)for(let f of a.groups){
 if(!(f.org>=0&&f.org<=100))throw Error('org range');
 if(f.routed&&!routed.has(f)){retreats++;routed.add(f)}
 if(!f.routed)routed.delete(f)
 }}
 return {max,loss,ready,retreats}
 }
 return [test({cooldown:5,lossFactor:1,recoveryFactor:1}),test(settings)]
 });
 console.log(data);if(Math.abs(data[1].loss/data[0].loss-.75)>.001||data[1].ready>=data[0].ready)throw Error('org regression')
}
