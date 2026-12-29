module.exports=async(p,snap)=>{
 console.log(await p.evaluate(()=>{
 const result=[];
 for(let k=0;k<4;k++){
 reset();coverMap.fill(0);coverGround.fill(0);
 let g=allied()[0],h=sim.sides[1].groups[0],post=dry(P(310,420));
 for(let a of sim.sides)for(let f of a.groups)f.units=[];
 g.auto=false;g.waiting=false;g.forming=false;g.queue=[];
 let u=unit(g,k,post),v=unit(h,0,P(post.x+spec[k][4]+23,post.y));
 unit(allied()[1],3,P(post.x,post.y+70));
 v.hp=5000;indexUnits();spotTargets();supportGrid[1].build([h]);setPlan(g,{advance:[post]});
 let first=0,shots=0;
 for(let i=0;i<100;i++){
 sim.ticks=i;sim.t=i*.2;u.prev=P(u.x,u.y);
 manage(g);orient(u);let ammo=u.ammo;fight(0,[u],[v]);
 if(ammo>u.ammo){first=first||D(u,v);shots++}
 }
 let dist=D(u,v);
 result.push({k,first,shots,dist,travel:D(u,post),motion:u.motion});
 if(!first||first>spec[k][4]||dist>spec[k][4]||D(u,post)>53||u.motion>.01)throw Error(JSON.stringify(result));
 v.hp=0;registerCell(v,null);
 for(let i=100;i<200;i++){
  sim.ticks=i;sim.t=i*.2;u.prev=P(u.x,u.y);manage(g);orient(u);fight(0,[u],[v])
 }
 if(D(u,post)>1)throw Error('did not return '+k+' '+D(u,post));
 v.hp=500;v.x=post.x+u.type.ideal;v.y=post.y;registerCell(v,near(v));
 let screenUnit=unit(g,2,P(post.x+15,post.y));registerCell(screenUnit,near(screenUnit));
 if(clearShot(u,v))throw Error('mask missed');
 seekFireLane(u,v);
 if(!u.fireStep||!clearShot(u,v,u.fireStep))throw Error('no lane '+k);
 for(let task of ['idle','move','flank','retreat']){
 g.task=task;if(canEngage(u))throw Error(task)
 }
 }
 return result
 }))
 await p.click('#help');await snap('ranges')
}
