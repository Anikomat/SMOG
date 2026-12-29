module.exports=async p=>console.log(await p.evaluate(()=>{
 function assert(ok,msg){if(!ok)throw Error(msg)}
 indexUnits();
 let g=sim.sides[0].groups[0],u=unit(g,0,bases[0]),v=unit(sim.sides[1].groups[0],0,bases[1]);
 const spawn=dry(P(335,550));
 function place(a,n){a.x=a.prev.x=n.x;a.y=a.prev.y=n.y;registerCell(a,n);a.spotted=true}
 place(u,spawn);place(v,spawn.nb[0]);u.weapons[0].cd=0;
 lineOrder(g,'advance',[P(500,490),P(500,600)]);const plan=g.plan;
 applyHit(u,5,0,null,v);assert(selfDefense(u)&&u.response.kind==='return','return');
 const ammo=u.ammo;fight(0,[u],[v]);assert(u.target===v&&u.ammo===ammo-1,'retaliate');
 sim.t+=3;assert(!selfDefense(u)&&g.plan===plan,'release');
 u.hp=30;applyHit(u,3,0,null,v);const d=D(u,v);
 assert(selfDefense(u)&&u.response.kind==='evade','cover');
 for(let i=0;i<42;i++){sim.t+=.2;if(!selfDefense(u))break}
 assert(D(u,v)>d&&!u.response&&g.plan===plan,'finish');
 applyHit(u,2,4);assert(!u.incoming,'shell');
 sim.t+=10;u.hp=90;v.spotted=false;applyHit(u,3,0,null,v);
 assert(!u.incoming.source&&selfDefense(u)&&u.response.kind==='evade','hidden');
 lineOrder(g,'flank',[spawn,spawn.nb[1],spawn.nb[1].nb[1]]);
 assert(!u.response,'cancel');let col=u.column;sim.t+=10;u.ammo=0;v.spotted=true;
 applyHit(u,1,0,null,v);assert(selfDefense(u)&&u.response.kind==='evade','empty ammo');
 assert(u.column===col&&g.plan.flank,'keep column');
 command(g,'retreat',[bases[0]]);applyHit(u,2,0,null,v);assert(!u.incoming&&!u.response,'retreat');
 return 'direct shot, fallback, fog, shell, column, command priority OK'
}));
