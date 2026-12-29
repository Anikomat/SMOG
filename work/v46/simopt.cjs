const fs=require('fs')
function change(f,fn){fs.writeFileSync(f,fn(fs.readFileSync(f,'utf8').replaceAll('\r','')))}
change('sim.js',s=>s.replace('function fight(s,us,vs){',`// Each bucket covers the query cell and its eight neighbours, in original
// unit order. Exact distance and occlusion tests still decide every shot.
function proximityGrid(width){
 const cells=new Map(),empty=[];
 const key=p=>floor(p.y/width)*65536+floor(p.x/width);
 return {
  build(groups){
   for(let cell of cells.values())cell.length=0;
   for(let g of groups)for(let u of g.units){
    const origin=key(u);
    for(let row=-65536;row<=65536;row+=65536)for(let i=-1;i<=1;i++){
     const n=origin+row+i;
     let cell=cells.get(n);
     if(!cell)cells.set(n,cell=[]);
     cell.push(u)
    }
   }
  },
  near(p){return cells.get(key(p))||empty}
 }
}
const directGrid=proximityGrid(Math.max(...spec.slice(0,4).map(k=>k[4])));
const supportGrid=[proximityGrid(132),proximityGrid(132)];
function fight(s,us,vs){
 directGrid.build(sim.sides[1-s].groups);`).replace('for(let t of vs){if(t.hp<=0','for(let t of directGrid.near(u)){if(t.hp<=0')
.replace(' for(let a of sim.sides){\n a.money+=income()',` supportGrid[1].build(sim.sides[1].groups);
 for(let a of sim.sides){
 a.money+=income()`).replace(' separateStops(a);',' separateStops(a);\n supportGrid[a===sim.sides[0]?0:1].build(a.groups);')
.replace('let force=t=>units[t].reduce','let force=t=>supportGrid[t].near(g).reduce')
.replace('sim.sides.map(a=>a.groups.flatMap(g=>g.units))','sim.sides.map(a=>{let list=[];for(let g of a.groups)for(let u of g.units)list.push(u);return list})')
.replace('combat(u)&&!u.g.routed&&!inRiver(u.x,u.y)&&D(u,b)<57','combat(u)&&!u.g.routed&&abs(u.x-b.x)<57&&abs(u.y-b.y)<57&&D(u,b)<57&&!inRiver(u.x,u.y)')
.replace('function nearestLane(p){return [0,1,2].sort((a,b)=>D(p,objectives[a])-D(p,objectives[b]))[0]}',`function nearestLane(p){
 let best=0,d=D(p,objectives[0]);
 for(let i=1;i<3;i++){const v=D(p,objectives[i]);if(v<d){best=i;d=v}}
 return best
}`))
change('front.js',s=>s.replace('for(let f of sim.sides[1-g.s].groups)for(let t of f.units){','for(let t of supportGrid[1-g.s].near(u)){'))
change('tactics.js',s=>s.replace('for(let g of sim.sides[1-s].groups)for(let v of g.units){','for(let v of supportGrid[1-s].near(u)){'))
change('mesh.js',s=>s.replace('function route(pos,dest,k=pos.k??1){',`let routeWork;
function route(pos,dest,k=pos.k??1){`).replace(' let cost=new Float32Array(hex.length).fill(Infinity),prev=new Int32Array(hex.length).fill(-1),done=new Uint8Array(hex.length);',` if(!routeWork||routeWork.cost.length!==hex.length){
  routeWork={cost:new Float32Array(hex.length).fill(Infinity),prev:new Int32Array(hex.length),done:new Uint8Array(hex.length),touched:[]}
 }
 const {cost,prev,done,touched}=routeWork;
 for(let id of touched){cost[id]=Infinity;done[id]=0}
 touched.length=0;touched.push(a.id);prev[a.id]=-1;`).replace('if(g<cost[m.id]){cost[m.id]=g','if(g<cost[m.id]){if(cost[m.id]===Infinity)touched.push(m.id);cost[m.id]=g').replace('if(routeCache.size>2300)routeCache.clear();','if(routeCache.size>=6400)routeCache.delete(routeCache.keys().next().value);'))
