// Local avoidance changes the intended velocity, never grants right of way.
// Look only in this cell and its neighbours, once per movement tick.
const spacingRadius=[4.1,5.6,6.1,4.7,6,5.3];
function spaceMarch(u,p,d){
 u.steerSide=0;u.steerSpeed=1;
 if(d<4||u.fireStep||u.response?.kind==='evade'||u.g.routed)return;
 const dx=(p.x-u.x)/d,dy=(p.y-u.y)/d;
 const map=occupants[u.g.s],id=u.g.id*1024+u.id;
 let push=0,brake=0;
 for(let i=-1;i<u.cell.adj.length;i++){
  const team=map.get(i<0?u.cell:u.cell.adj[i]);
  if(!team)continue;
  for(const v of team){
   if(v===u||v.hp<=0)continue;
   const x=v.x-u.x,y=v.y-u.y;
   const radius=spacingRadius[u.k]+spacingRadius[v.k];
   const along=x*dx+y*dy,side=y*dx-x*dy;
   if(along< -radius*.5||along>radius+5||abs(side)>=radius)continue;
   const proximity=clamp((radius+5-Math.hypot(x,y))/radius);
   const strength=proximity*(1-abs(side)/radius);
   const direction=abs(side)>.5?-Math.sign(side):id<v.g.id*1024+v.id?-1:1;
   push+=direction*strength;
   if(along>0)brake=Math.max(brake,strength)
  }
 }
 if(!push&&!brake)return;
 const ease=clamp((d-4)/9);
 // Narrow passages trade shoulder room for slower following. Even in a jam
 // every unit retains forward motion and can pass a stationary friendly.
 const narrow=u.cell.t===6||u.cell.wet||u.cell.nb.length<6;
 u.steerSide=narrow?0:clamp(push,-1,1)*ease*(u.column ? .46:.83);
 u.steerSpeed=1-ease*brake*(narrow ? .45:.29)
}
