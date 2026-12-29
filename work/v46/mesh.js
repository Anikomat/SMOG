// Terrain IDs shared by the map overlay, path search, motion and tooltips.
const terrainNames=['平地','道路','森林','城镇','山地','河流','桥梁'];
const mobility=[
 [1,1.16,.9,.91,.74,.29,1.08],
 [1,1.50,.62,.78,.61,.23,1.23],
 [1,1.32,.48,.66,.52,.16,1.06],
 [1,1.22,.96,.92,.84,.36,1.10],
 [1,1.55,.45,.65,.40,.15,1.06],
 [1,1.64,.42,.70,.44,.21,1.18]
];
const amphibDefault=[true,false,false,true,false,false];
let amphib=amphibDefault.slice();
const canSwim=k=>biome!==3&&amphib[k];
const factor=(k,t)=>t===5&&!canSwim(k)?0:mobility[k][t];
const hex=[],rows=[],R=9.5,hx=sqrt(3)*R,hy=R*1.5;
const corner=(n,i)=>P(n.x+R*cos((i-.5)*pi/3),n.y+R*sin((i-.5)*pi/3));
function near(p){
 let j=clamp(round(p.y/hy),0,rows.length-1),row=rows[j],n=row[clamp(round(p.x/hx-(j%2)*.5),0,row.length-1)];
 let k=j+(p.y>n.y?1:-1);if(k<0||k>=rows.length)return n;
 let r=rows[k],m=r[clamp(round(p.x/hx-(k%2)*.5),0,r.length-1)];
 return (p.x-m.x)**2+(p.y-m.y)**2<(p.x-n.x)**2+(p.y-n.y)**2?m:n
}
function dry(p){
 let a=near(p);if(!a.wet)return a;
 let best=Infinity,v;const radius=biome===3?Math.ceil(N*.07/hy)+2:4;
 for(let j=Math.max(0,a.j-radius);j<=Math.min(rows.length-1,a.j+radius);j++){
 let row=rows[j];for(let i=Math.max(0,a.i-radius);i<=Math.min(row.length-1,a.i+radius);i++){
 let n=row[i];if(n.wet)continue;
 let e=(p.x-n.x)**2+(p.y-n.y)**2;if(e<best){best=e;v=n}
 }}
 return v
}
function tileAt(p){return isBridge(p.x,p.y)?6:inRiver(p.x,p.y)?5:dry(p).t}
function clear(a,b){
 if(Math.min(abs(a.x-river(a.y)),abs(b.x-river(b.y)))>55+(classic?0:N*.035)&&D(a,b)<20)return true;
 let count=Math.ceil(D(a,b)/.5);
 for(let j=0;j<=count;j++)if(inRiver(lerp(a.x,b.x,j/count||0),lerp(a.y,b.y,j/count||0)))return false;return true
}
const routeCache=new Map();
function initMesh(){
 hex.length=rows.length=0;routeCache.clear();
 for(let j=0;j*hy<=N;j++){
 let row=[];rows.push(row);
 for(let i=0;(i+(j%2)*.5)*hx<=N;i++){
 let x=(i+(j%2)*.5)*hx,y=j*hy,wet=inRiver(x,y),bridge=isBridge(x,y);
 let tx=classic?x:objectives[1].axis-abs(x-objectives[1].axis);
 let road=street[I(tx,y)]||street[I(tx-3,y)]||street[I(tx+3,y)]||street[I(tx,y+3)]||street[I(tx,y-3)];
 // Shoreline pixels can straddle the analytic bank at low map resolutions.
 let terrain=land[I(tx,y)],t=bridge?6:wet?5:road?1:terrain===5?0:terrain;
 let n={x,y,i,j,id:hex.length,t,wet,nb:[],adj:[],edges:[],cost:1/(mobility[1][t]||1)};
 row.push(n);hex.push(n)
 }}
 for(let n of hex)for(let k=0;k<6;k++){
 let j=n.j+[0,1,1,0,-1,-1][k],row=rows[j];if(!row)continue;
 let m=row[round((n.x+hx*cos(k*pi/3))/hx-(j%2)*.5)];if(!m)continue;
 n.adj.push(m);
 const water=n.wet||m.wet||!clear(n,m);
 if(!water)n.nb.push(m);
 let weights=new Float32Array(6);
 for(let type=0;type<6;type++){
 if(water&&!canSwim(type)){weights[type]=Infinity;continue}
 let profile=mobility[type];
 weights[type]=hx*(.5/profile[n.t]+.5/profile[m.t]);
 if(water&&!n.wet&&!m.wet)weights[type]=hx*(.6/profile[5]+.2/profile[n.t]+.2/profile[m.t])
 }
 n.edges.push({to:m,weights})
 }
 let q=[dry(bases[0])],visited=new Uint8Array(hex.length);visited[q[0].id]=1;
 for(let i=0;i<q.length;i++)for(let a of q[i].nb)if(!visited[a.id]){visited[a.id]=1;q.push(a)}
 for(let b of [...bases,...objectives])if(!visited[dry(b).id])throw Error('基地或据点未接通');
 if(!classic){
 // The map remains playable even if all bridge tiles are removed.
 for(let sign of [-1,1]){
 let edge=sign<0?head:mouth;
 let row=rows[round(edge/hy)+sign*2];
 if(!row||row.some((n,i)=>n.wet||n.t===6||!visited[n.id]||i&&!n.nb.includes(row[i-1])))throw Error('侧翼陆路未接通')
 }
 }
 for(let b of bridges){
 let row=rows[round(b.y/hy)].filter(v=>abs(v.x-b.x)<44);
 if(row.length<4||row.some((n,i)=>i&&!n.nb.includes(row[i-1])))throw Error('桥面未接通')
 }
 for(let n of hex)if(!visited[n.id]&&!n.wet){n.wet=true;n.t=5}
}
let routeWork;
function route(pos,dest,k=pos.k??1,lane=null){
 let a=canSwim(k)?near(pos):dry(pos),b=canSwim(k)&&dest.wet?dest:dry(dest);
 if(!canSwim(k)&&!clear(pos,a)){
 let options=[...a.nb,...a.adj.flatMap(n=>n.nb)].filter(n=>!n.wet&&clear(pos,n));
 a=options.sort((x,y)=>D(x,pos)-D(y,pos))[0];if(!a)return []
 }
 const baseKey=(k*hex.length+a.id)*hex.length+b.id;
 const key=lane?baseKey+'/'+lane.key:baseKey;
 if(!routeCache.has(key)){
 if(!routeWork||routeWork.cost.length!==hex.length){
  routeWork={cost:new Float32Array(hex.length).fill(Infinity),prev:new Int32Array(hex.length),done:new Uint8Array(hex.length),touched:[]}
 }
 const {cost,prev,done,touched}=routeWork;
 for(let id of touched){cost[id]=Infinity;done[id]=0}
 touched.length=0;touched.push(a.id);prev[a.id]=-1;
 const heap=[],best=Math.max(...mobility[k]);
 function push(n,f){
 let i=heap.length,parent;
 while(i>0&&heap[parent=(i-1)>>1].f>f){heap[i]=heap[parent];i=parent}
 heap[i]={n,f}
 }
 function pop(){
 let top=heap[0],last=heap.pop();
 if(heap.length){
 let i=0;
 while(i*2+1<heap.length){let j=i*2+1;if(j+1<heap.length&&heap[j+1].f<heap[j].f)j++;
 if(last.f<=heap[j].f)break;
 heap[i]=heap[j];i=j}
 heap[i]=last}
 return top.n
 }
 cost[a.id]=0;push(a,0);
 while(heap.length){
 let v=pop();if(v===b)break;if(done[v.id])continue;done[v.id]=1;
 for(let e of v.edges){
 let m=e.to;if(done[m.id])continue;
 let step=e.weights[k];
 if(lane&&isFinite(step)){
  // A soft lateral constraint lets all files merge at a bridge and fan out again.
  const dx=m.x-a.x,dy=m.y-a.y;
  const along=dx*lane.dx+dy*lane.dy;
  const lateral=dy*lane.dx-dx*lane.dy;
  const taper=clamp(Math.min(along,lane.len-along)/75);
  const error=abs(lateral-lane.bend*taper);
  step=Math.max(step,hx*.96)+Math.min(22,Math.max(0,error-6)*.52);
 }
 let g=cost[v.id]+step;
 if(g<cost[m.id]){if(cost[m.id]===Infinity)touched.push(m.id);cost[m.id]=g;prev[m.id]=v.id;push(m,g+D(m,b)*(lane ? .96 : 1/best))}
 }}
 if(!isFinite(cost[b.id]))return [];
 let arr=[];for(let i=b.id;i>=0;i=prev[i])arr.push(hex[i]);
 if(routeCache.size>=6400)routeCache.delete(routeCache.keys().next().value);routeCache.set(key,arr.reverse())
 }
 let r=routeCache.get(key).slice();
 if(r.length>1&&(D(pos,r[0])<.15||near(pos)===r[0]&&(canSwim(k)||clear(pos,r[1]))))r.shift();
 return r
}
// Physical occupancy is independent of territorial control and fog of war.
const occupants=[new Map(),new Map()];
function registerCell(u,n){
 let map=occupants[u.g.s],old=u.cell;
 if(old===n)return;
 if(old){
 let set=map.get(old);
 if(set){set.delete(u);if(!set.size)map.delete(old)}
 }
 u.cell=n;
 if(n){if(!map.has(n))map.set(n,new Set());map.get(n).add(u)}
}
function indexUnits(){
 for(let m of occupants)m.clear();
 for(let side of sim.sides)for(let g of side.groups)for(let u of g.units){
 u.cell=null;if(u.hp>0)registerCell(u,near(u))
 }
}
// Rejoin the same order a few hexes ahead. The static terrain cache stays intact.
function sidestep(u,hostile){
 if(u.path.length<2||sim.ticks<(u.retryAt||0))return false;
 u.retryAt=sim.ticks+5;
 let start=u.cell,prev=new Map([[start,null]]),q=[start],depth=[0],goal=null,index=-1;
 let options=u.path.slice(1,6);
 for(let i=0;i<q.length&&!goal;i++){
 let n=q[i];if(depth[i]>=7)continue;
 for(let e of n.edges){
 let v=e.to;if(prev.has(v)||hostile.has(v)||!isFinite(e.weights[u.k]))continue;
 if(n===start&&!canSwim(u.k)&&!clear(u,v))continue;
 prev.set(v,n);q.push(v);depth.push(depth[i]+1);
 let j=options.indexOf(v);
 if(j!==-1){goal=v;index=j+1;break}
 }}
 if(!goal)return false;
 let path=[];
 for(let n=goal;n!==start;n=prev.get(n))path.push(n);
 u.path=path.reverse().concat(u.path.slice(index+1));return true
}
function march(u){
 if(!u.cell)registerCell(u,near(u));
 const hostile=occupants[1-u.g.s],vehicle=u.k!==0;
 u.blocked=false;
 let remain=.2,leg=null;
 while(remain>.0001&&u.path.length){
 let p=steerPoint(u,hostile),d=D(p,u);
 if(d<.001){u.path.shift();continue}
 if(vehicle&&u.path[0]!==u.cell&&hostile.has(u.path[0])){
 let goAround=u.role==='flank'||u.g.task==='retreat'||u.g.task==='move'||u.k>=4||u.ammo<1;
 if(goAround&&sidestep(u,hostile))continue;
 u.blocked=true;break
 }
 if(leg!==p){spaceMarch(u,p,d);leg=p}
 let speed=u.type.speed*factor(u.k,tileAt(u))*u.steerSpeed;
 if(!speed){u.path=[];u.dest=null;break}
 let step=Math.min(speed*remain,d,.8);
 let x=lerp(u.x,p.x,step/d),y=lerp(u.y,p.y,step/d);
 if(u.steerSide&&d>4){
  const bend=u.steerSide,ratio=step/(d*Math.sqrt(1+bend*bend));
  const dx=p.x-u.x,dy=p.y-u.y;
  const a=u.x+ratio*(dx-bend*dy),b=u.y+ratio*(dy+bend*dx);
  if(a>=0&&a<=N&&b>=0&&b<=N&&!inRiver(a,b)){
   const next=near({x:a,y:b});
   if(!next.wet&&!hostile.has(next)&&(!u.g.cut||next.link===u.g.s)){x=a;y=b}
  }
 }
 if(!canSwim(u.k)&&inRiver(x,y)){u.dest=null;u.path=[];break}
 let cell=near({x,y});
 if(vehicle&&cell!==u.cell&&hostile.has(cell)){
 if(sidestep(u,hostile))continue;
 u.blocked=true;break
 }
 // Infantry can close inside a contested cell without walking through the model.
 let enemies=hostile.get(cell);
 if(enemies&&u.g.task!=='retreat'){
 let close=false;
 for(let other of enemies){
 let d2=(x-other.x)**2+(y-other.y)**2;
 if(d2<36&&d2<(u.x-other.x)**2+(u.y-other.y)**2){close=true;break}
 }
 if(close){u.blocked=true;break}
 }
 registerCell(u,cell);
 u.x=x;u.y=y;remain-=step/speed;
 if(step>=d){u.x=p.x;u.y=p.y;u.path.shift()}
 }
 if(!u.path.length&&!u.g.waiting)u.spawn=false
}
