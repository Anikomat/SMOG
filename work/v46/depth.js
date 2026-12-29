// A reserve can defend a home hub or use a known gap to reach a hostile hub.
// Only observed enemies influence the route. Objective ownership is public.
function threatenedHub(s){
 if(biome!==3)return null;
 const groups=sim.sides[s].groups;
 return objectives.find(b=>b.home===s&&(b.owner!==s||b.contested)&&
  !groups.some(g=>g.autoFront&&g.lane===b.id&&!g.routed&&!g.destroyed&&g.units.some(combat)))
}
function defendHub(g){
 const b=threatenedHub(g.s);
 if(!b||command(g,'advance',[b])===false)return false;
 if(!g.s)report('AI · '+g.name+' 回援 '+keys[b.id]);
 return true
}
function raidPath(s,start,target,seen){
 const end=dry(target),limit=D(start,end)*1.42+45,dir=s?-1:1;
 const queue=[start],prev=new Map([[start,null]]);
 const front=objectives.filter(b=>b.home==null&&b.owner!==s);
 const danger=seen.filter(u=>D(u,start)+D(u,end)<limit+110);
 for(let i=0;i<queue.length;i++){
  const n=queue[i];
  for(const m of n.nb){
   if(prev.has(m)||dir*(m.x-start.x)<-30||D(start,m)+D(m,end)>limit)continue;
   prev.set(m,n);
   if(front.some(b=>D(b,m)<Math.min(84,N*.076))||danger.some(u=>D(u,m)<55))continue;
   if(m===end){
    const path=[];
    for(let p=m;p;p=prev.get(p))path.push(p);
    return path.reverse()
   }
   queue.push(m)
  }
 }
 return null
}
function raidHub(g,options,jobs,seen){
 const s=g.s;
 const goals=objectives.filter(b=>b.home===1-s&&b.owner!==s&&!jobs.some(f=>f.aiOrder.hub===b.id));
 const choices=[];
 for(const {a,wing,value} of options)if(wing)for(const b of goals){
  if(D(a.n,b)>N*.52)continue;
  choices.push({a,b,score:value-D(a.n,b)*.22})
 }
 for(const {a,b} of choices.sort((x,y)=>y.score-x.score).slice(0,5)){
  const path=raidPath(s,a.n,b,seen);
  if(!path)continue;
  issueSector(g,'wing',a.n,path,b.id);
  return true
 }
 return false
}
function hubResponse(s){
 const b=threatenedHub(s);
 if(!b)return;
 const gs=sim.sides[s].groups;
 const spare=gs.filter(g=>!g.contact&&!g.routed&&!g.destroyed&&!g.cut&&!groupLocked(g)&&
  g.org>45&&g.units.filter(combat).length>=4&&
  (g.aiOrder?.kind==='fill'||g.autoFront&&objectives[g.lane].home==null&&
   gs.some(f=>f!==g&&f.autoFront&&!f.routed&&!f.destroyed&&f.lane===g.lane)));
 spare.sort((a,c)=>D(a,b)-D(c,b));
 if(spare.length)defendHub(spare[0])
}
